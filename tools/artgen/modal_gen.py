"""EvaGames art generation on Modal (Phase 0 art trial).

Runs open-weights Qwen-Image models (Apache-2.0) on a Modal GPU.
  - t2i  : Qwen/Qwen-Image-2512         (body template candidates, backgrounds)
  - edit : Qwen/Qwen-Image-Edit-2511    (dress the locked template: outfits, hair, makeup)

Setup once on the PC:   uv sync   &&   uv run modal setup
Run a job file:         uv run modal run tools/artgen/modal_gen.py --jobs tools/artgen/jobs/01_template.json
Outputs land in:        art-src/gen/<job_name>/<job_id>_s<seed>.png  (+ a .json with the exact settings)

Cost control: one container at a time, H100, shuts down 2 minutes after the last image.
Model weights are cached in a Modal Volume so they download only once.
"""
import json
from pathlib import Path

import modal

_here = Path(__file__).resolve()
# Repo root (C:\Projects\evaGames) on the PC, wherever you run from. Inside the Modal container
# the file sits at /root/modal_gen.py and REPO is unused there.
REPO = _here.parents[2] if len(_here.parents) > 2 else _here.parent
GPU = "H100"
app = modal.App("evagames-artgen")
weights = modal.Volume.from_name("evagames-hf-cache", create_if_missing=True)
image = (
    modal.Image.debian_slim(python_version="3.12")
    .pip_install("torch==2.7.1", "torchvision==0.22.1", "diffusers>=0.36", "transformers>=4.51", "accelerate",
                 "safetensors", "sentencepiece", "pillow", "hf_transfer", "peft")
    .env({"HF_HOME": "/cache", "HF_HUB_ENABLE_HF_TRANSFER": "1"})
)

STYLE = (
    "soft modern 2D storybook fashion-doll illustration, cute child character about 7 years old, "
    "big expressive eyes with two catchlights, rosy cheeks, soft cel shading with gentle gradients, "
    "coloured tapered lineart (not black), painted hair highlights, delicate fabric folds, rich decorative "
    "detail, light from the upper left with a warm rim light, vibrant pastel and jewel colours, "
    "plain pure white background, full body, centred, nothing cropped"
)
NEGATIVE = (
    "photo, photorealistic, 3d render, adult, mature, sexualised, makeup heavy, high heels, black outlines, "
    "flat vector, clipart, stick figure, blurry, lowres, extra fingers, extra limbs, text, watermark, logo, "
    "busy background, cropped feet, cropped head"
)


def _common(cls_self, pipe_cls_name, repo):
    import torch, diffusers
    pipe_cls = getattr(diffusers, pipe_cls_name)
    cls_self.pipe = pipe_cls.from_pretrained(repo, torch_dtype=torch.bfloat16).to("cuda")
    cls_self.pipe.set_progress_bar_config(disable=True)


@app.cls(gpu=GPU, image=image, volumes={"/cache": weights}, timeout=3600,
         scaledown_window=120, max_containers=1)
class T2I:
    @modal.enter()
    def load(self):
        _common(self, "QwenImagePipeline", "Qwen/Qwen-Image-2512")
        weights.commit()

    @modal.method()
    def run(self, prompt: str, negative: str, seed: int, width: int, height: int, steps: int, cfg: float) -> bytes:
        import io, torch
        g = torch.Generator("cuda").manual_seed(seed)
        im = self.pipe(prompt=prompt, negative_prompt=negative, width=width, height=height,
                       num_inference_steps=steps, true_cfg_scale=cfg, generator=g).images[0]
        buf = io.BytesIO(); im.save(buf, "PNG"); return buf.getvalue()


@app.cls(gpu=GPU, image=image, volumes={"/cache": weights}, timeout=3600,
         scaledown_window=120, max_containers=1)
class Edit:
    @modal.enter()
    def load(self):
        _common(self, "QwenImageEditPlusPipeline", "Qwen/Qwen-Image-Edit-2511")
        weights.commit()

    @modal.method()
    def run(self, images: list[bytes], prompt: str, negative: str, seed: int, steps: int, cfg: float) -> bytes:
        import io, torch
        from PIL import Image
        ims = [Image.open(io.BytesIO(b)).convert("RGB") for b in images]
        g = torch.Generator("cuda").manual_seed(seed)
        im = self.pipe(image=ims, prompt=prompt, negative_prompt=negative,
                       num_inference_steps=steps, true_cfg_scale=cfg, generator=g).images[0]
        buf = io.BytesIO(); im.save(buf, "PNG"); return buf.getvalue()


@app.cls(gpu=GPU, image=image, volumes={"/cache": weights}, timeout=3600,
         scaledown_window=120, max_containers=1)
class Angles:
    """Qwen-Image-Edit-2509 + the Apache-2.0 'Multiple-angles' LoRA: re-renders an image from a new camera angle."""
    @modal.enter()
    def load(self):
        _common(self, "QwenImageEditPlusPipeline", "Qwen/Qwen-Image-Edit-2509")
        self.pipe.load_lora_weights("dx8152/Qwen-Edit-2509-Multiple-angles",
                                    weight_name="镜头转换.safetensors", adapter_name="angles")
        weights.commit()

    @modal.method()
    def run(self, images: list[bytes], prompt: str, negative: str, seed: int, steps: int, cfg: float) -> bytes:
        import io, torch
        from PIL import Image
        ims = [Image.open(io.BytesIO(b)).convert("RGB") for b in images]
        g = torch.Generator("cuda").manual_seed(seed)
        im = self.pipe(image=ims, prompt=prompt, negative_prompt=negative,
                       num_inference_steps=steps, true_cfg_scale=cfg, generator=g).images[0]
        buf = io.BytesIO(); im.save(buf, "PNG"); return buf.getvalue()


outputs = modal.Volume.from_name("evagames-artgen-out", create_if_missing=True)


def _todo(spec: dict, wanted: set, done: set):
    """Yield (job, seed, prompt, negative, filename) for every image not yet made."""
    for job in spec["jobs"]:
        if wanted and job["id"] not in wanted:
            continue
        prompt = job["prompt"] + (", " + STYLE if job.get("style", True) else "")
        negative = job.get("negative", NEGATIVE)
        for seed in job.get("seeds", [1, 2, 3, 4]):
            name = f"{job['id']}_s{seed}.png"
            if name in done:
                print("skip", name); continue
            yield job, seed, prompt, negative, name


def _make(job, seed, prompt, negative, inputs: dict) -> bytes:
    if job["mode"] == "t2i":
        w, h = job.get("size", [896, 1792])
        return T2I().run.remote(prompt, negative, seed, w, h, job.get("steps", 40), job.get("cfg", 4.0))
    imgs = [inputs[p] for p in job["inputs"]]
    runner = Angles() if job["mode"] == "angle" else Edit()
    return runner.run.remote(imgs, prompt, negative, seed, job.get("steps", 40), job.get("cfg", 4.0))


def _meta(job, seed, prompt, negative) -> str:
    return json.dumps({**job, "seed": seed, "full_prompt": prompt, "negative": negative}, indent=2)


@app.function(image=image, volumes={"/out": outputs}, timeout=6 * 3600, cpu=1)
def run_remote(spec: dict, inputs: dict, wanted: list, done: list):
    """Cloud-side job loop: survives a dropped local connection. Writes to the evagames-artgen-out volume."""
    out_dir = Path("/out") / spec["name"]
    out_dir.mkdir(parents=True, exist_ok=True)
    have = set(done) | {f.name for f in out_dir.glob("*.png")}
    for job, seed, prompt, negative, name in _todo(spec, set(wanted), have):
        png = _make(job, seed, prompt, negative, inputs)
        (out_dir / name).write_bytes(png)
        (out_dir / name).with_suffix(".json").write_text(_meta(job, seed, prompt, negative))
        outputs.commit()
        print("saved", name, flush=True)
    (out_dir / "_DONE").write_text("ok")
    outputs.commit()
    print("ALL DONE", flush=True)


@app.local_entrypoint()
def main(jobs: str, only: str = "", remote: bool = False):
    """jobs: path to a job JSON file. only: comma-separated job ids to run (optional).
    --remote: run the job loop in the cloud (use with `modal run --detach`), for flaky connections. Then fetch with
      uv run modal volume get evagames-artgen-out <job name> art-src/gen/ --force"""
    jobs_path = Path(jobs)
    if not jobs_path.is_absolute():
        jobs_path = (Path.cwd() / jobs_path) if (Path.cwd() / jobs_path).exists() else REPO / jobs_path
    spec = json.loads(jobs_path.read_text(encoding="utf-8"))
    out_dir = REPO / "art-src" / "gen" / spec["name"]
    out_dir.mkdir(parents=True, exist_ok=True)
    wanted = {s for s in only.split(",") if s}
    done = {f.name for f in out_dir.glob("*.png")}
    inputs = {p: (REPO / p).read_bytes() for job in spec["jobs"] for p in job.get("inputs", [])}
    if remote:
        fc = run_remote.spawn(spec, inputs, sorted(wanted), sorted(done))
        print("spawned cloud job loop", fc.object_id, "- results go to volume evagames-artgen-out/" + spec["name"])
        return
    print(f"writing to {out_dir}")
    print("First run: building the container and downloading ~60 GB of model weights takes")
    print("about 10-20 minutes before the first image appears. Later runs start in ~1 minute.")
    for job, seed, prompt, negative, name in _todo(spec, wanted, done):
        out = out_dir / name
        out.write_bytes(_make(job, seed, prompt, negative, inputs))
        out.with_suffix(".json").write_text(_meta(job, seed, prompt, negative))
        print("saved", out)
