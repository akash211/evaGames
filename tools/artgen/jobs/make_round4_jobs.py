"""Writes the 0.4.0 content job files (27-33): every model gets every section (docs/MATRIX_0.4.md).
Run: uv run python tools/artgen/jobs/make_round4_jobs.py

0.4.0 rule (Akash, 2026-12-11): no section of any model may look empty, "soon" or unusable. Each body type
(docs/ARCHITECTURE.md 4.10) gets, drawn natively on its own hair-cap base: 6 tops, 6 bottoms, 6 dresses/outfits,
6 footwear, 6 hairstyles, 4 bags, 4 jewellery/accessories, and makeup or face paint. Items a body already has count
towards the 6. Eva's own wardrobe is already complete. All fronts: 3 seeds, picked by tools/artgen/autopick.py.

Files:
  27_body_views     non-front base views (fr, r, br, b) of each body, so the 360 arrows work for every model
  28_hair_bodies    hairstyles per body (bunny: ear bows and fur tufts)
  29_wardrobe_bodies clothes and shoes per body
  30_bags_bodies    bags per body (must not move the arm: autopick armcheck)
  31_jewel_bodies   jewellery and accessories per body
  32_face_bodies    makeup (girls, woman) or face paint (boy, dad, bunny) per body
Item turnaround views (33+) are written by make_round4_views.py once the fronts are picked.
Modesty: no bare midriff or shoulders, kids' heels <= 2 cm, kimono/hanfu/hanbok left over right.
"""
import json
from pathlib import Path

HERE = Path(__file__).parent
REPO = HERE.parents[2]


def mp(m, f):
    return f"art-src/template/models/{m}/{f}"


# body -> (who, pronoun phrase, regions). Adults have smaller heads, so their upper region starts higher.
CHILD_R = {"upper": [0.1, 0.17, 0.9, 0.52], "lower": [0.1, 0.38, 0.9, 0.95], "feet": [0.15, 0.85, 0.85, 1.0],
           "head": [0.15, 0.0, 0.85, 0.2], "ears": [0.2, 0.12, 0.8, 0.3], "neck": [0.3, 0.17, 0.7, 0.38],
           "wrists": [0.0, 0.3, 1.0, 0.62], "bag": [0.0, 0.15, 1.0, 0.8], "face": [0.25, 0.05, 0.75, 0.25]}
ADULT_R = {"upper": [0.1, 0.12, 0.9, 0.5], "lower": [0.1, 0.4, 0.9, 0.95], "feet": [0.15, 0.88, 0.85, 1.0],
           "head": [0.2, 0.0, 0.8, 0.14], "ears": [0.25, 0.06, 0.75, 0.18], "neck": [0.3, 0.1, 0.7, 0.3],
           "wrists": [0.0, 0.35, 1.0, 0.6], "bag": [0.0, 0.1, 1.0, 0.8], "face": [0.3, 0.02, 0.7, 0.16]}
# The bunny stands lower in the picture (long ears above a round head): its own regions.
BUNNY_R = {"upper": [0.1, 0.52, 0.9, 0.76], "lower": [0.1, 0.68, 0.9, 0.95], "feet": [0.15, 0.88, 0.85, 1.0],
           "head": [0.1, 0.0, 0.9, 0.5], "ears": [0.1, 0.0, 0.9, 0.35], "neck": [0.25, 0.5, 0.75, 0.62],
           "wrists": [0.0, 0.5, 1.0, 0.75], "bag": [0.0, 0.45, 1.0, 0.92], "face": [0.25, 0.3, 0.75, 0.56]}
BODIES = {
    "girl6": ("this exact little girl", "her", CHILD_R),
    "girl11": ("this exact girl", "her", CHILD_R),
    "boy7": ("this exact boy", "his", CHILD_R),
    "woman20": ("this exact young woman", "her", ADULT_R),
    "dad": ("this exact man", "his", ADULT_R),
    "bunny": ("this exact bunny", "its", BUNNY_R),
}
NEG = ("photo, 3d render, black outlines, blurry, lowres, extra fingers, extra arm, text, watermark, bare midriff, "
       "crop top, cropped feet, cropped head")


def keep(pro):
    return (f" Change nothing else: keep {pro} pose, arms, hands, body, face, hair cap, skin and the white background "
            "exactly the same. Same illustration style.")


def noarm(pro):
    return (f" Both of {pro} arms and hands stay exactly where they are: do not move, bend or raise either arm, and "
            "do not draw a second arm or hand.")


def job(m, iid, name, tags, prompt, region, kind="clothes", **extra):
    hc = mp(m, "haircap_v1.png")
    j = {"id": f"{m}__{iid}", "mode": "edit", "inputs": [hc], "seeds": [1, 2, 3], "kind": kind, "base": hc,
         "region": region, "name": name, "tags": tags, "bodies": [m], "negative": NEG, "prompt": prompt}
    j.update(extra)
    return j


# ---- wardrobe: (id, name, tags, region key or None for a full outfit, description) ----------------------------
WARDROBE = {
    "girl6": [
        ("we_top_hoodie_yellow", "Sunny Hoodie", "western,sporty", "upper", "a yellow hoodie with long sleeves, hood down, to the hips"),
        ("we_top_cardigan_pink", "Pink Cardigan", "western,cosy", "upper", "a soft pink knitted cardigan buttoned over a white tee, to the hips"),
        ("in_top_kurti_mini", "Little Kurti", "indian,everyday", "upper", "a short orange cotton kurti with a small white block print, elbow sleeves, to mid-thigh"),
        ("we_top_tee_rainbow", "Rainbow Tee", "western,everyday", "upper", "a white t-shirt with a rainbow print, to the hips"),
        ("we_top_sweater_heart", "Heart Jumper", "western,winter", "upper", "a red knitted jumper with a white heart, long sleeves, to the hips"),
        ("we_bottom_skirt_tutu", "Tutu Skirt", "western,party", "lower", "a lilac tulle tutu skirt to the knees over lilac leggings"),
        ("we_bottom_jeans_girl6", "Jeans", "western,everyday", "lower", "full-length blue jeans with rolled cuffs"),
        ("we_bottom_shorts_denim", "Denim Shorts", "western,summer", "lower", "knee-length denim shorts"),
        ("we_bottom_skirt_pleat", "Pleated Skirt", "western,school", "lower", "a navy pleated skirt to the knees"),
        ("we_dress_party_pink", "Party Dress", "western,party", None, "a pink party dress with short puff sleeves and a full skirt to the knees"),
        ("jp_dress_kimono_kids", "Kids' Kimono", "japanese,cultural", None, "a red children's kimono with white flowers, wrapped left side over right, with a yellow obi sash, to the ankles"),
        ("we_shoes_wellies_yellow", "Yellow Wellies", "western,rain", "feet", "yellow rubber rain boots to mid-calf"),
        ("we_shoes_maryjane_red", "Red Mary Janes", "western,party", "feet", "red Mary Jane shoes with white socks"),
    ],
    "girl11": [
        ("we_top_shirt_denim", "Denim Shirt", "western,everyday", "upper", "a light denim shirt buttoned up, long sleeves rolled to the elbow, to the hips"),
        ("we_top_sweater_cream", "Cream Jumper", "western,winter", "upper", "a cream cable-knit jumper with long sleeves, to the hips"),
        ("in_top_kurti_yellow", "Yellow Kurti", "indian,everyday", "upper", "a yellow cotton kurti with white embroidery, three-quarter sleeves, to mid-thigh"),
        ("we_top_tee_star", "Star Tee", "western,everyday", "upper", "a navy t-shirt with a gold star, to the hips"),
        ("we_bottom_leggings_black", "Leggings", "western,sporty", "lower", "full-length black leggings"),
        ("we_bottom_skirt_denim", "Denim Skirt", "western,everyday", "lower", "a denim A-line skirt to the knees"),
        ("we_bottom_trousers_check", "Check Trousers", "western,smart", "lower", "full-length red tartan trousers"),
        ("in_bottom_palazzo", "Palazzo", "indian,everyday", "lower", "wide white palazzo trousers to the ankles"),
        ("we_dress_party_navy", "Navy Party Dress", "western,party", None, "a navy velvet party dress with short sleeves and a full skirt to the knees"),
        ("kr_dress_hanbok_girl", "Hanbok", "korean,cultural,festive", None, "a girl's Korean hanbok with a pink jeogori jacket closed left over right with a ribbon tie, and a long full blue chima skirt"),
        ("we_dress_pinafore_green", "Green Pinafore", "western,everyday", None, "a green corduroy pinafore dress over a white long-sleeved tee, to the knees"),
        ("we_shoes_boots_ankle", "Ankle Boots", "western,winter", "feet", "brown flat ankle boots"),
        ("we_shoes_sandals_tan", "Tan Sandals", "western,summer", "feet", "tan flat sandals with closed toes"),
        ("in_shoes_juttis_girl11", "Juttis", "indian,festive", "feet", "embroidered pink juttis"),
        ("we_shoes_maryjane_black", "Black Mary Janes", "western,party", "feet", "black flat Mary Jane shoes with white socks"),
    ],
    "boy7": [
        ("we_top_shirt_check_boy", "Check Shirt", "western,everyday", "upper", "a red and blue checked shirt with short sleeves, buttoned"),
        ("we_top_polo_boy", "Polo Shirt", "western,sporty", "upper", "a yellow polo shirt"),
        ("we_top_sweater_boy", "Stripy Jumper", "western,winter", "upper", "a blue and white striped jumper with long sleeves"),
        ("we_top_tee_rocket", "Rocket Tee", "western,everyday", "upper", "an orange t-shirt with a rocket print"),
        ("we_bottom_joggers_grey", "Joggers", "western,sporty", "lower", "full-length grey joggers"),
        ("we_bottom_shorts_denim_boy", "Denim Shorts", "western,summer", "lower", "knee-length denim shorts"),
        ("we_bottom_chinos_boy", "Chinos", "western,smart", "lower", "full-length navy chino trousers"),
        ("in_bottom_dhoti_boy", "Dhoti Pants", "indian,festive", "lower", "cream dhoti pants with neat pleats, to the ankles"),
        ("jp_dress_jinbei_boy", "Jinbei", "japanese,summer", None, "a blue Japanese jinbei summer set: a short-sleeved top tied left over right and matching knee-length shorts"),
        ("we_dress_dungarees_boy", "Dungarees", "western,playful", None, "blue denim dungarees over a red t-shirt"),
        ("we_dress_raincoat_boy", "Raincoat", "western,rain", None, "a green hooded raincoat buttoned to the knees, hood down, over jeans"),
        ("we_shoes_wellies_boy", "Wellies", "western,rain", "feet", "green rubber rain boots to mid-calf"),
        ("we_shoes_boots_boy", "Boots", "western,winter", "feet", "brown lace-up boots"),
        ("in_shoes_mojari_boy", "Mojaris", "indian,festive", "feet", "gold embroidered mojari shoes"),
        ("we_shoes_slipons_boy", "Slip-ons", "western,everyday", "feet", "checked black and white slip-on canvas shoes"),
    ],
    "woman20": [
        ("we_top_tee_stripe", "Stripy Tee", "western,everyday", "upper", "a navy and white striped t-shirt with short sleeves, tucked in"),
        ("we_top_sweater_woman", "Cosy Jumper", "western,winter", "upper", "a dusty pink knitted jumper with long sleeves, to the hips"),
        ("we_top_shirt_denim_w", "Denim Shirt", "western,everyday", "upper", "a light denim shirt buttoned up, long sleeves rolled to the elbow, to the hips"),
        ("in_top_kurti_short", "Short Kurti", "indian,everyday", "upper", "a short mustard cotton kurti with a white print and three-quarter sleeves, to mid-thigh"),
        ("we_top_cardigan_woman", "Cardigan", "western,smart", "upper", "a cream cardigan buttoned over a white top, long sleeves, to the hips"),
        ("we_top_hoodie_woman", "Hoodie", "western,sporty", "upper", "a lavender hoodie with long sleeves, hood down, to the hips"),
        ("we_bottom_skirt_midi_w", "Midi Skirt", "western,everyday", "lower", "a flowing sage-green midi skirt to mid-calf"),
        ("we_bottom_trousers_wide", "Wide Trousers", "western,smart", "lower", "full-length wide beige trousers"),
        ("in_bottom_palazzo_w", "Palazzo", "indian,everyday", "lower", "wide white palazzo trousers to the ankles"),
        ("we_bottom_joggers_w", "Joggers", "western,sporty", "lower", "full-length grey joggers"),
        ("we_bottom_skirt_denim_w", "Denim Skirt", "western,everyday", "lower", "a denim A-line skirt to below the knees"),
        ("in_dress_saree_blue", "Saree", "indian,cultural,festive", None, "a royal blue silk saree with a gold border, draped neatly with the pallu over the left shoulder, and a matching elbow-sleeved blouse; the midriff fully covered by the drape"),
        ("in_dress_anarkali_w", "Anarkali", "indian,festive", None, "a long peach anarkali suit with gold embroidery and full sleeves, to the ankles, with a light dupatta"),
        ("jp_dress_kimono_w", "Kimono", "japanese,cultural", None, "a lilac kimono with white cranes, wrapped left side over right, with a deep red obi sash, to the ankles"),
        ("we_dress_shirtdress", "Shirt Dress", "western,smart", None, "a modest light blue shirt dress with elbow sleeves and a belt, to mid-calf"),
        ("we_shoes_sneakers_w", "White Sneakers", "western,sporty", "feet", "white sneakers"),
        ("we_shoes_boots_w", "Ankle Boots", "western,winter", "feet", "brown flat ankle boots"),
        ("we_shoes_sandals_w", "Sandals", "western,summer", "feet", "tan flat strappy sandals"),
        ("in_shoes_kolhapuri_w", "Kolhapuris", "indian,everyday", "feet", "brown Kolhapuri leather sandals"),
    ],
    "dad": [
        ("we_top_tee_dad", "Plain Tee", "western,everyday", "upper", "a plain navy t-shirt"),
        ("we_top_hoodie_dad", "Hoodie", "western,sporty", "upper", "a grey hoodie with long sleeves, hood down"),
        ("we_top_shirt_white", "White Shirt", "western,smart", "upper", "a white long-sleeved shirt, buttoned, tucked in"),
        ("we_bottom_shorts_dad", "Shorts", "western,summer", "lower", "knee-length khaki shorts"),
        ("we_bottom_joggers_dad", "Joggers", "western,sporty", "lower", "full-length black joggers"),
        ("we_bottom_trousers_grey", "Smart Trousers", "western,smart", "lower", "full-length grey trousers"),
        ("in_bottom_pajama_dad", "Pajama", "indian,everyday", "lower", "loose white cotton pajama trousers to the ankles"),
        ("in_dress_sherwani_dad", "Sherwani", "indian,festive", None, "a cream and gold sherwani to the knees with churidar trousers"),
        ("jp_dress_yukata_dad", "Yukata", "japanese,summer", None, "a navy yukata with a thin white stripe, wrapped left side over right, with a grey obi belt"),
        ("we_dress_tracksuit_dad", "Tracksuit", "western,sporty", None, "a matching blue tracksuit jacket zipped up and trousers"),
        ("we_dress_raincoat_dad", "Raincoat", "western,rain", None, "a yellow raincoat to the knees over jeans"),
        ("we_shoes_boots_dad", "Boots", "western,winter", "feet", "brown lace-up boots"),
        ("we_shoes_sandals_dad", "Sandals", "western,summer", "feet", "brown leather sandals"),
        ("in_shoes_mojari_dad", "Mojaris", "indian,festive", "feet", "gold embroidered mojari shoes"),
        ("we_shoes_oxford_dad", "Smart Shoes", "western,smart", "feet", "black polished lace-up shoes"),
    ],
    "bunny": [
        ("we_top_bunny_hoodie", "Hoodie", "western,sporty", "upper", "a tiny blue hoodie, hood down between the ears"),
        ("we_top_bunny_sweater", "Jumper", "western,winter", "upper", "a red knitted jumper with a white carrot"),
        ("we_top_bunny_shirt", "Check Shirt", "western,everyday", "upper", "a small green checked shirt with short sleeves"),
        ("we_top_bunny_cardigan", "Cardigan", "western,cosy", "upper", "a lilac knitted cardigan"),
        ("we_top_bunny_tee_heart", "Heart Tee", "western,everyday", "upper", "a white t-shirt with a pink heart"),
        ("we_bottom_bunny_shorts", "Shorts", "western,summer", "lower", "little blue shorts"),
        ("we_bottom_bunny_jeans", "Jeans", "western,everyday", "lower", "little full-length blue jeans"),
        ("we_bottom_bunny_tutu", "Tutu", "western,party", "lower", "a pink tulle tutu skirt"),
        ("we_bottom_bunny_dungaree_shorts", "Check Shorts", "western,playful", "lower", "little red check shorts"),
        ("we_bottom_bunny_leggings", "Leggings", "western,sporty", "lower", "little striped leggings"),
        ("we_dress_bunny_party", "Party Dress", "western,party", None, "a little yellow party dress with a white collar"),
        ("jp_dress_bunny_kimono", "Kimono", "japanese,cultural", None, "a little pink kimono with white flowers, wrapped left side over right, with a red obi sash"),
        ("we_dress_bunny_pyjamas", "Pyjamas", "western,cosy", None, "blue pyjamas with little moons and stars"),
        ("we_shoes_bunny_wellies", "Wellies", "western,rain", "feet", "tiny yellow rain boots"),
        ("we_shoes_bunny_boots", "Boots", "western,winter", "feet", "tiny brown boots with white fur trim"),
        ("we_shoes_bunny_sandals", "Sandals", "western,summer", "feet", "tiny red sandals"),
        ("we_shoes_bunny_slippers", "Slippers", "western,cosy", "feet", "fluffy carrot-shaped slippers"),
        ("we_shoes_bunny_maryjane", "Mary Janes", "western,party", "feet", "tiny shiny blue Mary Jane shoes"),
        ("we_shoes_bunny_sneakers2", "Sneakers", "western,sporty", "feet", "tiny white sneakers with pink laces"),
    ],
}

HAIR = {  # 6 per body; bunny: ear and head pieces in place of hairstyles
    "girl6": ["two high pigtails with pink bobbles", "a short bob with a fringe", "two short plaits tied with ribbons",
              "a high bun with a scrunchie", "long straight hair to the shoulders with a headband",
              "soft curly hair to the shoulders"],
    "girl11": ["a long side braid over one shoulder", "a high ponytail with a scrunchie", "a short bob",
               "long wavy hair to the middle of the back", "a neat bun at the back of the head",
               "two long plaits"],
    "boy7": ["a short neat side parting", "short spiky hair", "short curly hair", "a short buzz cut",
             "a little longer hair with a fringe", "short hair swept up at the front"],
    "woman20": ["a long braid over one shoulder", "a neat low bun", "long straight hair to the middle of the back",
                "a shoulder-length bob", "long curly hair", "a high ponytail"],
    "dad": ["short neat hair with a side parting", "a short buzz cut", "short curly hair",
            "slightly longer swept-back hair", "short spiky hair", "short hair with a quiff"],
    "bunny": ["a fluffy fur tuft on top of the head between the ears", "a big pink bow on one ear",
              "a little straw sun hat between the ears", "a daisy behind one ear",
              "a tiny knitted beanie between the ears", "a sparkly tiara between the ears"],
}
BAGS = {
    "child": [("we_bag_cross_star", "Star Bag", "a small yellow star-shaped crossbody bag on a thin strap across the body"),
              ("we_bag_cross_strawberry", "Strawberry Bag", "a small red strawberry crossbody bag on a thin strap across the body"),
              ("we_bag_cross_denim", "Denim Bag", "a small denim crossbody bag with a button flap on a strap across the body"),
              ("we_bag_cross_cat", "Kitty Bag", "a small round kitty-face crossbody bag on a thin pink strap across the body")],
    "adult": [("we_bag_cross_leather", "Crossbody Bag", "a brown leather crossbody bag on a strap across the body"),
              ("we_bag_cross_canvas", "Canvas Bag", "a green canvas messenger bag on a strap across the body"),
              ("we_bag_cross_red", "Red Bag", "a small red crossbody bag on a thin strap across the body"),
              ("in_bag_cross_embroidered", "Embroidered Bag", "a small embroidered Indian crossbody bag with mirror work on a strap across the body")],
}
JEWEL = {  # (id, name, region key, description); boys and dad get accessories in place of jewellery
    "girls": [("we_necklace_heart", "Heart Necklace", "neck", "a thin gold necklace with a small heart pendant"),
              ("we_earrings_studs", "Star Studs", "ears", "tiny gold star stud earrings"),
              ("in_bangles_glass", "Glass Bangles", "wrists", "a few colourful glass bangles on each wrist"),
              ("we_hairacc_clips", "Hair Clips", "head", "two little sparkly hair clips on one side")],
    "boys": [("we_hairacc_cap", "Cap", "head", "a red baseball cap"), ("we_eyewear_sunglasses", "Sunglasses", "face", "round sunglasses"),
             ("we_bracelets_watch", "Watch", "wrists", "a simple watch on the left wrist"),
             ("we_necklace_bowtie", "Bow Tie", "neck", "a red bow tie at the collar")],
    "bunny": [("we_necklace_bunny_bell", "Bell Collar", "neck", "a pink ribbon collar with a tiny golden bell"),
              ("we_eyewear_bunny_glasses", "Glasses", "face", "round red glasses"),
              ("we_bracelets_bunny", "Bracelet", "wrists", "a little beaded bracelet on one paw"),
              ("we_necklace_bunny_scarf", "Scarf", "neck", "a small striped scarf")],
}
FACE = {  # makeup for girls and the woman (soft, play-style), face paint for the others
    "girls": [("makeup_blush_pink", "Pink Blush", "soft pink blush on both cheeks"),
              ("makeup_lip_rose", "Rose Lips", "a soft rose lip tint"),
              ("makeup_lid_lilac", "Lilac Shimmer", "a light lilac shimmer on both eyelids"),
              ("makeup_sparkles", "Face Sparkles", "tiny silver sparkles on the cheekbones")],
    "paint": [("facepaint_tiger", "Tiger Stripes", "orange and black tiger-stripe face paint on the cheeks and forehead, the eyes and mouth clear"),
              ("facepaint_superhero", "Hero Mask", "a blue superhero mask painted around the eyes"),
              ("facepaint_stars", "Star Cheeks", "a few painted gold stars on both cheeks"),
              ("facepaint_rainbow", "Rainbow", "a small painted rainbow on one cheek")],
}


def wardrobe(m):
    who, pro, R = BODIES[m]
    out = []
    for iid, name, tags, reg, desc in WARDROBE[m]:
        region = R[reg] if reg else [0.05, 0.12, 0.95, 0.97]
        heel = " Flat soles." if reg == "feet" else ""
        out.append(job(m, iid, name, tags, f"Put {desc} on {who}.{heel} Modest and age-appropriate: no bare midriff, "
                       f"no bare shoulders.{keep(pro)}", region))
    return out


def hair(m):
    who, pro, R = BODIES[m]
    out = []
    for k, desc in enumerate(HAIR[m], 1):
        if m == "bunny":
            prompt = f"Give {who} {desc}. Keep the ears, face, fur, pose and the white background exactly the same. Same illustration style."
            out.append(job(m, f"hairacc_bunny_{k}", ["Fur Tuft", "Pink Bow", "Sun Hat", "Daisy", "Beanie", "Tiara"][k - 1], "bunny",
                           prompt, R["head"], kind="diff"))
        else:
            prompt = (f"Give {who} a new hairstyle: {desc}, glossy painted hair with soft highlights, covering the "
                      f"hair cap completely. Keep {pro} face, pose, body, clothes and the white background exactly the "
                      "same. Same illustration style.")
            out.append(job(m, f"hair_{m}_{k}", desc[0].upper() + desc[1:].split(" with ")[0], "hair", prompt,
                           [0.0, 0.0, 1.0, 0.6], kind="hair"))
    return out


def hair_v2(m):
    """Round 1 (2026-12-13) mostly drew the new hair under the swim cap, which stayed on, and with a rainbow sheen.
    Seeds 4-6 say plainly that the cap comes off and the colour is natural."""
    who, pro, R = BODIES[m]
    out = []
    for k, desc in enumerate(HAIR[m], 1):
        prompt = (f"Take the smooth swim cap off {who} completely and give {pro.replace('his', 'him').replace('her', 'her')} "
                  f"real hair instead: {desc}. Natural dark brown hair with soft, matte painted shading and gentle "
                  "brown highlights; no cap, no hat, no headband, no purple, blue or rainbow colours in the hair. "
                  f"Keep {pro} face, ears, pose, body, clothes and the white background exactly the same. "
                  "Same illustration style.")
        j = job(m, f"hair_{m}_{k}", desc[0].upper() + desc[1:].split(" with ")[0], "hair", prompt, [0.0, 0.0, 1.0, 0.6],
                kind="hair")
        j["seeds"] = [4, 5, 6]
        j["negative"] = NEG + ", swim cap, cap, hat, beanie, rainbow hair, purple hair, blue hair, iridescent"
        out.append(j)
    return out


def bags(m):
    who, pro, R = BODIES[m]
    key = "adult" if m in ("woman20", "dad") else "child"
    return [job(m, iid, name, "bag", f"Give {who} {desc}.{noarm(pro)}{keep(pro)}", R["bag"], kind="diff",
                armcheck=True) for iid, name, desc in BAGS[key]]


def body_spec(m):
    f = REPO / "app/assets/packs/core/bodies.json"
    return next((x for x in json.loads(f.read_text())["bodies"] if x["id"] == m), None) if f.exists() else None


def tight_regions(m, R):
    """Small items: cut only around the eyes (glasses) or the neck (necklaces, bow ties), so hair the model redraws
    under the cap is not cut in with them."""
    b = body_spec(m)
    if not b:
        return R
    L, P = b["lines"], b.get("points", {})
    ey = (P.get("eyes") or [512, (L["headTop"]["y"] + L["chin"]["y"]) / 2])[1] / 2048
    fw = (P.get("faceWidth") or [300])[0] / 1024
    ch, sh, ct = L["chin"]["y"] / 2048, L["shoulders"]["y"] / 2048, L["chest"]["y"] / 2048
    return dict(R, face=[0.5 - fw * 0.75, ey - fw * 0.35, 0.5 + fw * 0.75, ey + fw * 0.3],
                neck=[0.3, ch - 0.01, 0.7, sh + 0.4 * (ct - sh)])


def jewel(m):
    who, pro, R = BODIES[m]
    R = tight_regions(m, R)
    key = "bunny" if m == "bunny" else ("boys" if m in ("boy7", "dad") else "girls")
    return [job(m, iid, name, "accessory", f"Give {who} {desc}.{noarm(pro)}{keep(pro)}", R[reg], kind="diff")
            for iid, name, reg, desc in JEWEL[key]]


def face_region(m, R):
    """Head box from bodies.json (head top to chin, face width), so the cut covers the whole face on every body."""
    f = REPO / "app/assets/packs/core/bodies.json"
    b = next((x for x in json.loads(f.read_text())["bodies"] if x["id"] == m), None) if f.exists() else None
    if not b:
        return R["face"]
    ht, ch = b["lines"]["headTop"]["y"] / 2048, b["lines"]["chin"]["y"] / 2048
    return [0.2, max(0.0, ht - 0.01), 0.8, min(1.0, ch + 0.02)]


def face(m):
    who, pro, R = BODIES[m]
    R = dict(R, face=face_region(m, R))
    key = "girls" if m in ("girl6", "girl11", "woman20") else "paint"
    return [job(m, iid, name, "face", f"Give {who} {desc}. Keep {pro} face shape, eyes, expression, hair cap, pose "
                "and the white background exactly the same. Same illustration style.", R["face"], kind="diff")
            for iid, name, desc in FACE[key]]


# Non-front base views: image 1 = Eva's base at that angle (camera reference), image 2 = the body's hair-cap front.
VIEW_WORD = {"fr": "a three-quarter front view, turned to her right", "r": "a side view, facing right",
             "br": "a three-quarter back view", "b": "the back"}


def body_views(m):
    who, pro, R = BODIES[m]
    out = []
    for v, words in VIEW_WORD.items():
        out.append({"id": f"{m}__base_view_{v}", "mode": "edit", "style": False,
                    "inputs": [f"art-src/template/views/base_{v}.png", mp(m, "haircap_v1.png")], "seeds": [1, 2, 3],
                    "kind": "view", "base": mp(m, "haircap_v1.png"), "name": f"{m} {v}", "bodies": [m],
                    "negative": NEG + ", two people, different person, changed clothes",
                    "prompt": (f"Image 1 shows a little girl seen from {words}. Image 2 shows {who[5:]} from the front. "
                               f"Draw {who[5:]} from image 2 exactly as seen from image 1's camera angle: the same "
                               f"face, body, proportions, skin, hair cap and underwear as in image 2, in image 1's "
                               "pose, size and position, plain white background, same illustration style.")})
    return out


ROTATE = {"fr": "Rotate the camera 45 degrees to the left, so we see {who} from a three-quarter front view, "
                "the face and body turned towards the right of the picture",
          "r": "Rotate the camera 90 degrees to the left, so we see {who} exactly from the side, in profile, "
               "facing the right of the picture",
          "br": "Rotate the camera 135 degrees, so we see {who} from a three-quarter back view: mostly the back "
                "of the head and the back, the face turned away",
          "b": "Rotate the camera 180 degrees, so we see {who} from directly behind: the back of the head and the "
               "back of the body, no face visible"}


def body_views_v2(m):
    """Round 1 (27) kept every body facing front. v2 tries two ways: a one-image camera rotation, and the two images
    swapped (the body first, Eva's view as the pose guide)."""
    who, pro, R = BODIES[m]
    hc = mp(m, "haircap_v1.png")
    out = []
    for v, words in VIEW_WORD.items():
        base = {"style": False, "kind": "view", "base": hc, "bodies": [m], "mode": "edit",
                "negative": NEG + ", front view, facing the viewer, two people, different person, changed clothes"}
        out.append(dict(base, id=f"{m}__base_view2_{v}", inputs=[hc], seeds=[4, 5], name=f"{m} {v} rotate",
                        prompt=ROTATE[v].format(who=who) + f". Keep {pro} body, proportions, skin, hair cap, "
                        "underwear, size and the plain white background exactly the same. Full body from head to "
                        "feet. Same illustration style."))
        out.append(dict(base, id=f"{m}__base_view3_{v}", inputs=[hc, f"art-src/template/views/base_{v}.png"],
                        seeds=[6, 7], name=f"{m} {v} swapped",
                        prompt=(f"Image 1 shows {who[5:]} from the front. Image 2 is a pose guide showing {words}. "
                                f"Turn {who[5:]} from image 1 so the camera angle and pose match image 2 exactly. "
                                f"Keep image 1's face, body, proportions, skin, hair cap, underwear and size. "
                                "Plain white background, same illustration style.")))
    return out


def write(name, notes, jobs):
    (HERE / f"{name}.json").write_text(json.dumps({"name": name, "notes": notes, "jobs": jobs}, indent=1,
                                                  ensure_ascii=False), encoding="utf-8")
    print(f"{name}: {len(jobs)} items, {sum(len(j['seeds']) for j in jobs)} images")


order = ["woman20", "dad", "boy7", "girl11", "girl6", "bunny"]
# Little Sister and Big Sister share Eva's family (child) and pose: Eva's clothes, shoes, bags and jewellery bend onto
# them well (tools/assets/bend_preview.py, art-src/review/bend_preview.png, 2026-12-11), so they get no native
# wardrobe, bags or jewellery; Little Brother bends Eva's neutral items but also gets boys' clothes of his own.
native = ["woman20", "dad", "boy7", "bunny"]
write("27_body_views", "0.4: base views fr/r/br/b of each body (360 for every model), 3 seeds.",
      [j for m in order for j in body_views(m)])
write("28_hair_bodies", "0.4: 6 hairstyles per body (bunny: head pieces), 3 seeds.", [j for m in order for j in hair(m)])
write("28b_hair_bodies_v2", "0.4: hairstyles again for the people (cap off, natural colour), seeds 4-6.",
      [j for m in order if m != "bunny" for j in hair_v2(m)])
write("27b_body_views_v2", "0.4: base views again (27 stayed facing front): rotate prompt, and swapped inputs.",
      [j for m in order for j in body_views_v2(m)])
write("29_wardrobe_bodies", "0.4: clothes and shoes so every body has >= 6 per section, 3 seeds.",
      [j for m in native for j in wardrobe(m)])
write("30_bags_bodies", "0.4: 4 crossbody bags per body (armcheck), 3 seeds.", [j for m in native for j in bags(m)])
write("31_jewel_bodies", "0.4: 4 jewellery or accessory pieces per body, 3 seeds.", [j for m in native for j in jewel(m)])
write("32_face_bodies", "0.4: 4 makeup or face-paint looks per body, 3 seeds.", [j for m in order for j in face(m)])
