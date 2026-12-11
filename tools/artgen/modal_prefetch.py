"""Download the model weights into the shared Modal cache volume (CPU only, cheap).

Run once before the first GPU job, detached so a dropped local connection can't cancel it:
    uv run modal run --detach tools/artgen/modal_prefetch.py
(Some home networks drop long-held Modal calls after a few minutes; without this step the
first GPU run would sit waiting on a ~60 GB download and get cancelled.)
"""
import modal

app = modal.App("evagames-artgen-prefetch")
weights = modal.Volume.from_name("evagames-hf-cache", create_if_missing=True)
image = (modal.Image.debian_slim(python_version="3.12")
         .pip_install("huggingface_hub", "hf_transfer")
         .env({"HF_HOME": "/cache", "HF_HUB_ENABLE_HF_TRANSFER": "1"}))

MODEL_REPOS = ["Qwen/Qwen-Image-Edit-2511", "Qwen/Qwen-Image-Edit-2509"]
LORA = ("dx8152/Qwen-Edit-2509-Multiple-angles", "镜头转换.safetensors")


@app.function(image=image, volumes={"/cache": weights}, timeout=7200, cpu=4)
def prefetch(repos: list[str]):
    from huggingface_hub import hf_hub_download, snapshot_download
    for r in repos:
        print("downloading", r, flush=True)
        snapshot_download(r)
        weights.commit()
        print("done", r, flush=True)
    hf_hub_download(LORA[0], LORA[1])
    weights.commit()
    print("ALL WEIGHTS CACHED", flush=True)


@app.local_entrypoint()
def main(repos: str = ""):
    """repos: optional comma-separated HF repos (default: the edit models used by modal_gen.py)."""
    fc = prefetch.spawn([r for r in repos.split(",") if r] or MODEL_REPOS)
    print("spawned", fc.object_id)
