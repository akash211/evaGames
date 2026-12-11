"""Downloads the local Qwen-Image-Edit pieces into the default HF cache (~29 GB)."""
from huggingface_hub import hf_hub_download, snapshot_download
snapshot_download("Qwen/Qwen-Image-Edit-2509", ignore_patterns=["transformer/*"])
print("base pipeline (no transformer) ok", flush=True)
hf_hub_download("nunchaku-tech/nunchaku-qwen-image-edit-2509",
                "lightning-251115/svdq-fp4_r32-qwen-image-edit-2509-lightning-8steps-251115.safetensors")
print("nunchaku fp4 r32 lightning-8 ok", flush=True)
