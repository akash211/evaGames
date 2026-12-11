"""Writes the 0.3 content job files (19-26). Run: uv run python tools/artgen/jobs/make_round3_jobs.py
All fronts on the hair-cap base (art-src/template/base_haircap_v1.png), 3 seeds each, generated overnight on the local
GPU (tools/localgen/overnight.ps1, queue.txt). Same extra keys as round 2 for tools/artgen/autopick.py: kind, base,
region, name, tags; plus `bodies` (which model the item fits; clothes never transfer between bodies).

New models (24-27) chain: base (8 seeds, edits of template_v1 so the style stays locked) -> pick ->
art-src/template/models/<m>/base_v1.png -> hair cap (25) -> pick -> .../haircap_v1.png -> starter items (26/27).
A job whose input image does not exist yet is skipped by edit_local.py ("waiting for a pick"), so the follow-up jobs
can sit in the queue and run the first night after their input is picked.
"""
import json
from pathlib import Path

HERE = Path(__file__).parent
TPL = "art-src/template/template_v1.png"
CAP = "art-src/template/base_haircap_v1.png"
KEEP = (" Change nothing else: keep her pose, arms, hands, body, face, hair cap, skin and the white background exactly "
        "the same. Same illustration style.")
MODEST = " Modest and child-appropriate: no bare midriff, no bare shoulders."
TOPLEN = " It covers her camisole completely and reaches at least her hips."
NOARM = (" Both of her arms and hands stay exactly where they are: do not move, bend or raise either arm, and do not "
         "draw a second arm or hand.")

UPPER, LOWER, FEET = [0.1, 0.17, 0.9, 0.52], [0.1, 0.38, 0.9, 0.95], [0.15, 0.85, 0.85, 1.0]
EARS, NECK, WRISTS, HEAD = [0.2, 0.12, 0.8, 0.3], [0.3, 0.17, 0.7, 0.38], [0.0, 0.3, 1.0, 0.62], [0.15, 0.0, 0.85, 0.2]
ANKLES, BAG, NECK_EARS = [0.15, 0.8, 0.85, 1.0], [0.0, 0.15, 1.0, 0.8], [0.2, 0.12, 0.8, 0.38]


def item(iid, name, tags, prompt, region, kind="clothes", base=CAP, seeds=(1, 2, 3), bodies=("girl",), **extra):
    return {"id": iid, "mode": "edit", "inputs": [base], "seeds": list(seeds), "kind": kind, "base": base,
            "region": region, "name": name, "tags": tags, "bodies": list(bodies), "prompt": prompt, **extra}


def top(iid, name, tags, desc):
    return item(iid, name, tags, f"Put a child's {desc} on this exact girl.{TOPLEN}{MODEST}{KEEP}", UPPER)


def bottom(iid, name, tags, desc):
    return item(iid, name, tags, f"Put a child's {desc} on this exact girl, covering her shorts.{KEEP}", LOWER)


def shoes(iid, name, tags, desc):
    return item(iid, name, tags, f"Put {desc} on her bare feet. Flat or very low soles, made for a child.{KEEP}", FEET)


def bag(iid, name, tags, desc):
    return item(iid, name, tags, f"{desc}.{NOARM}{KEEP}", BAG, kind="diff", armcheck=True)


def jewel(iid, name, tags, desc, region):
    return item(iid, name, tags, f"Give this exact girl {desc}. Small, delicate and child-sized.{KEEP}", region,
                kind="diff")


tops = [
    top("kr_top_jeogori_pink", "Hanbok Jeogori", "korean,cultural,festive",
        "Korean hanbok jeogori jacket in soft pink silk with rainbow-striped saekdong sleeves and a long red goreum "
        "ribbon tied in a bow on the chest, worn over a plain white long under-top"),
    top("mx_top_blouse_embroidered", "Embroidered Blouse", "mexican,cultural",
        "white Mexican cotton blouse with bright embroidered flowers in pink, orange and blue around the square "
        "neckline and on the short puffed sleeves"),
    top("no_top_sweater_knit", "Nordic Knit Sweater", "scandinavian,winter,cosy",
        "cream Scandinavian knitted sweater with a red and navy snowflake yoke pattern around the neck and long sleeves"),
    top("in_top_kurti_mirror", "Mirror-Work Kurti", "indian,cultural,festive",
        "short Indian kurti in turquoise cotton with little round mirror work and pink thread embroidery at the "
        "neckline, three-quarter sleeves, mid-thigh length"),
    top("pk_top_kurta_short", "Short Kurta", "pakistani,cultural,everyday",
        "short Pakistani kurta in lilac lawn cotton with white lace at the cuffs and a small embroidered neckline, "
        "elbow sleeves, mid-thigh length"),
    top("jp_top_haori_crane", "Haori Jacket", "japanese,cultural",
        "Japanese haori jacket in indigo with white crane and wave patterns, open at the front with a small cord tie, "
        "worn over a plain white long-sleeved under-top"),
    top("cn_top_silk_frog", "Silk Frog-Button Blouse", "chinese,cultural,festive",
        "Chinese red silk blouse with a mandarin collar, gold cloud embroidery and frog-knot (pankou) buttons along a "
        "curved front opening, short sleeves"),
    top("we_top_peterpan", "Peter Pan Blouse", "western,school",
        "white cotton blouse with a round Peter Pan collar edged in navy, small pearl buttons and short sleeves"),
    top("we_top_ruffle", "Ruffle Top", "western,party",
        "peach top with soft tiered ruffles down the front and flutter sleeves"),
    top("we_top_sailor", "Sailor Top", "western,summer",
        "navy and white sailor top with a square sailor collar, a red ribbon tie and short sleeves"),
    top("we_top_hoodie_star", "Star Hoodie", "western,everyday,sporty",
        "sky-blue hoodie with a white star print, long sleeves, a front pocket and the hood down"),
    top("we_top_tee_puff", "Puff-Sleeve Tee", "western,everyday",
        "lemon-yellow t-shirt with short puff sleeves and a little daisy embroidered on the chest"),
    top("we_top_cardigan", "Button Cardigan", "western,cosy",
        "soft pink knitted cardigan buttoned all the way down, with long sleeves and little heart buttons"),
    top("we_top_denim_jacket", "Denim Jacket", "western,everyday",
        "light-blue denim jacket with sleeves rolled to the elbow, buttoned closed, with two chest pockets and a "
        "flower patch"),
    top("gh_top_kente", "Kente-Print Top", "ghanaian,african,cultural",
        "loose top in a bright Ghanaian kente-style woven pattern of gold, green, red and black stripes and blocks, "
        "with short sleeves and a round neck"),
    top("ma_top_kaftan", "Kaftan Top", "moroccan,cultural",
        "Moroccan kaftan-style top in teal with gold sfifa braid trim down the front, little knot buttons and wide "
        "three-quarter sleeves, hip length"),
    top("us_top_hawaiian", "Hawaiian Shirt", "hawaiian,summer",
        "short-sleeved Hawaiian aloha shirt with big pink hibiscus flowers and green leaves on a white background, "
        "buttoned closed"),
    top("nl_top_bodice", "Dutch Embroidered Bodice", "dutch,cultural",
        "Dutch folk outfit top: a white blouse with short sleeves under a red bodice with colourful embroidered "
        "flowers across the front"),
    top("ru_top_folk_blouse", "Russian Folk Blouse", "russian,cultural",
        "Russian folk blouse in white linen with red cross-stitch embroidery on the wide puffed sleeves and the round "
        "neckline, worn under a short red sarafan bodice with straps"),
    top("we_top_peasant", "Peasant Blouse", "western,boho,summer",
        "white peasant blouse with a gathered round neckline, little blue flower embroidery and three-quarter "
        "balloon sleeves"),
    top("we_top_tee_polka", "Polka-Dot Tee", "western,everyday",
        "red t-shirt with white polka dots and short sleeves"),
    top("we_top_sweater_rainbow", "Rainbow Sweater", "western,winter,rainbow",
        "white knitted sweater with a big rainbow and little clouds on the front and long sleeves"),
    top("ua_top_vyshyvanka", "Vyshyvanka Blouse", "ukrainian,cultural",
        "Ukrainian vyshyvanka: a white linen blouse with red and black geometric cross-stitch embroidery on the "
        "sleeves and a slit neckline tied with red tassels"),
    top("vn_top_ao_ba_ba", "Áo Bà Ba Top", "vietnamese,cultural",
        "Vietnamese áo bà ba top in pale yellow silk with a round collarless neck, buttons down the front and long "
        "sleeves, hip length"),
]

bottoms = [
    bottom("we_bottom_skirt_pleated_navy", "Pleated Skirt", "western,school", "navy pleated skirt to the knees"),
    bottom("we_bottom_skirt_tiered", "Tiered Skirt", "western,boho",
           "three-tiered ruffled skirt in lilac cotton to just below the knees"),
    bottom("we_bottom_tutu", "Tutu Skirt", "western,dance,party",
           "fluffy layered pink tulle tutu skirt to the knees, worn over white tights"),
    bottom("we_bottom_skirt_denim", "Denim Skirt", "western,everyday",
           "blue denim A-line skirt to the knees with front pockets and a button, worn over light tights"),
    bottom("we_bottom_jeans_flower", "Flower Jeans", "western,everyday",
           "full-length mid-blue jeans with small embroidered flowers on one knee"),
    bottom("we_bottom_leggings", "Leggings", "western,sporty", "full-length plum leggings with a little star print"),
    bottom("in_bottom_palazzo", "Palazzo Pants", "indian,everyday",
           "wide flowing ankle-length palazzo trousers in mustard with a small white block print"),
    bottom("in_bottom_salwar_pink", "Salwar", "indian,cultural",
           "loose pink cotton salwar trousers gathered at the ankles"),
    bottom("in_bottom_churidar", "Churidar", "indian,cultural",
           "fitted white churidar leggings with soft gathers at the ankles"),
    bottom("pk_bottom_sharara", "Sharara Pants", "pakistani,cultural,festive",
           "wide sharara pants in peach that flare from the knee with a gold gota band at the knee seam, to the ankles"),
    bottom("kr_bottom_chima", "Hanbok Chima", "korean,cultural,festive",
           "Korean hanbok chima: a full high-waisted ankle-length skirt in deep blue silk with a gold-printed hem band"),
    bottom("mx_bottom_folklorico", "Folklórico Skirt", "mexican,cultural,dance",
           "Mexican folklórico dance skirt: a very full ankle-length red skirt with rows of colourful ribbon bands in "
           "green, yellow and white"),
    bottom("sc_bottom_kilt_skirt", "Tartan Kilt Skirt", "scottish,cultural",
           "Scottish-style red and green tartan kilt skirt with pleats and a small silver pin, to the knees, worn "
           "over white knee socks"),
    bottom("us_bottom_grass_print", "Island Print Skirt", "hawaiian,summer",
           "knee-length fabric skirt printed with a green grass-and-leaf pattern and pink flowers (a printed cotton "
           "skirt, fully opaque)"),
    bottom("we_bottom_culottes_linen", "Linen Culottes", "western,summer",
           "wide knee-length culottes in sage-green linen with a tie belt"),
    bottom("we_bottom_shorts_tights", "Shorts & Tights", "western,everyday",
           "corduroy shorts in rust orange to mid-thigh worn over opaque navy tights"),
    bottom("we_bottom_harem", "Harem Pants", "boho,everyday",
           "soft turquoise harem pants, loose and draped, gathered at the ankles"),
    bottom("in_bottom_ghagra", "Ghagra Skirt", "indian,rajasthani,cultural,festive",
           "Rajasthani ghagra: an ankle-length very full skirt in red and orange bandhani dots with a mirror-work "
           "border"),
    bottom("in_bottom_dhoti_pants", "Dhoti Pants", "indian,cultural",
           "cream dhoti pants with soft drapes at the front, gathered just above the ankles"),
    bottom("we_bottom_cargo", "Cargo Pants", "western,sporty",
           "khaki cargo trousers with big side pockets and cuffs at the ankles"),
    bottom("we_bottom_skirt_sequin", "Sequin Skirt", "western,party,sparkle",
           "silver sequin skirt to the knees with a soft tulle lining peeking at the hem"),
    bottom("we_bottom_skirt_flower", "Flower Skirt", "western,flowers,party",
           "knee-length skirt made of layered fabric petals in pink and peach like an upside-down flower"),
    bottom("id_bottom_batik_sarong", "Batik Wrap Skirt", "indonesian,cultural",
           "Indonesian batik wrap skirt (sarong style) to the ankles in brown, indigo and cream batik flowers, "
           "fully closed"),
    bottom("ng_bottom_ankara", "Ankara Skirt", "nigerian,african,cultural",
           "West African ankara-print flared skirt to the calves in bright orange, blue and yellow wax-print circles"),
]

footwear = [
    shoes("we_shoes_sandals_strappy", "Strappy Sandals", "western,summer", "tan leather strappy children's sandals "
          "with a buckle at the ankle"),
    shoes("we_shoes_sandals_flower", "Flower Sandals", "western,summer,flowers", "white children's sandals with a "
          "big pink flower on each toe strap"),
    shoes("we_shoes_sandals_sport", "Sport Sandals", "western,sporty,summer", "turquoise children's sport sandals "
          "with velcro straps and chunky soles"),
    shoes("in_shoes_kolhapuri", "Kolhapuri Chappals", "indian,cultural", "traditional Indian Kolhapuri chappals in "
          "tan leather with a braided toe ring and a woven cross strap, child-sized"),
    shoes("in_shoes_chappal_beaded", "Beaded Chappals", "indian,cultural,festive", "flat Indian chappals with a "
          "colourful beaded toe strap"),
    shoes("we_shoes_block_maryjane", "Block-Heel Mary-Janes", "western,party", "lilac patent Mary-Jane shoes with a "
          "tiny 1.5 cm block heel and a strap, worn with white frilly ankle socks"),
    shoes("we_shoes_block_bow", "Bow Block Heels", "western,party", "silver children's party shoes with a tiny 2 cm "
          "block heel and a satin bow on each toe"),
    shoes("we_shoes_block_tbar", "T-Bar Party Shoes", "western,party", "pink T-bar party shoes with a tiny 1.5 cm "
          "block heel and a little buckle"),
    shoes("we_shoes_wellies", "Ladybird Wellies", "western,rain,playful", "red rain wellies with black ladybird "
          "spots, calf height"),
    shoes("we_shoes_ballet_flats", "Ballet Flats", "western,dance", "soft pale-pink ballet flats with thin ribbons"),
    shoes("we_shoes_jelly", "Jelly Sandals", "western,summer,sparkle", "glittery transparent pink jelly sandals"),
    shoes("in_shoes_mojari", "Mojari", "indian,cultural,festive", "gold and red embroidered Indian mojari slip-ons "
          "with a gently curled toe"),
    shoes("we_shoes_lightup", "Light-Up Sneakers", "western,sporty,sparkle", "white sneakers with rainbow light-up "
          "soles glowing softly and pink laces"),
    shoes("we_shoes_winter_boots", "Snow Boots", "western,winter", "warm lilac snow boots with white fluffy cuffs "
          "and toggles, calf height"),
]

bags = [
    bag("we_bag_crossbody_heart", "Heart Crossbody", "western,cute",
        "Give this exact girl a small red heart-shaped bag on a thin strap worn across her body from her left "
        "shoulder, the bag resting against her right hip"),
    bag("we_bag_crossbody_bunny", "Bunny Bag", "western,cute,playful",
        "Give this exact girl a small fluffy white bunny-face bag on a pink strap worn across her body, the bag "
        "resting against her left hip"),
    bag("we_bag_shoulder_straw", "Straw Bag", "western,summer",
        "Give this exact girl a small round woven straw bag with a daisy, hanging from her right shoulder on a "
        "short strap so it rests at her side by her hip"),
    bag("we_bag_shoulder_denim", "Denim Shoulder Bag", "western,everyday",
        "Give this exact girl a small denim bag with a patch pocket, hanging from her left shoulder on a strap so "
        "it rests at her side by her hip"),
    bag("we_bag_handbag_bow", "Bow Handbag", "western,party",
        "Give this exact girl a small pink handbag with a bow, its short handle hooked over the fingers of her "
        "right hand exactly where her hand already is, the bag hanging straight down"),
    bag("we_bag_backpack_star", "Star Backpack", "western,school",
        "Give this exact girl a backpack seen from the front: only its two yellow shoulder straps with little stars "
        "go over her shoulders and down her chest, the bag itself is hidden behind her"),
    bag("we_bag_backpack_rainbow", "Rainbow Backpack", "western,school,rainbow",
        "Give this exact girl a backpack seen from the front: only its two rainbow-striped shoulder straps go over "
        "her shoulders, joined by a small clip across her chest, the bag itself is hidden behind her"),
    bag("in_bag_potli_gold", "Potli Bag", "indian,cultural,festive",
        "Give this exact girl a small pink and gold embroidered Indian potli drawstring bag, its cord looped over "
        "the wrist of her right hand exactly where her hand already is, the bag hanging straight down"),
    bag("we_bag_basket_flowers", "Flower Basket", "western,flowers",
        "Give this exact girl a small wicker basket full of flowers, its handle hooked over the fingers of her left "
        "hand exactly where her hand already is, the basket hanging straight down"),
    bag("ke_bag_beaded", "Beaded Purse", "kenyan,african,cultural",
        "Give this exact girl a small purse covered in bright beadwork in red, blue, white and yellow rows, on a "
        "beaded strap across her body, the purse resting at her hip"),
    bag("we_bag_sling", "Sling Bag", "western,sporty",
        "Give this exact girl a small teal sling bag worn across her chest on a wide strap over one shoulder"),
    bag("jp_bag_kinchaku", "Kinchaku Pouch", "japanese,cultural",
        "Give this exact girl a small Japanese kinchaku drawstring pouch in red silk with white plum blossoms, its "
        "cord looped over the wrist of her left hand exactly where her hand already is, hanging straight down"),
]

jewellery = [
    jewel("in_anklet_payal", "Payal Anklets", "indian,jewellery",
          "thin silver payal anklets with tiny bells around both ankles", ANKLES),
    jewel("in_hairacc_tikka_pearl", "Pearl Maang Tikka", "indian,jewellery,festive",
          "a pearl maang tikka: a thin strand of tiny pearls along her centre parting with a small pearl drop "
          "resting at the top of her forehead (no nose ornaments)", HEAD),
    jewel("pk_hairacc_tikka_flower", "Flower Tikka", "pakistani,indian,jewellery,festive",
          "a small gold flower-shaped tikka with a pink stone on a fine gold chain along her centre parting, resting "
          "at the top of her forehead (no nose ornaments)", HEAD),
    jewel("we_necklace_pearl_set", "Pearl Set", "western,jewellery,party",
          "a matching pearl set: a short strand of small white pearls around her neck and a tiny pearl stud on each "
          "earlobe", NECK_EARS),
    jewel("we_bangles_friendship", "Friendship Bracelets", "western,jewellery,playful",
          "colourful woven friendship bracelets in rainbow threads, two on each wrist", WRISTS),
    jewel("we_bangles_watch", "Kids' Watch", "western,everyday",
          "a cheerful children's wristwatch with a purple strap and a round face with a little cat on it, on her "
          "left wrist", WRISTS),
    jewel("we_necklace_charm", "Charm Necklace", "western,jewellery",
          "a thin silver chain necklace with little charms: a star, a moon and a heart", NECK),
    jewel("in_hairacc_hairchain", "Hair Chain", "indian,jewellery,festive",
          "a delicate gold hair chain that runs across the top of her head from one side to the other with tiny "
          "flower studs", HEAD),
]

# ---- new models -------------------------------------------------------------------------------------------------
MODEL_KEEP = (" Keep the same pose: standing straight facing forward, both arms held slightly away from the body, "
              "hands relaxed. Same soft storybook illustration style, same line weight and shading, plain white "
              "background, full body from head to feet, centred.")
MODELS = {
    "girl11": ("Redraw this as an older girl of about eleven with a healthy, fuller build: rounder face, soft "
               "fuller arms and tummy, wider hips, a bit taller with slightly longer legs. She wears the same plain "
               "camisole and shorts underwear layer, barefoot, with a short neat bob."),
    "boy7": ("Redraw this as a cheerful boy of about seven: short neat hair, a boy's face with the same big friendly "
             "eyes, wearing a plain white vest and plain knee-length shorts as the underwear layer, barefoot."),
    "dad": ("Redraw this as a friendly young dad in his thirties with a warm smile: short hair, a man's build in "
            "child-friendly cartoon proportions, wearing a plain white vest and plain knee-length shorts as the "
            "underwear layer, barefoot."),
    # 0.3.1 (Akash 2026-12-10): a young woman of about twenty, modest and in the same storybook style
    "woman20": ("Redraw this as a friendly young woman of about twenty: an adult woman's height and gentle, natural "
                "proportions in the same child-friendly cartoon style, a kind smile, the same big friendly eyes, "
                "long dark hair tied in a low ponytail. She wears a modest plain white t-shirt with short sleeves and "
                "plain knee-length shorts as the underwear layer, barefoot. Wholesome and modest, like a big cousin "
                "in a children's picture book."),
    "bunny": ("Redraw this as a cute cartoon bunny standing upright like a child: soft white fur, long ears with "
              "pink insides, big friendly eyes, a small pink nose, little paws for hands and feet, a fluffy round "
              "tail. No clothes, just fur."),
}


def mpath(m, f):
    return f"art-src/template/models/{m}/{f}"


model_base = [{"id": f"model_{m}_base", "mode": "edit", "inputs": [TPL], "seeds": list(range(1, 9)), "kind": "model",
               "base": TPL, "name": m, "tags": "model", "bodies": [m], "prompt": desc + MODEL_KEEP}
              for m, desc in MODELS.items()]
# boy7 round 1 kept the girl's bob in all 8 seeds: a second try that says "boy" much more firmly
BOY7_V2 = ("Turn this girl into a BOY of about seven. Give him a short boy's haircut: very short on the sides and back, "
           "a little longer on top, ears fully visible, no bob, no fringe over the eyes, no long hair. A boy's face "
           "with the same big friendly eyes, slightly thicker eyebrows. He wears a plain white vest and plain "
           "knee-length shorts as the underwear layer, barefoot.")
model_base.append({"id": "model_boy7v2_base", "mode": "edit", "inputs": [TPL], "seeds": list(range(1, 9)),
                   "kind": "model", "base": TPL, "name": "boy7", "tags": "model", "bodies": ["boy7"],
                   "prompt": BOY7_V2 + MODEL_KEEP})

# woman20 round 1 (2026-12-11) came out as a little girl of about six in all 8 seeds: the child template's
# proportions won. Round 2 starts from the dad's base (adult proportions) and also retries the template much more firmly.
WOMAN20_FROM_DAD = ("Turn this man into a friendly YOUNG WOMAN of about twenty. Keep the adult height and adult "
                    "proportions: a small head compared with the body, a long neck, long arms and long legs, slim "
                    "shoulders. A gentle woman's face with a kind smile and the same big friendly eyes, no beard, "
                    "soft eyebrows, long dark hair tied in a low ponytail. She wears a modest plain white t-shirt with "
                    "short sleeves and plain knee-length shorts as the underwear layer, barefoot. Wholesome and "
                    "modest, like a big cousin in a children's picture book.")
WOMAN20_V2 = ("Turn this little girl into a YOUNG ADULT WOMAN of about twenty, NOT a child: she is much taller, "
              "with adult proportions (the head is about one seventh of her height), a long neck, a slim adult "
              "figure, long arms and long legs, an adult face with a gentle smile. Long dark hair in a low ponytail. "
              "She wears a modest plain white t-shirt with short sleeves and plain knee-length shorts, barefoot. "
              "Wholesome and modest, like a big cousin in a children's picture book.")
model_base.append({"id": "model_woman20fromdad_base", "mode": "edit", "inputs": [mpath("dad", "base_v1.png")],
                   "seeds": list(range(1, 9)), "kind": "model", "base": mpath("dad", "base_v1.png"),
                   "name": "woman20", "tags": "model", "bodies": ["woman20"], "prompt": WOMAN20_FROM_DAD + MODEL_KEEP})
model_base.append({"id": "model_woman20v2_base", "mode": "edit", "inputs": [TPL], "seeds": [1, 2, 3, 4],
                   "kind": "model", "base": TPL, "name": "woman20", "tags": "model", "bodies": ["woman20"],
                   "prompt": WOMAN20_V2 + MODEL_KEEP})

CAP_PROMPT = {
    "girl11": "Replace her hair with a smooth, tight, plain hair cap that follows the shape of her head, like hair "
              "slicked flat and hidden, so other hairstyles can be added later.",
    "boy7": "Replace his hair with a smooth, tight, plain hair cap that follows the shape of his head, like very short "
            "hair slicked flat, so other hairstyles can be added later.",
    "dad": "Replace his hair with a smooth, tight, plain hair cap that follows the shape of his head, like very short "
           "hair slicked flat, so other hairstyles can be added later.",
    "woman20": "Replace her hair with a smooth, tight, plain hair cap that follows the shape of her head, like hair "
               "slicked flat and hidden, so other hairstyles can be added later.",
    # 0.3.1: "Little Sister" = woman20 round 1 seed 2 (a girl of about six with a ponytail), kept as her own model
    "girl6": "Replace her hair with a smooth, tight, plain hair cap that follows the shape of her head, like hair "
             "slicked flat and hidden, so other hairstyles can be added later.",
    "bunny": "Replace the fur tuft on top of the bunny's head with smooth plain fur, keeping the ears, so hair tufts "
             "and bows can be added later.",
}
model_cap = [{"id": f"model_{m}_haircap", "mode": "edit", "inputs": [mpath(m, "base_v1.png")], "seeds": [1, 2, 3, 4],
              "kind": "model", "base": mpath(m, "base_v1.png"), "name": m, "tags": "model", "bodies": [m],
              "prompt": p + " Change nothing else: same pose, face, body, underwear and white background. Same style."}
             for m, p in CAP_PROMPT.items()]

KEEP_M = (" Change nothing else: keep the pose, arms, hands, body, face, hair cap, skin and the white background "
          "exactly the same. Same illustration style.")
STARTER = {  # 8-10 items per model: (id, name, tags, slot region, prompt)
    "girl11": [
        ("we_top_tee_rainbow", "Rainbow Tee", "western,everyday", UPPER, "a loose white t-shirt with a rainbow print, hip length"),
        ("we_top_hoodie_lilac", "Lilac Hoodie", "western,sporty", UPPER, "a lilac hoodie with long sleeves, hip length, hood down"),
        ("we_bottom_jeans_wide", "Wide Jeans", "western,everyday", LOWER, "full-length wide-leg blue jeans"),
        ("we_bottom_skirt_midi", "Midi Skirt", "western,party", LOWER, "a flowing floral midi skirt to mid-calf"),
        ("we_dress_sundress_mint", "Mint Sundress", "western,summer", None, "a mint cotton sundress with wide straps over a white tee, to mid-calf"),
        ("in_dress_salwar_coral", "Coral Salwar Suit", "indian,cultural", None, "a coral salwar kameez with a knee-length kameez, gold embroidered neckline and a light dupatta"),
        ("cn_dress_qipao_blue", "Blue Qipao", "chinese,cultural", None, "a blue silk qipao with white plum blossoms, mandarin collar, frog buttons, short sleeves, mid-calf length"),
        ("we_shoes_sneakers_white", "White Sneakers", "western,sporty", FEET, "white sneakers with lilac laces"),
        ("we_shoes_flats_gold", "Gold Flats", "western,party", FEET, "gold ballet flats"),
    ],
    "boy7": [
        ("we_top_tee_dino", "Dino Tee", "western,everyday", UPPER, "a green t-shirt with a friendly dinosaur print"),
        ("we_top_hoodie_navy", "Navy Hoodie", "western,sporty", UPPER, "a navy hoodie with long sleeves, hood down"),
        ("we_bottom_shorts_khaki", "Khaki Shorts", "western,summer", LOWER, "knee-length khaki shorts"),
        ("we_bottom_jeans_boy", "Jeans", "western,everyday", LOWER, "full-length blue jeans"),
        ("in_dress_kurta_pajama", "Kurta Pajama", "indian,cultural,festive", None, "an Indian kurta pajama: a cream knee-length kurta with gold buttons and white pajama trousers"),
        ("in_dress_sherwani", "Mini Sherwani", "indian,pakistani,cultural,festive", None, "a child's maroon sherwani with gold buttons and embroidery, knee length, with cream churidar trousers"),
        ("kr_dress_hanbok_boy", "Boy's Hanbok", "korean,cultural,festive", None, "a boy's Korean hanbok: a blue jeogori jacket with a ribbon tie and loose white baji trousers tied at the ankles"),
        ("we_shoes_sneakers_blue", "Blue Sneakers", "western,sporty", FEET, "blue sneakers with white soles"),
        ("we_shoes_sandals_boy", "Sandals", "western,summer", FEET, "brown sandals with velcro straps"),
    ],
    "dad": [
        ("we_top_shirt_check", "Check Shirt", "western,everyday", UPPER, "a blue and white checked shirt with short sleeves, buttoned"),
        ("we_top_polo", "Polo Shirt", "western,sporty", UPPER, "a green polo shirt"),
        ("we_bottom_jeans_dad", "Jeans", "western,everyday", LOWER, "full-length dark blue jeans"),
        ("we_bottom_chinos", "Chinos", "western,smart", LOWER, "full-length beige chino trousers"),
        ("in_dress_kurta_dad", "Festive Kurta", "indian,cultural,festive", None, "an Indian festive kurta in mustard silk to the knees with white churidar trousers"),
        ("we_dress_suit", "Smart Suit", "western,party", None, "a navy suit jacket and matching trousers over a white shirt, no tie"),
        ("we_top_sweater_dad", "Cosy Jumper", "western,winter", UPPER, "a grey knitted jumper with a red stripe across the chest"),
        ("we_shoes_sneakers_dad", "Sneakers", "western,sporty", FEET, "white and grey sneakers"),
        ("we_shoes_loafers", "Loafers", "western,smart", FEET, "brown leather loafers"),
    ],
    "woman20": [
        ("in_dress_kurti_teal", "Teal Kurti", "indian,everyday", None, "a teal cotton kurti with a small white print, long sleeves, to the knees, over white straight trousers to the ankles"),
        ("we_dress_maxi_floral", "Floral Maxi", "western,summer", None, "a modest yellow floral maxi dress with elbow sleeves and a round neck, to the ankles"),
        ("we_top_blouse_white", "White Blouse", "western,smart", UPPER, "a white blouse with elbow sleeves and a round collar, tucked in"),
        ("we_bottom_jeans_woman", "Jeans", "western,everyday", LOWER, "full-length straight blue jeans"),
        ("we_shoes_flats_woman", "Flats", "western,everyday", FEET, "tan ballet flats"),
        ("in_shoes_juttis_woman", "Juttis", "indian,festive", FEET, "embroidered gold juttis"),
    ],
    "girl6": [
        ("we_dress_pinafore_yellow", "Yellow Pinafore", "western,everyday", None, "a yellow corduroy pinafore dress over a white tee, to the knees"),
        ("in_dress_lehenga_mini", "Mini Lehenga", "indian,festive", None, "a pink and gold child's lehenga choli with a long skirt to the ankles and a short-sleeved choli"),
        ("we_top_tee_stars", "Star Tee", "western,everyday", UPPER, "a light blue t-shirt with little white stars"),
        ("we_bottom_leggings_pink", "Pink Leggings", "western,sporty", LOWER, "full-length pink leggings"),
        ("we_shoes_sneakers_purple", "Purple Sneakers", "western,sporty", FEET, "purple sneakers with white soles"),
        ("we_shoes_sandals_girl6", "Sandals", "western,summer", FEET, "red sandals with a buckle strap"),
    ],
    "bunny": [
        ("we_dress_bunny_floral", "Flower Dress", "western,cute", None, "a little pink dress with a white flower print and puff sleeves, knee length"),
        ("we_dress_bunny_overalls", "Overalls", "western,playful", None, "blue denim dungarees with a carrot patch over a yellow tee"),
        ("we_top_bunny_tee", "Carrot Tee", "western,everyday", UPPER, "an orange t-shirt with a little carrot print"),
        ("we_bottom_bunny_skirt", "Polka Skirt", "western,cute", LOWER, "a mint skirt with white polka dots to the knees"),
        ("we_hairacc_bunny_bow", "Ear Bow", "cute", HEAD, "a big red satin bow at the base of one ear"),
        ("we_hairacc_bunny_crown", "Flower Crown", "flowers", HEAD, "a small flower crown of daisies between the ears"),
        ("we_dress_bunny_raincoat", "Raincoat", "western,rain", None, "a yellow hooded raincoat buttoned to the knees, hood down"),
        ("we_shoes_bunny_sneakers", "Paw Sneakers", "western,sporty", FEET, "tiny pink sneakers on the feet"),
    ],
}
model_starter = []
for m, items in STARTER.items():
    hc = mpath(m, "haircap_v1.png")
    for iid, name, tags, region, desc in items:
        who = {"bunny": "this exact bunny", "boy7": "this exact boy", "dad": "this exact man",
               "woman20": "this exact young woman"}.get(m, "this exact girl")
        small = region in (HEAD,)
        model_starter.append({
            "id": f"{m}__{iid}", "mode": "edit", "inputs": [hc], "seeds": [1, 2, 3],
            "kind": "diff" if small else "clothes", "base": hc, "region": region or [0.05, 0.17, 0.95, 0.97],
            "name": name, "tags": tags, "bodies": [m],
            "prompt": f"Put {desc} on {who}. Modest and age-appropriate.{KEEP_M}"})


def write(name, notes, jobs):
    (HERE / f"{name}.json").write_text(json.dumps({"name": name, "notes": notes, "jobs": jobs}, indent=1,
                                                  ensure_ascii=False), encoding="utf-8")
    print(f"{name}: {len(jobs)} items, {sum(len(j['seeds']) for j in jobs)} images")


write("19_tops", "0.3: 24 tops from cultures around the world, fronts on the hair-cap base, 3 seeds.", tops)
write("20_bottoms", "0.3: 24 bottoms, fronts on the hair-cap base, 3 seeds.", bottoms)
write("21_footwear", "0.3: 14 footwear (heels <= 2 cm), fronts on the hair-cap base, 3 seeds.", footwear)
write("22_bags", "0.3: 12 bags that must not move her arm (autopick armcheck), fronts, 3 seeds.", bags)
write("23_jewellery", "0.3: 8 jewellery pieces, fronts, 3 seeds, cut by difference.", jewellery)
write("24_models_base", "0.3: new model bases (girl11, boy7, dad, bunny) as edits of template_v1, 8 seeds each.",
      model_base)
write("25_models_haircap", "0.3: hair caps for the new models; waits until base_v1.png is picked.", model_cap)
write("26_models_starter", "0.3: starter wardrobes for the new models; waits until haircap_v1.png is picked.",
      model_starter)
