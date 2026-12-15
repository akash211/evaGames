"""0.4 turnaround (360) jobs for the items that have no views yet.

Part A (now): Eva's items other than hairstyles and dresses (those have views from 16/17): tops, bottoms, shoes,
bags, jewellery and accessories from picks 14, 19-23. Image 1 = Eva's base at that angle, image 2 = the item's
picked front. The sisters and Little Brother reuse these views, bent with their own view anchors.
Part B (--bodies, once 27_body_views is picked into art-src/template/models/<body>/view_<v>.png): the native items
of Young Woman, Dad, Little Brother and Bunny on their own base views.

Views fr, r, br, b (the app mirrors fl, l, bl); wrapped robes get all 7. One seed: a failed view is retried later.
  uv run python tools/artgen/jobs/make_round4_views.py [--bodies]"""
import argparse, json
from pathlib import Path

HERE = Path(__file__).parent
REPO = HERE.parents[2]

src = json.loads((HERE / "11_turnaround_items_v2.json").read_text(encoding="utf-8"))
TMPL = {}
for j in src["jobs"]:
    iid, v = j["id"].split("__")
    if iid == "we_dress_ballgown_rose" or (iid == "jp_dress_yukata_goldfish" and v not in TMPL):
        phrase = {"we_dress_ballgown_rose": "wearing a pink ballgown",
                  "jp_dress_yukata_goldfish": "wearing a yukata with its obi sash"}[iid]
        if phrase in j["prompt"]:
            TMPL.setdefault(v, (j["prompt"], phrase, j.get("negative")))
WRAPPED = ("kimono", "yukata", "hanfu", "jinbei")
EVA_PICKS = ["picks_14_accessories.json", "picks_19_tops.json", "picks_20_bottoms.json", "picks_21_footwear.json",
             "picks_22_bags.json", "picks_23_jewellery.json"]
SKIP = ("makeup", "sticker", "hair_", "_dress_")   # no views needed / already have views


def phrase_for(iid, name):
    n = name.lower()
    if "_shoes_" in iid:
        return f"wearing {n}"
    if "_bag" in iid:
        return f"carrying a {n}"
    if any(k in iid for k in ("_necklace_", "_earrings_", "_bangles_", "_bracelets_", "_eyewear_", "_hairacc_")):
        return f"wearing {n}"
    return f"wearing a {n}"


def view_jobs(iid, name, front, base_for_view, who_note=""):
    wrapped = any(w in iid for w in WRAPPED)
    views = ["fr", "r", "br", "b", "bl", "l", "fl"] if wrapped else ["fr", "r", "br", "b"]
    out = []
    for v in views:
        if v not in TMPL:
            continue
        prompt, phrase, neg = TMPL[v]
        prompt = prompt.replace(phrase, phrase_for(iid, name))
        if who_note:  # the templates were written for Eva
            for g, w in (("a little girl", "the figure"), ("the same girl", "the same figure"), ("girl", "figure")):
                prompt = prompt.replace(g, w)
            prompt += who_note
        if wrapped:
            prompt += " The robe stays wrapped with the wearer's left side over the right side."
        j = {"id": f"{iid}__{v}", "mode": "edit", "style": False, "inputs": [base_for_view(v), front],
             "seeds": [1], "prompt": prompt}
        if neg:
            j["negative"] = neg
        out.append(j)
    return out


def eva_jobs():
    have = {i["id"].split("core_", 1)[-1] for i in
            json.loads((REPO / "app/assets/packs/core/pack.json").read_text(encoding="utf-8"))["items"] if i.get("views")}
    out, seen = [], set()
    for pf in EVA_PICKS:
        f = REPO / "art-src/export" / pf
        if not f.exists():
            continue
        for iid, p in json.loads(f.read_text(encoding="utf-8")).items():
            if not p.get("seed") or iid in seen or iid in have or any(s in iid for s in SKIP):
                continue
            seen.add(iid)
            out += view_jobs(iid, p["job"]["name"], p["source"], lambda v: f"art-src/template/views/base_{v}.png")
    return out


BODY_NOTE = {"woman20": " The person is a young woman, not a child.", "dad": " The person is a grown man, not a child.",
             "boy7": " The child is a little boy.", "bunny": " The figure is a cartoon bunny, not a person."}


SISTERS = ("girl6", "girl11")  # their clothes bend from Eva's views, but their hairstyles are their own


def body_jobs():
    out = []
    for pf in ["picks_29_wardrobe_bodies.json", "picks_30_bags_bodies.json", "picks_31_jewel_bodies.json",
               "picks_28b_hair_bodies_v2.json", "picks_28_hair_bodies.json", "picks_35_retries_r4.json"]:
        f = REPO / "art-src/export" / pf
        if not f.exists():
            continue
        for iid, p in json.loads(f.read_text(encoding="utf-8")).items():
            body = iid.split("__")[0]
            hair = "__hair_" in iid
            if not p.get("seed") or (body not in BODY_NOTE and not (hair and body in SISTERS)):
                continue
            if iid in ("bunny__hairacc_bunny_5", "bunny__hairacc_bunny_6"):
                continue  # drew human hair: replaced by 35b
            if pf == "picks_28_hair_bodies.json" and body != "bunny":
                continue  # round-1 hairstyles kept the cap: the people use 28b
            if any(j["id"].startswith(iid + "__") for j in out):
                continue  # a later retry of an item already done
            if not (REPO / f"art-src/template/models/{body}/view_fr.png").exists():
                continue
            out += view_jobs(iid, p["job"]["name"], p["source"],
                             lambda v, b=body: f"art-src/template/models/{b}/view_{v}.png", BODY_NOTE.get(body, ""))
    return out


ap = argparse.ArgumentParser(); ap.add_argument("--bodies", action="store_true"); a = ap.parse_args()
if a.bodies:
    name, jobs, note = "34_views_bodies", body_jobs(), "0.4: 360 views of the native items on their own bodies"
else:
    name, jobs, note = "33_views_eva", eva_jobs(), "0.4: 360 views of Eva's tops, bottoms, shoes, bags, jewellery"
(HERE / f"{name}{'b' if name == '33_views_eva' else ''}.json").write_text(json.dumps({"name": name, "notes": note, "jobs": jobs}, indent=1), encoding="utf-8")
print(name, len(jobs), "jobs,", len(jobs), "images")
