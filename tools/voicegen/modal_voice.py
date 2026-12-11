"""Voice-sample prototype: natural pre-recorded praise lines, rendered at build time (the app stays offline).

  uv run modal run tools/voicegen/modal_voice.py                 # Kokoro + Indic Parler-TTS
  uv run modal run tools/voicegen/modal_voice.py --models kokoro_en

Writes art-src/voice_samples/<model>/<name>_<n>.wav and a Whisper transcript of every clip (a rough check that the
name is intelligible) into art-src/voice_samples/<model>/transcripts.json.

Models:
  kokoro_en  hexgrad/Kokoro-82M (Apache-2.0), Hindi female voice hf_alpha, English G2P (misaki + espeak-ng)
  kokoro_hi  same voice, Hindi G2P (espeak-ng hi), for Indian name pronunciation
  indic_parler ai4bharat/indic-parler-tts (Apache-2.0, GATED: needs the HF token in Modal secret huggingface-secret
             and the terms accepted on that account), Indian-English speaker with a happy description
"""
import json
from pathlib import Path

import modal

REPO = Path(__file__).resolve().parents[2] if len(Path(__file__).resolve().parents) > 2 else Path("/")
NAMES = ["Eva", "Mishika", "Tashi", "Aanya", "Mishi", "Trisha", "Toto", "Twesha", "Dhwiti"]
LINES = [
    "Hi {name}! Let's dress up!",
    "Fabulous look {name}!",
    "{name} that's gorgeous!",
    "Wow {name} I love it!",
    "You look amazing {name}!",
    "{name} you're a fashion superstar!",
]

app = modal.App("evagames-voicegen")
cache = modal.Volume.from_name("evagames-hf-cache", create_if_missing=True)

kokoro_image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install("espeak-ng")
    .pip_install("kokoro>=0.9.4", "soundfile", "numpy<2.3", "torch==2.7.1")
    .run_commands("python -m spacy download en_core_web_sm || true")
    .env({"HF_HOME": "/cache"})
)
parler_image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install("git")
    .pip_install("torch==2.7.1", "torchaudio==2.7.1")
    .pip_install("git+https://github.com/huggingface/parler-tts.git", "soundfile", "torch==2.7.1", "torchaudio==2.7.1")
    .pip_install("protobuf>=5.28", "sentencepiece")
    .env({"HF_HOME": "/cache"})
)
whisper_image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install("ffmpeg")
    .pip_install("transformers>=4.45", "torch==2.7.1", "soundfile", "librosa", "accelerate")
    .env({"HF_HOME": "/cache"})
)


def _wav(audio, sr) -> bytes:
    import io, soundfile as sf
    b = io.BytesIO(); sf.write(b, audio, sr, format="WAV", subtype="PCM_16"); return b.getvalue()


@app.function(image=kokoro_image, gpu="T4", volumes={"/cache": cache}, timeout=1800)
def kokoro(texts: list[str], lang: str, voice: str) -> list[bytes]:
    import numpy as np
    from kokoro import KPipeline
    pipe = KPipeline(lang_code=lang, repo_id="hexgrad/Kokoro-82M")
    out = []
    for t in texts:
        chunks = [a.cpu().numpy() if hasattr(a, "cpu") else a for _, _, a in pipe(t, voice=voice, speed=1.0)]
        out.append(_wav(np.concatenate(chunks), 24000))
    cache.commit()
    return out


@app.function(image=parler_image, gpu="L4", volumes={"/cache": cache}, timeout=3600,
              secrets=[modal.Secret.from_name("huggingface-secret")])
def parler(texts: list[str], description: str) -> list[bytes]:
    import os, torch
    from parler_tts import ParlerTTSForConditionalGeneration
    from transformers import AutoTokenizer
    # the secret's key name is not known here; use whichever token variable it provides (never printed)
    for k in ("HF_TOKEN", "HUGGING_FACE_HUB_TOKEN", "HUGGINGFACE_TOKEN", "HF_API_TOKEN", "TOKEN"):
        if os.environ.get(k):
            os.environ["HF_TOKEN"] = os.environ[k]; break
    print("token present:", bool(os.environ.get("HF_TOKEN")))
    repo = "ai4bharat/indic-parler-tts"
    model = ParlerTTSForConditionalGeneration.from_pretrained(repo).to("cuda")
    tok = AutoTokenizer.from_pretrained(repo)
    desc_tok = AutoTokenizer.from_pretrained(model.config.text_encoder._name_or_path)
    cache.commit()
    out = []
    for i, t in enumerate(texts):
        torch.manual_seed(1000 + i)
        d = desc_tok(description, return_tensors="pt").to("cuda")
        p = tok(t, return_tensors="pt").to("cuda")
        audio = model.generate(input_ids=d.input_ids, attention_mask=d.attention_mask,
                               prompt_input_ids=p.input_ids, prompt_attention_mask=p.attention_mask)
        out.append(_wav(audio.cpu().numpy().squeeze(), model.config.sampling_rate))
    return out


@app.function(image=whisper_image, gpu="T4", volumes={"/cache": cache}, timeout=1800)
def transcribe(wavs: list[bytes]) -> list[str]:
    import io, librosa, torch
    from transformers import pipeline
    asr = pipeline("automatic-speech-recognition", model="openai/whisper-small", device=0, torch_dtype=torch.float16)
    cache.commit()
    res = []
    for w in wavs:
        a, _ = librosa.load(io.BytesIO(w), sr=16000)
        res.append(asr(a, generate_kwargs={"language": "en"})["text"].strip())
    return res


@app.local_entrypoint()
def main(models: str = "kokoro_en,kokoro_hi,indic_parler", transcribe_dir: str = ""):
    if transcribe_dir:  # Whisper-check clips rendered elsewhere (e.g. ElevenLabs mp3s)
        d = Path(transcribe_dir).resolve()
        files = sorted(p for p in d.iterdir() if p.suffix in (".wav", ".mp3"))
        heard = transcribe.remote([p.read_bytes() for p in files])
        (d / "transcripts.json").write_text(json.dumps(
            [{"clip": p.name, "heard": h} for p, h in zip(files, heard)], indent=1), encoding="utf-8")
        print(f"transcribed {len(files)} clips")
        return
    texts, keys = [], []
    for name in NAMES:
        for n, line in enumerate(LINES, 1):
            texts.append(line.format(name=name)); keys.append(f"{name.lower()}_{n}")
    for m in [s for s in models.split(",") if s]:
        print("rendering", m)
        try:
            if m == "kokoro_en":
                wavs = kokoro.remote(texts, "a", "hf_alpha")
            elif m == "kokoro_hi":
                wavs = kokoro.remote(texts, "h", "hf_alpha")
            elif m == "indic_parler":
                wavs = parler.remote(texts, "Mary speaks in a happy, excited and warm tone with a slightly high pitch "
                                            "and a moderate pace. The recording is very clear with no background noise.")
            else:
                raise SystemExit(f"unknown model {m}")
        except Exception as e:  # e.g. the gated model refused the token
            print(f"{m} FAILED: {type(e).__name__}: {str(e)[:400]}")
            continue
        d = REPO / "art-src" / "voice_samples" / m
        d.mkdir(parents=True, exist_ok=True)
        for k, w in zip(keys, wavs):
            (d / f"{k}.wav").write_bytes(w)
        heard = transcribe.remote(wavs)
        (d / "transcripts.json").write_text(json.dumps(
            [{"clip": f"{k}.wav", "text": t, "heard": h} for k, t, h in zip(keys, texts, heard)], indent=1), encoding="utf-8")
        hits = sum(t.split()[0].strip("!,") in h or any(nm in h for nm in NAMES if nm in t) for t, h in zip(texts, heard))
        print(f"{m}: {len(wavs)} clips, name heard by Whisper in {hits}/{len(wavs)}")
