"""Compress voice masters into the app's bundled clips and write the clip index.

  uv run python tools/voice/compress_clips.py [--engines elevenlabs,parler]

art-src/voice/<engine>/<name>/<line_id>.(wav|mp3)  ->  app/assets/audio/voice/<engine>/<name>/<line_id>.ogg
Opus in Ogg, mono, 24 kHz, 48 kbps, leading/trailing silence trimmed, loudness-normalised so engines match.
Clips listed as failed in a report.json (Whisper check score < 0.5) are left out.
app/assets/audio/voice/index.json: {"engines": {engine: {name: [line_id, ...]}}} (names lower-case).
"""
import argparse, json, shutil, subprocess
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SRC = REPO / "art-src/voice"
DST = REPO / "app/assets/audio/voice"
FILTER = ("silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.05,areverse,"
          "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.08,areverse,"
          "loudnorm=I=-18:TP=-1.5:LRA=11")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--engines", default="elevenlabs,parler")
    a = ap.parse_args()
    index = {"engines": {}}
    total = 0
    for eng in a.engines.split(","):
        src = SRC / eng
        if not src.exists():
            print("no masters for", eng); continue
        rep = src / "report.json"
        failed = {k for k, v in json.loads(rep.read_text(encoding="utf-8")).items() if v["score"] < 0.5} if rep.exists() else set()
        out_e = DST / eng
        names = {}
        for f in sorted(src.glob("*/*.*")):
            if f.suffix not in (".wav", ".mp3"):
                continue
            name, lid = f.parent.name, f.stem
            if f"{name}/{lid}" in failed:
                print("left out (failed check):", f"{eng}/{name}/{lid}"); continue
            o = out_e / name / f"{lid}.ogg"
            o.parent.mkdir(parents=True, exist_ok=True)
            if not o.exists() or o.stat().st_mtime < f.stat().st_mtime:
                subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(f), "-af", FILTER, "-ac", "1",
                                "-ar", "24000", "-c:a", "libopus", "-b:a", "48k", "-application", "voip", str(o)],
                               check=True)
            names.setdefault(name, []).append(lid)
            total += o.stat().st_size
        index["engines"][eng] = names
        print(f"{eng}: {sum(map(len, names.values()))} clips for {len(names)} names")
    DST.mkdir(parents=True, exist_ok=True)
    (DST / "index.json").write_text(json.dumps(index, indent=1), encoding="utf-8")
    print(f"bundled voice clips: {total / 2**20:.1f} MB")


if __name__ == "__main__":
    main()
