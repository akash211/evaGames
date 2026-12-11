"""Local Qwen-Image-Edit-2509 on an 8 GB laptop GPU (RTX 5050): nunchaku SVDQuant NVFP4 transformer (Lightning, 8 steps)
plus a 4-bit (bitsandbytes NF4) text encoder, run in two phases so the two never share the GPU:
  A: encode the prompt (+ condition image) with the 4-bit Qwen2.5-VL text encoder, then free it
  B: denoise with the nunchaku transformer (block offload) and decode with the VAE

  uv run python edit_local.py --job ../artgen/jobs/02_spike_items.json --id we_dress_ballgown_rose --seed 3 --out out.png
  uv run python edit_local.py --jobs-file <job.json> --out-dir <dir>       (every job/seed not yet made: resumable)
"""
import argparse, faulthandler, gc, json, sys, time
faulthandler.enable()
from pathlib import Path

import os
os.environ.setdefault("PYTORCH_CUDA_ALLOC_CONF", "expandable_segments:True")
import torch
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
BASE = "Qwen/Qwen-Image-Edit-2509"
NUNCHAKU = ("nunchaku-tech/nunchaku-qwen-image-edit-2509",
            "lightning-251115/svdq-{precision}_r32-qwen-image-edit-2509-lightning-8steps-251115.safetensors")
sys.path.insert(0, str(REPO / "tools/artgen"))
STYLE = NEGATIVE = None
try:  # same style suffix as the Modal runs
    import ast
    src = (REPO / "tools/artgen/modal_gen.py").read_text(encoding="utf-8")
    tree = ast.parse(src)
    for node in tree.body:
        if isinstance(node, ast.Assign) and node.targets[0].id in ("STYLE", "NEGATIVE"):
            globals()[node.targets[0].id] = ast.literal_eval(node.value)
except Exception as e:
    print("could not read STYLE from modal_gen.py:", e)


def encode(prompts_images: list[tuple[str, list[Image.Image]]]):
    from diffusers import QwenImageEditPlusPipeline
    from transformers import BitsAndBytesConfig, Qwen2_5_VLForConditionalGeneration
    t = time.time()
    te = Qwen2_5_VLForConditionalGeneration.from_pretrained(
        BASE, subfolder="text_encoder", torch_dtype=torch.bfloat16, device_map={"": 0}, low_cpu_mem_usage=True,
        quantization_config=BitsAndBytesConfig(load_in_4bit=True, bnb_4bit_quant_type="nf4",
                                               bnb_4bit_compute_dtype=torch.bfloat16))
    pipe = QwenImageEditPlusPipeline.from_pretrained(BASE, transformer=None, vae=None, text_encoder=te,
                                                     torch_dtype=torch.bfloat16)
    print(f"text encoder loaded in {time.time() - t:.0f}s, VRAM {torch.cuda.memory_allocated() / 2**30:.1f} GB", flush=True)
    from diffusers.pipelines.qwenimage.pipeline_qwenimage_edit_plus import calculate_dimensions, CONDITION_IMAGE_SIZE
    out = []
    for prompt, images in prompts_images:
        conds = []
        for img in images:
            w, h = calculate_dimensions(CONDITION_IMAGE_SIZE, img.width / img.height)
            conds.append(pipe.image_processor.resize(img, h, w))
        with torch.no_grad():
            pe, pm = pipe.encode_prompt(image=conds, prompt=[prompt], device="cuda")
        out.append((pe.cpu(), None if pm is None else pm.cpu()))
    del pipe, te
    gc.collect(); torch.cuda.empty_cache()
    return out


def load_denoiser():
    from diffusers import QwenImageEditPlusPipeline
    from nunchaku import NunchakuQwenImageTransformer2DModel
    from nunchaku.utils import get_precision
    t = time.time()
    repo, f = NUNCHAKU
    tr = NunchakuQwenImageTransformer2DModel.from_pretrained(f"{repo}/{f.format(precision=get_precision())}")
    tr.set_offload(True, use_pin_memory=False, num_blocks_on_gpu=int(os.environ.get("EVA_GPU_BLOCKS", "24")))
    pipe = QwenImageEditPlusPipeline.from_pretrained(BASE, transformer=tr, text_encoder=None, torch_dtype=torch.bfloat16)
    pipe._exclude_from_cpu_offload.append("transformer")
    pipe.enable_sequential_cpu_offload()
    pipe.vae.enable_tiling()  # the full-frame VAE conv needs >2.5 GB at 1 MP; tiles fit next to the transformer
    pipe.set_progress_bar_config(disable=True)
    print(f"transformer ({get_precision()}) loaded in {time.time() - t:.0f}s", flush=True)
    return pipe


def deadline_ts(deadline):
    """HH:MM -> epoch seconds of its next occurrence after this process started (a run started at 02:00 with
    10:00 ends today; one started at 23:00 ends tomorrow). An ISO date-time is taken as is."""
    if not deadline:
        return None
    import datetime as dt
    if "T" in deadline or "-" in deadline:
        return dt.datetime.fromisoformat(deadline).timestamp()
    hh, mm = map(int, deadline.split(":"))
    start = dt.datetime.fromtimestamp(STARTED)
    end = start.replace(hour=hh, minute=mm, second=0, microsecond=0)
    if end <= start:
        end += dt.timedelta(days=1)
    return end.timestamp()


STARTED = time.time()


def past(deadline, expected_s=0.0):
    """True when an image started now (taking about expected_s) would end after the deadline."""
    end = deadline_ts(deadline)
    return end is not None and time.time() + expected_s >= end


def write_progress(path, **kw):
    if not path:
        return
    try:
        p = Path(path)
        tmp = p.with_suffix(".tmp")
        tmp.write_text(json.dumps({"t": time.time(), **kw}), encoding="utf-8")
        os.replace(tmp, p)
    except OSError as e:
        print("progress file:", e, flush=True)


def wait_while_paused(pause_file, progress, deadline=None):
    """overnight.ps1 creates the pause file when the GPU is too hot; wait (between images) until it is gone or the
    deadline passes."""
    if not pause_file or not Path(pause_file).exists():
        return
    print("paused: GPU cooling down", flush=True)
    t = time.time()
    while Path(pause_file).exists() and not past(deadline):
        progress(phase="paused")
        time.sleep(5)
    print(f"resumed after {time.time() - t:.0f}s", flush=True)


def encode_in_child(prompts_images):
    import multiprocessing as mp, tempfile
    tmp = Path(tempfile.mkdtemp(prefix="evagen_")) / "embeds.pt"
    ctx = mp.get_context("spawn")
    p = ctx.Process(target=_encode_child, args=(prompts_images, str(tmp)))
    p.start(); p.join()
    if p.exitcode != 0:
        raise SystemExit(f"text-encoder phase failed (exit {p.exitcode})")
    out = torch.load(tmp)
    tmp.unlink(); tmp.parent.rmdir()
    return out


def _encode_child(prompts_images, path):
    # if the parent job is killed (deadline, restart), don't linger holding ~6 GB of VRAM: that made the next run
    # fail with "CUDA out of memory"
    import multiprocessing as mp, threading, time
    parent = mp.parent_process()

    def watch():
        while parent is None or parent.is_alive():
            time.sleep(5)
        os._exit(3)
    threading.Thread(target=watch, daemon=True).start()
    torch.save(encode(prompts_images), path)


def run(items, steps=8, deadline=None, pause_file=None, progress_file=None, job_name=""):
    """items: list of (prompt, [PIL images], seed, out_path). Never starts an image that would end after the
    deadline; waits between images while the pause file exists (GPU too hot)."""
    total = len(items)
    times = []

    def progress(**kw):
        write_progress(progress_file, job=job_name, done=len(times), total=total,
                       avg_s=(sum(times) / len(times)) if times else None, **kw)

    progress(phase="loading")
    embeds = encode_in_child([(p, ims) for p, ims, _, _ in items])
    pipe = load_denoiser()
    for (prompt, ims, seed, out), (pe, pm) in zip(items, embeds):
        wait_while_paused(pause_file, progress, deadline)
        expect = (sum(times) / len(times)) if times else 200.0
        if past(deadline, expect):
            print(f"deadline {deadline} would be passed by the next image: stopping cleanly", flush=True)
            progress(phase="deadline"); break
        progress(phase="image", current=out.stem)
        t = time.time()
        g = torch.Generator("cpu").manual_seed(seed)
        im = pipe(image=ims, prompt_embeds=pe.to("cuda"), prompt_embeds_mask=None if pm is None else pm.to("cuda"), true_cfg_scale=1.0,
                  num_inference_steps=steps, generator=g).images[0]
        out.parent.mkdir(parents=True, exist_ok=True)
        im.save(out)
        out.with_suffix(".json").write_text(json.dumps({"prompt": prompt, "seed": seed, "steps": steps, "engine":
            "local nunchaku svdq fp4 qwen-image-edit-2509 lightning-8"}, indent=1), encoding="utf-8")
        times.append(time.time() - t)
        print(f"saved {out} in {times[-1]:.0f}s (peak VRAM {torch.cuda.max_memory_allocated() / 2**30:.1f} GB)", flush=True)
        progress(phase="image", last_saved=out.stem)
    else:
        progress(phase="finished")
    return times


def job_items(spec, only=None, seed=None, out_dir: Path = None, out: Path = None):
    items = []
    for job in spec["jobs"]:
        if only and job["id"] != only:
            continue
        prompt = job["prompt"] + (", " + STYLE if job.get("style", True) and STYLE else "")
        missing = [p for p in job["inputs"] if not (REPO / p).exists()]
        if missing:  # e.g. a new model's hair cap before its base was picked
            print(f"skip {job['id']}: waiting for {', '.join(missing)}", flush=True)
            continue
        for s in ([seed] if seed is not None else job.get("seeds", [1, 2, 3, 4])):
            dest = out or (out_dir / f"{job['id']}_s{s}.png")
            if dest.exists():
                continue
            items.append((prompt, [Image.open(REPO / p).convert("RGB") for p in job["inputs"]], s, dest))
    return items


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--job", type=Path); ap.add_argument("--id"); ap.add_argument("--seed", type=int)
    ap.add_argument("--out", type=Path); ap.add_argument("--out-dir", type=Path)
    ap.add_argument("--steps", type=int, default=8)
    ap.add_argument("--deadline", help="HH:MM local time (next occurrence) or ISO date-time: no image may end after it")
    ap.add_argument("--pause-file", help="wait between images while this file exists (overnight.ps1 temperature guard)")
    ap.add_argument("--progress-file", help="JSON progress for overnight.ps1's status.json")
    a = ap.parse_args()
    spec = json.loads(a.job.read_text(encoding="utf-8"))
    items = job_items(spec, a.id, a.seed, a.out_dir or REPO / "art-src/gen" / (spec["name"] + "_local"), a.out)
    if not items:
        print("nothing to do"); return
    t = time.time()
    times = run(items, a.steps, a.deadline, a.pause_file, a.progress_file, spec["name"])
    if not times:
        return
    print(f"{len(times)} images, {sum(times) / len(times):.0f}s each (denoise+decode), total {time.time() - t:.0f}s")


if __name__ == "__main__":
    main()
