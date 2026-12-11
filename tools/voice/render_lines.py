# /// script
# requires-python = ">=3.11"
# dependencies = ["requests>=2.31"]
# ///
"""Render the coach's lines for a list of names into bundled clips (build time only; the app stays offline).

  uv run tools/voice/render_lines.py --names tools/voice/names.txt --out art-src/voice/elevenlabs   # line bank masters
  uv run tools/voice/render_lines.py --samples --out art-src/voice_samples/elevenlabs   # the 6-line sample set
  uv run tools/voice/render_lines.py --find-voice          # list Indian-English female voices from the voice library

Engine: ElevenLabs REST API (needs the user environment variable ELEVENLABS_API_KEY; never printed).
Output: <out>/<name lowercase>/<line_id>.mp3 where line_id = <event>_<nn> from app/assets/packs/core/phrases.json
(nn = 1-based position in that event's list: append new lines at the end so existing clips keep their ids), plus
<out>/manifest.json mapping line ids to the exact text spoken. Existing clips are skipped (resumable).
The app uses a clip when one exists for the child's name and line, and the on-device TTS otherwise.
Budget: the account's remaining characters are read first; the run never uses more than
min(--max-chars, remaining - --keep). Lines are taken round-robin (greeting 1, equip 1, greeting 2, equip 2, ...) and each
line is rendered for every name before the next line starts, so a partial run is spread evenly over names and line types.
tools/voice/compress_clips.py turns the masters into the app's bundled .ogg clips.
"""
import argparse, json, os, re, sys, time
from pathlib import Path

import requests

REPO = Path(__file__).resolve().parents[2]
API = "https://api.elevenlabs.io/v1"
SAMPLE_LINES = ["Hi {name}! Let's dress up!", "Fabulous look {name}!", "{name} that's gorgeous!",
                "Wow {name} I love it!", "You look amazing {name}!", "{name} you're a fashion superstar!"]


def key() -> str:
    k = os.environ.get("ELEVENLABS_API_KEY")
    if not k and sys.platform == "win32":  # a user variable set after this shell started
        import winreg
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as h:
                k = winreg.QueryValueEx(h, "ELEVENLABS_API_KEY")[0]
        except OSError:
            k = None
    if not k:
        sys.exit("ELEVENLABS_API_KEY is not set")
    return k


def speech_text(t: str) -> str:
    """Same rule as the app's PhraseBank.speechTemplate: no comma pause next to the name."""
    return re.sub(r"\{name\},\s*", "{name} ", re.sub(r",\s*\{name\}", " {name}", t))


def find_voices(h: dict) -> list[dict]:
    r = requests.get(f"{API}/shared-voices", headers=h, timeout=30, params={
        "gender": "female", "accent": "indian", "language": "en", "page_size": 30, "sort": "usage_character_count_1y"})
    r.raise_for_status()
    return r.json().get("voices", [])


def pick_voice(h: dict) -> tuple[str, str]:
    vs = find_voices(h)
    good = re.compile(r"warm|cheer|happy|friendly|sweet|bright|young|soft|kid|child|story", re.I)
    vs.sort(key=lambda v: (not good.search(f"{v.get('description','')} {v.get('descriptive','')} {v.get('use_case','')}"),
                           v.get("age") not in ("young",)))
    if not vs:
        sys.exit("no Indian-English female voice found; pass --voice-id")
    return vs[0]["voice_id"], vs[0].get("name", "?")


def tts(h: dict, voice: str, text: str) -> bytes:
    for attempt in range(4):
        r = requests.post(f"{API}/text-to-speech/{voice}", headers=h, timeout=60,
                          params={"output_format": "mp3_44100_128"},
                          json={"text": text, "model_id": "eleven_multilingual_v2",
                                "voice_settings": {"stability": 0.35, "similarity_boost": 0.75, "style": 0.45,
                                                   "use_speaker_boost": True}})
        if r.status_code == 429:
            time.sleep(5 * (attempt + 1)); continue
        if r.status_code >= 400:
            sys.exit(f"ElevenLabs error {r.status_code}: {r.text[:300]}")
        return r.content
    sys.exit("rate limited")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--names", default=str(REPO / "tools/voice/names.txt"))
    ap.add_argument("--out", default=str(REPO / "app/assets/audio/voice"))
    ap.add_argument("--samples", action="store_true", help="render the 6 sample lines instead of the line bank")
    ap.add_argument("--voice-id", default="")
    ap.add_argument("--max-chars", type=int, default=3000)
    ap.add_argument("--keep", type=int, default=500, help="characters to leave unused in the monthly quota")
    ap.add_argument("--find-voice", action="store_true")
    a = ap.parse_args()
    h = {"xi-api-key": key(), "accept": "application/json"}
    if a.find_voice:
        for v in find_voices(h):
            print(v["voice_id"], "|", v.get("name"), "|", v.get("age"), "|", v.get("description", "")[:80])
        return
    sub = requests.get(f"{API}/user/subscription", headers=h, timeout=30).json()
    remaining = sub["character_limit"] - sub["character_count"]
    budget = min(a.max_chars, remaining - a.keep)
    print(f"quota: {remaining} characters left this month; this run may use {budget}")
    if budget <= 0:
        return
    a.max_chars = budget
    voice, vname = (a.voice_id, a.voice_id) if a.voice_id else pick_voice(h)
    print("voice:", vname, voice)
    names = [n.strip() for n in Path(a.names).read_text(encoding="utf-8").splitlines() if n.strip()]
    if a.samples:
        lines = {f"sample_{i:02d}": t for i, t in enumerate(SAMPLE_LINES, 1)}
    else:
        bank = json.loads((REPO / "app/assets/packs/core/phrases.json").read_text(encoding="utf-8"))
        lines = {f"{ev}_{i:02d}": speech_text(t) for ev, ls in bank.items() if isinstance(ls, list)
                 for i, t in enumerate(ls, 1)}
    out = Path(a.out).resolve(); out.mkdir(parents=True, exist_ok=True)
    used, manifest = 0, {"engine": "elevenlabs", "voice": vname, "voice_id": voice, "lines": lines, "names": names}
    ev = {}
    for lid in lines:
        ev.setdefault(lid.rsplit("_", 1)[0], []).append(lid)
    order = [lid for group in __import__("itertools").zip_longest(*ev.values()) for lid in group if lid]
    stop = False
    for lid in order:
        for name in names:
            d = out / name.lower()
            if not a.samples:
                d.mkdir(exist_ok=True)
            # samples sit flat as <name>_<n>.mp3 next to the other engines' clips; masters are <name>/<line_id>.mp3
            f = out / f"{name.lower()}_{int(lid.split('_')[1])}.mp3" if a.samples else d / f"{lid}.mp3"
            if f.exists():
                continue
            text = lines[lid].replace("{name}", name)
            if used + len(text) > a.max_chars:
                stop = True; break
            f.write_bytes(tts(h, voice, text)); used += len(text)
            print("saved", f, flush=True)
        if stop:
            print(f"stopping: character budget {a.max_chars} reached ({used} used)"); break
    done = {lid: [n for n in names if (out / n.lower() / f"{lid}.mp3").exists()] for lid in lines}
    manifest["missing"] = {lid: [n for n in names if n not in have] for lid, have in done.items() if len(have) < len(names)}
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1), encoding="utf-8")
    print(f"characters used this run: {used}")


if __name__ == "__main__":
    main()
