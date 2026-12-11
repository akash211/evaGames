"""Regeneration job for 0.2 dresses with no usable seed (autopick found a bare tummy on every seed: the lehengas).

  uv run python tools/artgen/jobs/make_dress_fixes.py

Writes tools/artgen/jobs/18_dress_fixes.json. Its "name" is 12_dresses on purpose: images land in the same folder
(new seeds 11, 12) and `autopick.py --jobs tools/artgen/jobs/18_dress_fixes.json` updates picks_12_dresses.json, so
export_round2.py picks them up without changes. Runs on the local GPU overnight (tools/localgen/queue.txt).
"""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
COVER = (" The choli is long: a kurti-length top that reaches well below the waist and overlaps the top of the skirt,"
         " so her tummy is completely covered by fabric and no skin shows between top and skirt.")

src = json.loads((HERE / "12_dresses.json").read_text(encoding="utf-8"))
picks = json.loads((REPO / "art-src/export/picks_12_dresses.json").read_text(encoding="utf-8"))
jobs = []
for j in src["jobs"]:
    if picks.get(j["id"], {}).get("seed"):
        continue
    j = dict(j, seeds=[11, 12])
    p = j["prompt"].replace(" that meets the skirt waistband", "").replace(" that meets the waistband", "")
    j["prompt"] = p.replace(" Modest round neckline", COVER + " Modest round neckline")
    jobs.append(j)
(HERE / "18_dress_fixes.json").write_text(json.dumps(
    {"name": "12_dresses", "notes": "0.2 fixes: dresses with no usable seed (bare tummy), long-choli prompt, seeds 11-12.",
     "jobs": jobs}, indent=1), encoding="utf-8")
print("18_dress_fixes", len(jobs), "items:", ", ".join(j["id"] for j in jobs))
