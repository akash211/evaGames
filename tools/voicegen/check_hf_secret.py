"""Checks a Modal secret holding a Hugging Face token against a gated repo. Prints key names only, never values.
  uv run modal run tools/voicegen/check_hf_secret.py --secret huggingface-secret"""
import modal

app = modal.App("evagames-hf-check")
image = modal.Image.debian_slim(python_version="3.11").pip_install("huggingface_hub>=0.25")


@app.local_entrypoint()
def main(secret: str = "huggingface-secret", repo: str = "ai4bharat/indic-parler-tts"):
    f = check.with_options(secrets=[modal.Secret.from_name(secret)])
    print(f.remote(repo))


@app.function(image=image, cpu=0.25, timeout=120)
def check(repo: str) -> str:
    import os
    from huggingface_hub import hf_hub_download, whoami
    base = set(os.environ)
    keys = [k for k in os.environ if any(s in k.upper() for s in ("HF", "HUGGING", "TOKEN"))]
    tok_key = next((k for k in keys if os.environ.get(k, "").startswith("hf_")), None)
    out = [f"token-like keys in secret: {keys}", f"key holding an hf_ token: {tok_key}"]
    if not tok_key:
        return "\n".join(out)
    tok = os.environ[tok_key]
    try:
        out.append(f"whoami ok: user={whoami(token=tok).get('name')}")
    except Exception as e:
        out.append(f"whoami failed: {type(e).__name__}")
    try:
        hf_hub_download(repo, "config.json", token=tok)
        out.append(f"gated {repo}: ACCESS OK")
    except Exception as e:
        out.append(f"gated {repo}: FAILED {type(e).__name__}: {str(e).splitlines()[0][:160]}")
    return "\n".join(out)
