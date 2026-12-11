"""Turnaround (360) jobs for the 0.2 items, for the overnight local GPU queue.
Uses the prompts of 11_turnaround_items_v2 as templates (the garment phrase is swapped), the item's picked front
image as image 2, and the base views as image 1. Hairstyles first (they show most while turning), then dresses.
Wrapped robes (kimono, yukata, hanfu) are asymmetric, so they get all 7 views; everything else gets fr, r, br, b
(mirrored in the app). Seeds 1-2.   uv run python tools/artgen/jobs/make_turnaround_queue.py"""
import json
from pathlib import Path

HERE = Path(__file__).parent
REPO = HERE.parents[2]
src = json.loads((HERE / "11_turnaround_items_v2.json").read_text(encoding="utf-8"))
tmpl = {}
for j in src["jobs"]:
    iid, v = j["id"].split("__")
    kind = "hair" if iid.startswith("hair") else "dress"
    if (kind, v) not in tmpl:
        phrase = {"hair_bob_wavy": "with wavy bob", "we_dress_ballgown_rose": "wearing a pink ballgown",
                  "jp_dress_yukata_goldfish": "wearing a yukata with its obi sash"}.get(iid)
        if phrase and phrase in j["prompt"]:
            tmpl[(kind, v)] = (j["prompt"], phrase, j.get("negative"))
# dress bl/l/fl exist only for the yukata; fr/r/br/b templates come from the ballgown
WRAPPED = ("kimono", "yukata", "hanfu")


def jobs_for(picks_file: str, kind: str):
    picks = json.loads((REPO / "art-src/export" / picks_file).read_text(encoding="utf-8"))
    out = []
    for iid, p in picks.items():
        if not p.get("seed"):
            continue
        name = p["job"]["name"]
        wrapped = any(w in iid for w in WRAPPED)
        views = ["fr", "r", "br", "b", "bl", "l", "fl"] if wrapped else ["fr", "r", "br", "b"]
        phrase_new = f"with a {name.lower()} hairstyle" if kind == "hair" else f"wearing a {name.lower()}"
        for v in views:
            key = (kind, v) if (kind, v) in tmpl else ("dress", v)
            prompt, phrase, neg = tmpl[key]
            prompt = prompt.replace(phrase, phrase_new)
            if wrapped:
                prompt += " The robe stays wrapped with the wearer's left side over the right side."
            job = {"id": f"{iid}__{v}", "mode": "edit", "style": False,
                   "inputs": [f"art-src/template/views/base_{v}.png", p["source"]], "seeds": [1, 2], "prompt": prompt}
            if neg:
                job["negative"] = neg
            out.append(job)
    return out


for name, picks, kind in [("16_turnaround_hair", "picks_13_hairstyles.json", "hair"),
                          ("17_turnaround_dresses", "picks_12_dresses.json", "dress")]:
    jobs = jobs_for(picks, kind)
    (HERE / f"{name}.json").write_text(json.dumps({"name": name, "notes": "0.2 turnaround views (overnight local GPU)",
                                                   "jobs": jobs}, indent=1), encoding="utf-8")
    print(name, len(jobs), "jobs,", 2 * len(jobs), "images")
