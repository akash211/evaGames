"""Validate content packs against docs/ASSET_MANIFEST.md section 7.

Usage: uv run tools/assets/validate.py --app app [--release]
Exit code 1 on any error.
"""
import argparse, json, sys
from pathlib import Path
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image
import numpy as np
from common import (TEMPLATE_W, TEMPLATE_H, THUMB, PART_BUDGET_BYTES, PART_BUDGET_BYTES_BY_SLOT, ITEM_FILE_RE,
                    COLLECTIONS, CATEGORY_TO_SLOT, PARTS, VIEWS, MIRROR_OF, band_for, MIN_WARDROBE_Z)

# hair: "back" is optional for styles that do not fall behind the body (ASSET_MANIFEST section 4)
REQUIRED_PARTS = {"hair": {"front"}, "drape": {"front"}}


def check_base(base, assets, pack, errors, referenced):
    """The avatar base body (skin + innerwear for Phase 0). Must exist, fit the template and sit at z 200."""
    f = base.get("file", "")
    referenced.add(f)
    fp = assets / f
    if not fp.exists():
        errors.append(f"{pack}:base missing file {f}")
        return
    with Image.open(fp) as im:
        w, h = im.size
    if [w, h] != base.get("size"):
        errors.append(f"{pack}:base size {w}x{h} != manifest {base.get('size')}")
    x, y = base.get("offset", [-1, -1])
    if x < 0 or y < 0 or x + w > TEMPLATE_W or y + h > TEMPLATE_H:
        errors.append(f"{pack}:base outside template")
    if base.get("z") != 200:
        errors.append(f"{pack}:base z must be 200")
    if base.get("region"):
        check_region(base["region"], (w, h), assets, f"{pack}:base", errors, referenced)


def placed_size_ok(img_size, manifest_size, tol=3):
    """Views are stored at generator resolution and placed (stretched) in template space: the image may be
    smaller than its template rect, but with the same aspect as the front's 736x1440 -> 1024x2048 mapping."""
    sx, sy = TEMPLATE_W / 736, TEMPLATE_H / 1440
    return (abs(img_size[0] * sx - manifest_size[0]) <= tol and abs(img_size[1] * sy - manifest_size[1]) <= tol)         or list(img_size) == list(manifest_size)


def check_views(owner, views, mirrorable, assets, where, errors, referenced, region_required=False, warnings=None):
    """Turnaround views (ARCHITECTURE 4.8): known view ids, files exist and fit, a mirrorable layer has the
    twins it is flipped from."""
    for v, parts in views.items():
        if v not in VIEWS or v == "f":
            errors.append(f"{where}: unknown view '{v}'")
            continue
        for p in (parts if isinstance(parts, list) else [parts]):
            f = p["file"]
            referenced.add(f)
            if not f.endswith(f"_{v}.webp"):
                errors.append(f"{where}: view {v} file {f} must end in _{v}.webp")
            fp = assets / f
            if not fp.exists():
                errors.append(f"{where}: missing view file {f}")
                continue
            with Image.open(fp) as im:
                size = im.size
            if not placed_size_ok(size, p["size"]):
                errors.append(f"{where}: {f} size {size} does not match placed size {p['size']}")
            x, y = p["offset"]
            if x < 0 or y < 0 or x + p["size"][0] > TEMPLATE_W + 2 or y + p["size"][1] > TEMPLATE_H + 2:
                errors.append(f"{where}: {f} outside template")
            if region_required:
                if not p.get("region"):
                    errors.append(f"{where}: view {v} has no region map")
                else:
                    referenced.add(p["region"])
                    if not (assets / p["region"]).exists():
                        errors.append(f"{where}: missing region {p['region']}")
    if mirrorable:
        for v, twin in MIRROR_OF.items():
            if v not in views and twin not in views and views and warnings is not None:
                warnings.append(f"{where}: no {twin}/{v} view (the app snaps to the nearest view it has)")


def check_region(rel, size, assets, where, errors, referenced):
    """A region map (R skin, G hair, B lashes) must exist and match its layer's size."""
    referenced.add(rel)
    if not (assets / rel).exists():
        errors.append(f"{where}: missing region map {rel}")
        return
    with Image.open(assets / rel) as im:
        if im.size != tuple(size):
            errors.append(f"{where}: region map {rel} is {im.size}, layer is {tuple(size)}")


def check_face(face, assets, pack, errors, referenced):
    """Face sub-layers (ASSET_MANIFEST 3: eyes z 500, mouth z 535): files, sizes, template, complete set."""
    have = set()
    for p in face.get("parts", []):
        where = f"{pack}:face {p.get('channel')}:{p.get('state')}"
        have.add((p["channel"], p["state"]))
        referenced.add(p["file"])
        fp = assets / p["file"]
        if not fp.exists():
            errors.append(f"{where}: missing file {p['file']}")
            continue
        with Image.open(fp) as im:
            w, h = im.size
        if [w, h] != p["size"]:
            errors.append(f"{where}: size mismatch")
        x, y = p["offset"]
        if x < 0 or y < 0 or x + w > TEMPLATE_W or y + h > TEMPLATE_H:
            errors.append(f"{where}: outside template")
        if p["z"] not in (500, 535):
            errors.append(f"{where}: z {p['z']} not a face band")
        if p.get("region"):
            check_region(p["region"], (w, h), assets, where, errors, referenced)
    for need in (("eyes", "closed"), ("eyes", "giggle"), ("mouth", "giggle"), ("mouth", "bigsmile")):
        if need not in have:
            errors.append(f"{pack}:face missing {need[0]}:{need[1]}")


def check_recolor(rc, assets, pack, errors, referenced):
    for key in ("skinSource", "hairSource"):
        referenced.add(rc[key])
    files = [rc["skinSource"], rc["hairSource"]] + [p["file"] for p in rc.get("skin", []) + rc.get("hair", [])]
    for f in files:
        referenced.add(f)
        fp = assets / f
        if not fp.exists():
            errors.append(f"{pack}:recolor missing palette {f}")
            continue
        with Image.open(fp) as im:
            if im.size != (256, 1):
                errors.append(f"{pack}:recolor palette {f} is {im.size}, must be 256x1")
    if len(rc.get("skin", [])) != 10:
        errors.append(f"{pack}:recolor needs 10 skin tones (ART_DIRECTION 4.2)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--release", action="store_true")
    a = ap.parse_args()
    assets = a.app / "assets"
    errors, warnings = [], []
    referenced = set()

    packs = sorted((assets / "packs").glob("*/pack.json"))
    if not packs:
        errors.append("no packs found under assets/packs/*/pack.json")
    seen_ids = set()
    has_base = False
    for pack_path in packs:
        pack = json.loads(pack_path.read_text(encoding="utf-8"))
        base = pack.get("base")
        if base is not None:
            check_base(base, assets, pack_path.parent.name, errors, referenced)
            has_base = True
        if base is not None and base.get("views"):
            check_views("base", base["views"], base.get("mirrorable", False), assets, f"{pack_path.parent.name}:base",
                        errors, referenced, region_required=True)
        if pack.get("face"):
            check_face(pack["face"], assets, pack_path.parent.name, errors, referenced)
        if pack.get("recolor"):
            check_recolor(pack["recolor"], assets, pack_path.parent.name, errors, referenced)
        for item in pack.get("items", []):
            iid = item["id"]
            where = f"{pack_path.parent.name}:{iid}"
            if iid in seen_ids:
                errors.append(f"{where}: duplicate id")
            seen_ids.add(iid)
            slot = item["slot"]
            names = {p["part"] for p in item["parts"]}
            missing = REQUIRED_PARTS.get(slot, set()) - names
            if missing:
                errors.append(f"{where}: missing parts {sorted(missing)}")
            for p in item["parts"]:
                f = p["file"]
                referenced.add(f)
                fp = assets / f
                m = ITEM_FILE_RE.match(Path(f).name)
                if not m or m["collection"] not in COLLECTIONS or m["part"] not in PARTS \
                        or m["category"] not in CATEGORY_TO_SLOT:
                    errors.append(f"{where}: bad file name {f}")
                if not fp.exists():
                    errors.append(f"{where}: missing file {f}")
                    continue
                with Image.open(fp) as im:
                    w, h = im.size
                if [w, h] != p["size"]:
                    errors.append(f"{where}: {f} size {w}x{h} != manifest {p['size']}")
                x, y = p["offset"]
                if x < 0 or y < 0 or x + w > TEMPLATE_W or y + h > TEMPLATE_H:
                    errors.append(f"{where}: {f} outside template")
                budget = PART_BUDGET_BYTES_BY_SLOT.get(slot, PART_BUDGET_BYTES)
                if w * h * 4 > budget:
                    errors.append(f"{where}: {f} decoded size over {budget // 2**20} MB budget")
                z = p["z"]
                lo, hi = band_for(slot, p["part"])
                if not lo <= z <= hi:
                    errors.append(f"{where}: z {z} outside band {lo}-{hi}")
                if 200 <= z < MIN_WARDROBE_Z:
                    errors.append(f"{where}: z {z} in reserved body/innerwear band")
            if item.get("views"):
                check_views(iid, item["views"], item.get("mirrorable", False), assets, where, errors, referenced,
                            warnings=warnings)
                for v, parts in item["views"].items():
                    for p in parts:
                        lo, hi = band_for(slot, p["part"])
                        if not lo <= p["z"] <= hi:
                            errors.append(f"{where}: view {v} z {p['z']} outside band {lo}-{hi}")
            if item.get("recolor", {}).get("source"):
                referenced.add(item["recolor"]["source"])
                if not (assets / item["recolor"]["source"]).exists():
                    errors.append(f"{where}: missing source palette")
            t = item.get("thumb")
            if not t:
                errors.append(f"{where}: no thumb")
            else:
                referenced.add(t)
                tp = assets / t
                if not tp.exists():
                    errors.append(f"{where}: missing thumb {t}")
                else:
                    with Image.open(tp) as im:
                        if im.size != (THUMB, THUMB):
                            errors.append(f"{where}: thumb not {THUMB}x{THUMB}")
                        cov = (np.asarray(im.convert("RGBA"))[:, :, 3] > 8).mean()
                        if cov < 0.15:
                            warnings.append(f"{where}: thumb coverage {cov:.0%} < 15%")

    if packs and not has_base:
        errors.append("no pack defines the avatar base body (modesty rule N2: base + innerwear is always drawn)")

    # orphans
    for folder in ("wardrobe", "hair", "avatar", "palettes"):
        d = assets / folder
        for fp in [*d.rglob("*.webp"), *d.rglob("*.png")] if d.exists() else []:
            rel = fp.relative_to(assets).as_posix()
            if rel not in referenced:
                warnings.append(f"orphan file {rel}")

    if a.release and (assets / "_placeholder").exists() and any((assets / "_placeholder").iterdir()):
        errors.append("release build contains assets/_placeholder files")

    for w in warnings:
        print("WARN ", w)
    for e in errors:
        print("ERROR", e)
    print(f"{len(seen_ids)} items, {len(errors)} errors, {len(warnings)} warnings")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
