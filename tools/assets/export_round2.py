"""0.2 content: export every auto-picked item (art-src/export/picks_<job>.json) and rebuild packs/core/pack.json.

  uv run python tools/assets/export_round2.py [--version 0.4.0]

Keeps the Phase 0 items and the turnaround views (art-src/export/core/_views.json), re-runs make_palettes so new
hairstyles get recolour sources, then validates.
"""
import argparse, json, subprocess, sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
E = REPO / "art-src/export/core"
JOBS = ["12_dresses", "13_hairstyles", "14_accessories", "15_makeup",
        "19_tops", "20_bottoms", "21_footwear", "22_bags", "23_jewellery"]  # 0.3 wardrobe
OLD = ["hair_bob_wavy", "hair_puffs_curly", "hair_long_wavy",
       "we_dress_ballgown_rose", "jp_dress_yukata_goldfish", "in_dress_lehenga_peacock"]
SPLIT = 761  # hair below the shoulder line is drawn behind the body ...
NO_SPLIT = {"hair_braid_long", "hair_braids_two", "hair_ponytail_side"}  # ... unless it falls forward over the chest


def run(cmd):
    r = subprocess.run(cmd, cwd=REPO, capture_output=True, text=True, encoding="utf-8")
    if r.returncode:
        print(r.stdout[-2000:], r.stderr[-3000:]); sys.exit(f"failed: {' '.join(map(str, cmd[:6]))}")
    return r.stdout


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", default="0.4.0")
    a = ap.parse_args()
    new = []
    for job in JOBS:
        p = REPO / "art-src/export" / f"picks_{job}.json"
        if not p.exists():
            print("no picks for", job); continue
        for iid, pick in json.loads(p.read_text(encoding="utf-8")).items():
            if not pick.get("seed"):
                print("skip (no usable seed):", iid); continue
            meta = pick["job"]
            cmd = ["uv", "run", "tools/assets/export_item.py", "--app", "app", "--out-json", str(E / f"{iid}.json"),
                   "--id", iid, "--part", f"{'front' if iid.startswith('hair_') else 'main'}=art-src/items/{iid}/main.png",
                   "--name", meta.get("name", ""), "--tags", meta.get("tags", ""),
                   "--bodies", ",".join(meta.get("bodies", []))]
            if iid.startswith("hair_") and iid not in NO_SPLIT:
                cmd += ["--split-y", str(SPLIT)]
            if "_dress_" in iid:
                cmd += ["--z", "322"]
            run(cmd)
            new.append(iid)
    print(f"exported {len(new)} new items")
    seg = "art-src/template/base_haircap_v1.seg.png"
    run(["uv", "run", "tools/assets/make_palettes.py", "--app", "app", "--labels", seg])
    items = [str(E / f"{i}.json") for i in OLD + new]
    mi = E / "_model_items.json"  # 0.3 model starter wardrobes (export_models.py)
    if mi.exists():
        items += json.loads(mi.read_text(encoding="utf-8"))
    print(run(["uv", "run", "tools/assets/build_pack.py", "--app", "app", "--pack", "core", "--version", a.version,
               "--base", str(E / "_base.json"), "--face", str(E / "_face.json"), "--palettes", str(E / "_palettes.json"),
               "--views", str(E / "_views.json"), *items]).strip())
    print(run(["uv", "run", "tools/assets/validate.py", "--app", "app"]).strip()[-1500:])


if __name__ == "__main__":
    main()
