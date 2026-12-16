"""0.4: export the round-4 picks (jobs 28-35) as items for their own bodies and merge them into pack.json; switch
the people models to their hair-cap base so hairstyles can be changed, with the first picked hairstyle as the
default.   uv run tools/assets/export_round4.py [--no-base]

Item ids: <picked id>_<body> (we_top_tee_stripe_woman20), with these renames so every id parses as
<collection>_<category>_<name> (ASSET_MANIFEST 5): hair_<body>_<k> stays as it is; hairacc_bunny_<k> ->
we_hairacc_bunny_<k>; we_bracelets_* -> we_bangles_*; makeup_<lid|lip|blush>_* -> core_makeup<x>_*;
makeup_sparkles and facepaint_* -> core_makeupblush_* (one face look at a time).
Later picks of the same item (retries 35, 35b) replace earlier ones. Items whose job has no usable seed are left
out."""
import argparse, json, subprocess, sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
E = REPO / "art-src/export/core"
PACK = REPO / "app/assets/packs/core/pack.json"
MODELS_JSON = REPO / "app/assets/packs/core/models.json"
PICKS = ["picks_28_hair_bodies.json", "picks_28b_hair_bodies_v2.json", "picks_29_wardrobe_bodies.json",
         "picks_30_bags_bodies.json", "picks_31_jewel_bodies.json", "picks_32_face_bodies.json",
         "picks_35_retries_r4.json", "picks_35b_retries_r4.json"]
PEOPLE = ["woman20", "dad", "girl6", "girl11", "boy7"]
DEFAULT_HAIR = {"boy7": "hair_boy7_2"}  # style 1 lets a strip of the cap show
# names for the bunny's head pieces 5 and 6 changed in 35b (party hat, flower crown)


def run(cmd):
    r = subprocess.run(cmd, cwd=REPO, capture_output=True, text=True, encoding="utf-8")
    if r.returncode:
        print(r.stdout[-1500:], r.stderr[-2500:]); sys.exit(f"failed: {' '.join(map(str, cmd[:8]))}")
    return r.stdout


def app_id(pid: str):
    body, rest = pid.split("__", 1)
    if rest.startswith("hair_"):
        return rest, body
    if rest.startswith("hairacc_"):
        return f"we_{rest}_{body}", body
    if rest.startswith("we_bracelets_"):
        rest = rest.replace("we_bracelets_", "we_bangles_", 1)
    if rest.startswith("makeup_") or rest.startswith("facepaint_"):
        kind = rest.split("_")[1]
        cat = {"lid": "makeuplid", "lip": "makeuplip", "blush": "makeupblush"}.get(kind, "makeupblush")
        name = rest.split("_", 1)[1] if rest.startswith("makeup_") and kind in ("lid", "lip", "blush") else rest
        name = name.split("_", 1)[1] if name.startswith(("lid_", "lip_", "blush_")) else name
        return f"core_{cat}_{name}_{body}", body
    return f"{rest}_{body}", body


def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--no-base", action="store_true"); a = ap.parse_args()
    chosen = {}
    for pf in PICKS:
        f = REPO / "art-src/export" / pf
        if not f.exists():
            continue
        for pid, p in json.loads(f.read_text(encoding="utf-8")).items():
            if not p.get("seed"):
                continue
            body = pid.split("__")[0]
            if pf == "picks_28_hair_bodies.json" and body != "bunny":
                continue  # round-1 hairstyles kept the swim cap: the people use 28b
            if pid in ("bunny__hairacc_bunny_5", "bunny__hairacc_bunny_6") and pf == "picks_28_hair_bodies.json":
                continue  # drew human hair: replaced by 35b
            chosen[pid] = p
    entries, hair_by_body = [], {}
    for pid, p in chosen.items():
        iid, body = app_id(pid)
        meta = p["job"]
        cmd = ["uv", "run", "tools/assets/export_item.py", "--app", "app", "--out-json", str(E / f"{iid}.json"),
               "--id", iid, "--part", f"{'front' if iid.startswith('hair_') else 'main'}=art-src/items/{pid}/main.png",
               "--name", meta.get("name", ""),
               "--tags", meta.get("tags", ""), "--bodies", body]
        if "_dress_" in iid:
            cmd += ["--z", "322"]
        run(cmd)
        e = json.loads((E / f"{iid}.json").read_text(encoding="utf-8"))
        entries.append(e)
        if e["slot"] == "hair":
            hair_by_body.setdefault(body, []).append(iid)
        print(iid)
    pack = json.loads(PACK.read_text(encoding="utf-8"))
    new = {e["id"] for e in entries}
    pack["items"] = [i for i in pack["items"] if i["id"] not in new] + entries
    PACK.write_text(json.dumps(pack, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    models = json.loads(MODELS_JSON.read_text(encoding="utf-8"))
    for m in models["models"]:
        mid = m["id"]
        if mid not in PEOPLE or not hair_by_body.get(mid):
            continue
        if not a.no_base:
            src = REPO / "art-src/template/models" / mid / "haircap_dark_v1.png"  # tools/assets/darken_cap.py
            out = E / f"_model_{mid}_haircap.json"
            run(["uv", "run", "tools/assets/export_base.py", "--app", "app", "--image", str(src), "--out-json", str(out),
                 "--rel", f"avatar/model_{mid}__haircap.webp"])
            base = json.loads(out.read_text(encoding="utf-8"))
            m["base"] = {k: base[k] for k in ("file", "offset", "size")}
        m["defaultHair"] = DEFAULT_HAIR.get(mid) or sorted(hair_by_body[mid])[0]
    MODELS_JSON.write_text(json.dumps(models, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(len(entries), "items exported and merged")


if __name__ == "__main__":
    main()
