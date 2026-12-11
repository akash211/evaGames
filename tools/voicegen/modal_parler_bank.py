"""Render the coach's whole line bank with Indic Parler-TTS for a list of names, Whisper-checking every clip.

  uv run modal run --detach tools/voicegen/modal_parler_bank.py          (cloud loop; survives a dropped connection)
  uv run modal volume get evagames-artgen-out voice_parler art-src/voice/ --force

Each clip is re-rolled (new seed) up to 3 times when Whisper does not hear the name or the key words; the best
attempt is kept and the check result is written to report.json. Output: voice_parler/<name>/<line_id>.wav
"""
import json, re
from pathlib import Path

import modal

REPO = Path(__file__).resolve().parents[2] if len(Path(__file__).resolve().parents) > 2 else Path("/")
app = modal.App("evagames-parler-bank")
cache = modal.Volume.from_name("evagames-hf-cache", create_if_missing=True)
out_vol = modal.Volume.from_name("evagames-artgen-out", create_if_missing=True)
image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install("git", "ffmpeg")
    .pip_install("torch==2.7.1", "torchaudio==2.7.1")
    .pip_install("git+https://github.com/huggingface/parler-tts.git", "soundfile", "torch==2.7.1", "torchaudio==2.7.1")
    .pip_install("protobuf>=5.28", "sentencepiece", "librosa")
    .env({"HF_HOME": "/cache"})
)
DESCRIPTION = ("Mary speaks in a happy, excited and warm tone with a slightly high pitch and a moderate pace. "
               "The recording is very clear with no background noise.")
# how Whisper tends to spell the names when they are said the Indian way
NAME_VARIANTS = {"twesha": ["tvesha", "tweisha", "tuesha"], "dhwiti": ["dviti", "dweety", "dwiti", "dhviti", "dweetie"],
                 "aanya": ["anya", "ananya", "aniya"], "mishika": ["mishka", "mishikha"], "trisha": ["tricia", "trish"],
                 "eva": ["ева", "iva", "ava"], "mishi": ["mishy", "mishee"], "toto": ["toto"], "tashi": ["tashy"]}
CONTRACTIONS = {"you're": "you are", "that's": "that is", "let's": "let us", "i'm": "i am", "it's": "it is"}


def norm(t: str) -> list[str]:
    t = t.lower()
    for a, b in CONTRACTIONS.items():
        t = t.replace(a, b)
    return re.findall(r"[a-z]+", t)


def score(text: str, name: str, heard: str) -> float:
    from difflib import SequenceMatcher
    hw = norm(heard)
    n = name.lower()
    cands = [n] + NAME_VARIANTS.get(n, [])
    name_ok = any(SequenceMatcher(None, w, c).ratio() >= 0.7 for w in hw for c in cands)
    words = [w for w in norm(text.replace(name, "")) if len(w) > 3]
    hit = sum(w in hw for w in words) / max(1, len(words))
    return (0.5 if name_ok else 0.0) + 0.5 * hit


@app.function(image=image, gpu="L4", volumes={"/cache": cache, "/out": out_vol}, timeout=4 * 3600,
              secrets=[modal.Secret.from_name("huggingface-secret")])
def render(lines: dict, names: list[str], tries: int = 3):
    import io, os, torch, librosa, soundfile as sf
    from parler_tts import ParlerTTSForConditionalGeneration
    from transformers import AutoTokenizer, pipeline
    repo = "ai4bharat/indic-parler-tts"
    model = ParlerTTSForConditionalGeneration.from_pretrained(repo).to("cuda")
    tok = AutoTokenizer.from_pretrained(repo)
    dtok = AutoTokenizer.from_pretrained(model.config.text_encoder._name_or_path)
    asr = pipeline("automatic-speech-recognition", model="openai/whisper-small", device=0, torch_dtype=torch.float16)
    cache.commit()
    d = dtok(DESCRIPTION, return_tensors="pt").to("cuda")
    root = Path("/out/voice_parler"); root.mkdir(parents=True, exist_ok=True)
    rep_p = root / "report.json"
    report = json.loads(rep_p.read_text()) if rep_p.exists() else {}
    for name in names:
        nd = root / name.lower(); nd.mkdir(exist_ok=True)
        for lid, tmpl in lines.items():
            f = nd / f"{lid}.wav"
            if f.exists():
                continue
            text = tmpl.replace("{name}", name)
            best = None
            for k in range(tries):
                torch.manual_seed(hash((name, lid, k)) % 2**31)
                p = tok(text, return_tensors="pt").to("cuda")
                audio = model.generate(input_ids=d.input_ids, attention_mask=d.attention_mask,
                                       prompt_input_ids=p.input_ids, prompt_attention_mask=p.attention_mask)
                a = audio.cpu().float().numpy().squeeze()
                heard = asr(librosa.resample(a, orig_sr=model.config.sampling_rate, target_sr=16000),
                            generate_kwargs={"language": "en"})["text"].strip()
                s = score(text, name, heard)
                dur = len(a) / model.config.sampling_rate
                if dur > 1.0 + 0.11 * len(text):  # rambling / trailing noise
                    s -= 0.5
                if best is None or s > best[0]:
                    best = (s, a, heard, k)
                if s >= 0.95:
                    break
            sf.write(f, best[1], model.config.sampling_rate, subtype="PCM_16")
            report[f"{name.lower()}/{lid}"] = {"text": text, "heard": best[2], "score": round(best[0], 2), "tries": best[3] + 1}
            rep_p.write_text(json.dumps(report, indent=1))
            out_vol.commit()
        print("done", name, flush=True)
    bad = {k: v for k, v in report.items() if v["score"] < 0.95}
    print(f"ALL DONE: {len(report)} clips, {len(bad)} below a full check", flush=True)


@app.local_entrypoint()
def main(names: str = "tools/voice/names.txt"):
    bank = json.loads((REPO / "app/assets/packs/core/phrases.json").read_text(encoding="utf-8"))
    sp = lambda t: re.sub(r"\{name\},\s*", "{name} ", re.sub(r",\s*\{name\}", " {name}", t))
    lines = {f"{ev}_{i:02d}": sp(t) for ev, ls in bank.items() if isinstance(ls, list) for i, t in enumerate(ls, 1)}
    nm = [n.strip() for n in (REPO / names).read_text(encoding="utf-8").splitlines() if n.strip()]
    fc = render.spawn(lines, nm)
    print(f"spawned {fc.object_id}: {len(lines)} lines x {len(nm)} names")
