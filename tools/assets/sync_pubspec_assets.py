"""Rewrites the `assets:` list in app/pubspec.yaml: every folder under app/assets that holds files.
Flutter only bundles the files directly inside a listed folder, so nested folders (voice clips per engine and
name, wardrobe collections) each need their own entry.   uv run python tools/assets/sync_pubspec_assets.py"""
import re
from pathlib import Path

APP = Path(__file__).resolve().parents[2] / "app"
dirs = sorted({p.parent.relative_to(APP).as_posix() + "/" for p in (APP / "assets").rglob("*")
               if p.is_file() and "_placeholder" not in p.parts})
pub = (APP / "pubspec.yaml").read_text(encoding="utf-8")
block = "  assets:\n" + "".join(f"    - {d}\n" for d in dirs)
pub, n = re.subn(r"  assets:\n(?:    - .*\n)+", block, pub, count=1)
assert n == 1, "assets block not found"
(APP / "pubspec.yaml").write_text(pub, encoding="utf-8")
print(f"{len(dirs)} asset folders listed")
