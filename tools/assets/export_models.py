"""0.3 models: export each picked model's base body and its starter wardrobe, and mark it ready in models.json.

  uv run tools/assets/export_models.py            (then export_round2.py rebuilds pack.json with these items)

For every model with art-src/template/models/<m>/base_v1.png:
  - base: export_base.py on base_v1.png (the model's own hair is part of the body: there are no hairstyles fitted
    to the new models yet) -> app/assets/avatar/model_<m>__base.webp
  - items: every auto-pick in art-src/export/picks_26_models_starter.json for that model, exported with the id
    "<item id>_<model>" (e.g. we_top_tee_rainbow_girl11) and bodies=[<model>], so they never show on Eva
  - models.json: ready, base entry, starter = the first picked top + bottom + shoes (or the first dress)
Writes art-src/export/core/_model_items.json (the exported item entries) for export_round2.py.
"""
import json, subprocess, sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
E = REPO / "art-src/export/core"
MODELS_JSON = REPO / "app/assets/packs/core/models.json"


def run(cmd):
    r = subprocess.run(cmd, cwd=REPO, capture_output=True, text=True, encoding="utf-8")
    if r.returncode:
        print(r.stdout[-2000:], r.stderr[-3000:]); sys.exit(f"failed: {' '.join(map(str, cmd[:6]))}")
    return r.stdout


def main():
    models = json.loads(MODELS_JSON.read_text(encoding="utf-8"))
    picks_p = REPO / "art-src/export/picks_26_models_starter.json"
    picks = json.loads(picks_p.read_text(encoding="utf-8")) if picks_p.exists() else {}
    exported = []
    for m in models["models"]:
        mid = m["id"]
        src = REPO / "art-src/template/models" / mid / "base_v1.png"
        if mid == "girl" or not src.exists():
            continue
        out = E / f"_model_{mid}_base.json"
        run(["uv", "run", "tools/assets/export_base.py", "--app", "app", "--image", str(src), "--out-json", str(out),
             "--rel", f"avatar/model_{mid}__base.webp", *(["--by-colour"] if mid == "bunny" else [])])
        base = json.loads(out.read_text(encoding="utf-8"))
        ids = []
        for pid, pick in picks.items():
            if pid.split("__")[0] != mid or not pick.get("seed"):
                continue
            iid = f"{pid.split('__', 1)[1]}_{mid}"
            meta = pick["job"]
            cmd = ["uv", "run", "tools/assets/export_item.py", "--app", "app", "--out-json", str(E / f"{iid}.json"),
                   "--id", iid, "--part", f"main=art-src/items/{pid}/main.png", "--name", meta.get("name", ""),
                   "--tags", meta.get("tags", ""), "--bodies", mid]
            if "_dress_" in iid:
                cmd += ["--z", "322"]
            run(cmd)
            ids.append(iid)
            exported.append(str(E / f"{iid}.json"))
        if not ids:
            print(f"{mid}: base exported, no starter items picked yet: not ready"); continue

        def first(cat):
            return next((i for i in ids if f"_{cat}_" in i), None)
        starter = [i for i in (first("top"), first("bottom")) if i] or [i for i in (first("dress"),) if i]
        if first("shoes"):
            starter.append(first("shoes"))
        m.update({"ready": True, "base": {k: base[k] for k in ("file", "offset", "size")}, "starter": starter})
        m.pop("defaultHair", None)
        print(f"{mid}: ready, {len(ids)} items, starter {starter}")
    MODELS_JSON.write_text(json.dumps(models, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    (E / "_model_items.json").write_text(json.dumps(exported, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
