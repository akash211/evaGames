"""Writes the 0.2 content job files (12-15). Run: uv run python tools/artgen/jobs/make_round2_jobs.py
Each job carries extra keys used by tools/artgen/autopick.py: kind (clothes|hair|diff), base (the image it edits),
region (diff only: where the item may be, as fractions of the canvas x0,y0,x1,y1), name, tags."""
import json
from pathlib import Path

HERE = Path(__file__).parent
TPL = "art-src/template/template_v1.png"
CAP = "art-src/template/base_haircap_v1.png"
KEEP = (" Keep her pose, body, face, hair, skin and the white background exactly the same. Same illustration style.")
KEEP_HAIR = " Keep her face, pose, body, clothes and the white background exactly the same. Same illustration style."
KEEP_SMALL = (" Change nothing else: keep her pose, body, face, hair, clothes, skin and the white background exactly the "
              "same. Same illustration style.")
MODEST = " Modest round neckline, no bare midriff, child-appropriate."
WRAP = " The robe is wrapped with the wearer's left side over the right side."


def dress(iid, name, tags, desc, extra=""):
    return {"id": iid, "mode": "edit", "inputs": [TPL], "seeds": [1, 2, 3], "kind": "clothes", "base": TPL,
            "name": name, "tags": tags,
            "prompt": f"Dress this exact girl in a child's {desc}.{MODEST}{extra}{KEEP}"}


dresses = [
    dress("in_dress_lehenga_rani", "Rani Pink Lehenga", "indian,cultural,festive",
          "Indian lehenga choli: rani-pink flared ankle-length skirt with gold gota border and tiny gold flowers, "
          "elbow-sleeved pink choli that meets the skirt waistband, sheer gold-edged dupatta draped over one shoulder"),
    dress("in_dress_lehenga_mint", "Mint Floral Lehenga", "indian,cultural,festive",
          "Indian lehenga choli: mint-green ankle-length flared skirt with pastel embroidered flowers and a silver border, "
          "short-sleeved mint choli that meets the skirt waistband"),
    dress("in_dress_lehenga_marigold", "Marigold Lehenga", "indian,cultural,festive",
          "Indian festive lehenga choli: sunny marigold-yellow skirt with orange and pink mirror work and a red border, "
          "matching yellow choli with short sleeves that meets the waistband"),
    dress("in_dress_anarkali_lilac", "Lilac Anarkali", "indian,cultural,party",
          "Indian Anarkali gown: lilac, fitted bodice flaring into a very full ankle-length skirt with many panels, "
          "silver embroidery at the yoke and hem, three-quarter sleeves, churidar leggings peeking at the ankles"),
    dress("in_dress_anarkali_red", "Red & Gold Anarkali", "indian,cultural,festive,royal",
          "Indian Anarkali gown: deep red with gold zari embroidery on the yoke and a wide gold hem border, "
          "full flared ankle-length skirt, elbow sleeves"),
    dress("in_dress_salwar_teal", "Festive Salwar Suit", "indian,cultural,festive",
          "festive Indian salwar kameez: knee-length teal kameez with gold embroidered neckline and side slits, "
          "matching soft gathered salwar trousers, a light pink dupatta draped around the neck"),
    dress("pk_dress_sharara_emerald", "Emerald Sharara", "pakistani,cultural,festive",
          "Pakistani sharara suit: emerald-green short kurti to mid-thigh with gold tilla embroidery, "
          "wide flared sharara trousers to the ankles, sheer gold-trimmed dupatta over the shoulders"),
    dress("pk_dress_sharara_peach", "Peach Sharara", "pakistani,cultural,party",
          "Pakistani sharara suit: peach kurti with pearl and silver embroidery, wide flowing peach sharara trousers "
          "with a silver border, light dupatta draped over one arm"),
    dress("pk_dress_gharara_maroon", "Maroon Gharara", "pakistani,cultural,festive,royal",
          "Pakistani gharara suit: maroon long kurti with gold embroidery, gharara trousers gathered at the knee with "
          "a gold gota band and flaring to the ankles, gold-edged dupatta"),
    dress("pk_dress_shalwar_sky", "Sky Shalwar Kameez", "pakistani,cultural,everyday",
          "Pakistani shalwar kameez: sky-blue knee-length kameez with white chikankari embroidery, loose white shalwar "
          "trousers gathered at the ankle, white dupatta around the neck"),
    dress("pk_dress_shalwar_rose", "Rose Shalwar Kameez", "pakistani,cultural,everyday",
          "Pakistani shalwar kameez: dusty-rose knee-length kameez with small mirror work at the neckline and cuffs, "
          "matching shalwar trousers, light dupatta"),
    dress("we_dress_ballgown_lavender", "Lavender Ballgown", "western,princess,party,sparkle",
          "princess ballgown: lavender satin bodice with puff sleeves, full layered lavender tulle skirt to the ankles "
          "with little silver stars, a satin sash at the waist"),
    dress("we_dress_ballgown_ice", "Ice Blue Ballgown", "western,princess,party,sparkle",
          "princess ballgown: icy pale-blue bodice with long sheer sparkly sleeves, full ankle-length skirt with "
          "snowflake glitter and a soft shimmery overlay"),
    dress("we_dress_party_polka", "Polka Dot Party Dress", "western,party",
          "party dress: red with white polka dots, short puff sleeves, a Peter Pan collar, a big white bow at the waist, "
          "full knee-length skirt with a petticoat"),
    dress("we_dress_party_sequin", "Gold Sequin Party Dress", "western,party,sparkle",
          "party dress: champagne-gold sequin bodice with cap sleeves, knee-length gold tulle skirt"),
    dress("we_dress_sundress_lemon", "Lemon Sundress", "western,summer,everyday",
          "summer sundress: pale yellow cotton with a lemon print, wide shoulder straps over a white t-shirt underneath, "
          "knee-length flared skirt"),
    dress("we_dress_pinafore_denim", "Denim Pinafore", "western,everyday",
          "outfit: a blue denim pinafore dress with a front pocket and two buttons, knee length, worn over a white "
          "short-sleeved t-shirt with a striped collar"),
    dress("we_dress_tutu_ballet", "Ballet Tutu Dress", "western,dance,sparkle",
          "ballet tutu dress: pale pink leotard-style bodice with short sleeves and a fluffy layered pink tulle tutu "
          "skirt to the knees, worn over pink tights"),
    dress("we_dress_velvet_red", "Red Velvet Dress", "western,party,winter",
          "party dress: deep red velvet with long sleeves, a white lace collar, a satin waist ribbon and a full skirt "
          "just below the knee"),
    dress("cn_dress_qipao_red", "Red Peony Qipao", "chinese,cultural,festive",
          "Chinese qipao (cheongsam): red silk with gold peony embroidery, mandarin collar, frog-knot buttons along "
          "the diagonal front opening, short cap sleeves, ankle length with a modest low side slit"),
    dress("cn_dress_qipao_jade", "Jade Blossom Qipao", "chinese,cultural",
          "Chinese qipao (cheongsam): jade-green silk with pink plum-blossom embroidery, mandarin collar, frog-knot "
          "buttons, short sleeves, ankle length"),
    dress("cn_dress_hanfu_peach", "Peach Hanfu", "chinese,cultural,traditional",
          "Chinese hanfu (ruqun): a peach cross-collar top with wide flowing sleeves and a long pleated pale-pink "
          "skirt tied high at the waist with a ribbon sash", WRAP),
    dress("jp_dress_kimono_sakura", "Sakura Kimono", "japanese,cultural,festive",
          "Japanese furisode-style kimono for a child: pink silk with cherry-blossom pattern, long swinging sleeves, "
          "a red and gold obi with a bow at the back, ankle length", WRAP),
    dress("jp_dress_kimono_temari", "Temari Kimono", "japanese,cultural,festive",
          "Japanese kimono for a child: red silk with colourful temari ball and plum blossom patterns, wide sleeves, "
          "a gold obi, ankle length", WRAP),
    dress("jp_dress_yukata_asagao", "Morning Glory Yukata", "japanese,cultural,summer",
          "Japanese summer yukata: navy cotton with big pink and white morning-glory flowers, a soft pink heko obi "
          "tied in a bow, ankle length", WRAP),
    dress("jp_dress_yukata_hydrangea", "Hydrangea Yukata", "japanese,cultural,summer",
          "Japanese summer yukata: white cotton with blue and purple hydrangea print, a yellow obi, ankle length", WRAP),
    dress("ev_dress_fairy_garden", "Garden Fairy Dress", "fantasy,fairy,sparkle",
          "fairy costume dress: soft green petal-layered skirt to the knees like flower petals, a leafy bodice with "
          "short sleeves, small translucent sparkly wings on her back"),
    dress("ev_dress_mermaid", "Mermaid Dress", "fantasy,mermaid,sparkle",
          "mermaid-themed dress: aqua top with short ruffle sleeves and a shell trim, ankle-length shimmering scale-"
          "patterned skirt in teal and purple that flares like a fin at the hem (her feet still free)"),
    dress("ev_dress_winter_coat", "Winter Coat Dress", "winter,cosy",
          "cosy winter coat dress: a plum wool coat dress to the knees with big buttons, fluffy white faux-fur collar "
          "and cuffs, worn over warm white tights"),
    dress("ev_dress_rainbow", "Rainbow Dress", "fantasy,rainbow,party",
          "rainbow party dress: tiered skirt to the knees with one tulle layer of each rainbow colour, white bodice "
          "with flutter sleeves and a little cloud print"),
]

HAIR_NEG = ("photo, 3d render, adult, black outlines, blurry, lowres, extra fingers, text, watermark, hat, "
            "hair accessory, bald patches")


def hair(iid, name, tags, desc):
    return {"id": iid, "mode": "edit", "inputs": [CAP], "seeds": [1, 2, 3], "kind": "hair", "base": CAP,
            "name": name, "tags": tags, "negative": HAIR_NEG,
            "prompt": f"Give this exact girl a new hairstyle: {desc}, glossy painted hair with soft highlights.{KEEP_HAIR}"}


hairs = [
    hair("hair_braid_long", "Long Braid", "long,braid", "one long thick braid starting at the nape and falling forward over her right shoulder to her waist, with a smooth top"),
    hair("hair_braids_two", "Two Braids", "long,braid", "two neat braids, one behind each ear, falling forward over her shoulders to her chest, with a centre part"),
    hair("hair_ponytail_high", "High Ponytail", "ponytail,sporty", "a high bouncy ponytail on the top-back of her head with a plain hair tie, smooth sides, a few wispy baby hairs"),
    hair("hair_space_buns", "Space Buns", "updo,buns,playful", "two round space buns high on top of her head, one on each side, with a zig-zag centre part"),
    hair("hair_afro_curly", "Curly Afro", "curly,afro,volume", "a big round soft curly afro with lots of springy coily curls framing her face"),
    hair("hair_straight_bangs", "Long & Bangs", "long,straight,bangs", "long straight hair to the middle of her back with a full straight fringe of bangs"),
    hair("hair_pixie", "Pixie Cut", "short,pixie", "a cute short pixie cut with soft side-swept fringe and short tapered sides, ears visible"),
    hair("hair_ponytail_side", "Side Ponytail", "ponytail,playful", "a side ponytail tied above her left ear and falling over her shoulder with soft waves"),
    hair("hair_halfup_clip", "Half-Up", "long,halfup", "half-up hairstyle: the top section gathered at the back of her head with a small plain clip, the rest long and loose past her shoulders, with soft waves"),
    hair("hair_wavy_shoulder", "Shoulder Waves", "medium,wavy", "shoulder-length wavy hair with a side part and gentle bouncy waves"),
]


def small(iid, name, tags, desc, region, kind="diff", base=TPL, seeds=(1, 2)):
    return {"id": iid, "mode": "edit", "inputs": [base], "seeds": list(seeds), "kind": kind, "base": base,
            "region": region, "name": name, "tags": tags, "prompt": f"{desc}.{KEEP_SMALL}"}


# regions as canvas fractions (x0, y0, x1, y1); template_v1 is the 2048x4096-proportioned canvas
UPPER, LOWER, FEET = [0.1, 0.17, 0.9, 0.52], [0.1, 0.38, 0.9, 0.95], [0.15, 0.85, 0.85, 1.0]
EARS, NECK, WRISTS, HEAD = [0.2, 0.12, 0.8, 0.3], [0.3, 0.17, 0.7, 0.38], [0.0, 0.3, 1.0, 0.62], [0.15, 0.0, 0.85, 0.2]
HANDS = [0.0, 0.3, 1.0, 0.75]
others = [
    # tops (6)
    small("we_top_tee_star", "Star Tee", "western,everyday", "Put a short-sleeved white t-shirt with a big yellow star print on this exact girl, covering her camisole, tucked in at the waist", UPPER, "clothes"),
    small("we_top_blouse_frill", "Frilly Blouse", "western,party", "Put a pale pink blouse with a frilled Peter Pan collar and short puff sleeves on this exact girl, covering her camisole", UPPER, "clothes"),
    small("we_top_sweater_heart", "Heart Sweater", "western,winter", "Put a cosy lilac knitted sweater with a red heart on the front and long sleeves on this exact girl, ending at her hips", UPPER, "clothes"),
    small("we_top_hoodie_bunny", "Bunny Hoodie", "western,everyday,playful", "Put a mint-green hoodie with long sleeves and a front pocket on this exact girl, the hood down behind her neck with little bunny ears on it, ending at her hips", UPPER, "clothes"),
    small("in_top_kurti_print", "Block-Print Kurti", "indian,everyday", "Put a short Indian kurti on this exact girl: white cotton with indigo block-print flowers, three-quarter sleeves, mid-thigh length", UPPER, "clothes"),
    small("pk_top_kurta_embroidered", "Embroidered Kurta", "pakistani,everyday", "Put a short Pakistani kurta on this exact girl: lemon-yellow with white thread embroidery at the neckline, short sleeves, mid-thigh length", UPPER, "clothes"),
    # bottoms (6)
    small("we_bottom_jeans_blue", "Blue Jeans", "western,everyday", "Put full-length blue denim jeans with turned-up cuffs on this exact girl, covering her shorts", LOWER, "clothes"),
    small("we_bottom_culottes_denim", "Denim Culottes", "western,summer", "Put wide knee-length light-blue denim culottes on this exact girl, covering her shorts", LOWER, "clothes"),
    small("we_bottom_skirt_pleated", "Plaid Pleated Skirt", "western,school", "Put a red and navy plaid pleated skirt to the knees on this exact girl, covering her shorts", LOWER, "clothes"),
    small("we_bottom_skirt_twirl", "Twirly Floral Skirt", "western,party", "Put a full twirly knee-length skirt with a pink and yellow flower print on this exact girl, covering her shorts", LOWER, "clothes"),
    small("in_bottom_salwar_patiala", "Patiala Salwar", "indian,cultural", "Put white Patiala salwar trousers with deep soft pleats gathered at the ankles on this exact girl, covering her shorts", LOWER, "clothes"),
    small("pk_bottom_shalwar_mint", "Mint Shalwar", "pakistani,cultural", "Put loose mint-green shalwar trousers gathered at the ankles with a small lace trim on this exact girl, covering her shorts", LOWER, "clothes"),
    # shoes (8)
    small("we_shoes_sneakers_pink", "Pink Sneakers", "western,sporty", "Put pink sneakers with white laces and white soles on her bare feet", FEET, "clothes"),
    small("we_shoes_maryjane_red", "Red Mary-Janes", "western,party", "Put shiny red Mary-Jane shoes with a strap and white ankle socks on her bare feet", FEET, "clothes"),
    small("we_shoes_boots_brown", "Ankle Boots", "western,winter", "Put brown ankle boots with a soft cream fur trim on her bare feet", FEET, "clothes"),
    small("we_shoes_flats_sparkly", "Sparkly Flats", "western,party,sparkle", "Put silver glitter ballet flats with a little bow on her bare feet", FEET, "clothes"),
    small("in_shoes_jutti_gold", "Gold Juttis", "indian,cultural", "Put gold embroidered Indian juttis (flat slip-on shoes with a pointed toe) on her bare feet", FEET, "clothes"),
    small("pk_shoes_khussa_emerald", "Emerald Khussas", "pakistani,cultural", "Put emerald-green Pakistani khussa shoes with gold embroidery and a curled toe on her bare feet", FEET, "clothes"),
    small("jp_shoes_geta_red", "Geta Sandals", "japanese,cultural", "Put white tabi socks and low wooden geta sandals with red thongs on her bare feet", FEET, "clothes"),
    small("cn_shoes_slippers_silk", "Silk Slippers", "chinese,cultural", "Put red silk Chinese slippers with flower embroidery on her bare feet", FEET, "clothes"),
    # jewellery (8)
    small("in_earrings_jhumka_gold", "Gold Jhumkas", "indian,jewellery", "Give this exact girl small gold jhumka earrings (little bell-shaped drops) on both earlobes", EARS),
    small("in_earrings_jhumka_pearl", "Pearl Jhumkas", "indian,jewellery", "Give this exact girl small silver jhumka earrings with tiny pearls on both earlobes", EARS),
    small("we_earrings_star", "Star Studs", "western,jewellery", "Give this exact girl tiny yellow star stud earrings on both earlobes", EARS),
    small("we_necklace_pearls", "Pearl Necklace", "western,jewellery", "Give this exact girl a short necklace of small white pearls around her neck", NECK),
    small("we_necklace_locket", "Heart Locket", "western,jewellery", "Give this exact girl a thin gold chain necklace with a small heart locket", NECK),
    small("in_necklace_kundan", "Kundan Necklace", "indian,jewellery,festive", "Give this exact girl a small child-sized gold kundan necklace with little red and green stones", NECK),
    small("in_bangles_glass", "Glass Bangles", "indian,jewellery", "Give this exact girl a stack of colourful glass bangles in pink, green and gold on both wrists", WRISTS),
    small("we_bangles_charm", "Charm Bracelets", "western,jewellery", "Give this exact girl silver charm bracelets with tiny stars and hearts on both wrists", WRISTS),
    # hair accessories (8)
    small("we_hairacc_tiara_silver", "Silver Tiara", "princess,sparkle", "Put a small sparkly silver tiara with pale blue gems on top of her head", HEAD),
    small("we_hairacc_tiara_rose", "Rose Gold Tiara", "princess,sparkle", "Put a small rose-gold tiara with pink heart gems on top of her head", HEAD),
    small("we_hairacc_bow_pink", "Big Pink Bow", "cute", "Put a big pink satin hair bow on the top-left side of her head", HEAD),
    small("we_hairacc_bow_polka", "Polka Dot Bow", "cute", "Put a yellow hair bow with white polka dots on the top-right side of her head", HEAD),
    small("jp_hairacc_kanzashi_sakura", "Sakura Kanzashi", "japanese,cultural", "Put a Japanese kanzashi hair ornament with pink cherry-blossom flowers and small dangling strands on the left side of her head", HEAD),
    small("we_hairacc_pins_daisy", "Daisy Pins", "cute,flowers", "Put three little white daisy hair pins along the right side of her hair", HEAD),
    small("we_hairacc_flower_crown", "Flower Crown", "flowers,fairy", "Put a flower crown of small pink, white and yellow flowers with green leaves on her head", HEAD),
    small("in_hairacc_maang_tikka", "Maang Tikka", "indian,jewellery,festive", "Give this exact girl a small child-sized gold maang tikka: a thin chain along her centre parting with a small round pendant resting on the middle of her forehead", HEAD),
    # bags and handhelds (5)
    small("we_handheld_purse_heart", "Heart Purse", "western,cute", "Put a small red heart-shaped purse with a short handle in her right hand", HANDS),
    small("in_handheld_potli", "Potli Bag", "indian,cultural", "Put a small pink and gold embroidered Indian potli drawstring bag hanging from her right hand", HANDS),
    small("cn_handheld_fan_silk", "Silk Fan", "chinese,cultural", "Put a small open Chinese silk folding fan with a painted blossom branch in her right hand", HANDS),
    small("jp_handheld_uchiwa", "Uchiwa Fan", "japanese,cultural,summer", "Put a small round Japanese uchiwa paper fan with a goldfish picture in her right hand", HANDS),
    small("we_handheld_basket", "Flower Basket", "western,flowers", "Put a small wicker basket full of colourful flowers hanging from her right hand", HANDS),
]

FACE = [0.28, 0.17, 0.74, 0.37]
# from the face sub-layers in pack.json (eyes x329-728 y404-577, mouth x397-649 y590-726 in 1024x2048 space)
LIDS, CHEEKS, LIPS = [0.3, 0.185, 0.73, 0.265], [0.28, 0.25, 0.74, 0.335], [0.4, 0.285, 0.62, 0.35]
makeup = [
    small("core_makeuplid_pink", "Pink Eyeshadow", "makeup", "Add soft sheer pink eyeshadow on both of her upper eyelids, subtle and child-like", LIDS, base=CAP),
    small("core_makeuplid_lilac", "Lilac Eyeshadow", "makeup", "Add soft sheer lilac eyeshadow with a tiny sparkle on both of her upper eyelids, subtle and child-like", LIDS, base=CAP),
    small("core_makeuplid_gold", "Gold Shimmer", "makeup,sparkle", "Add a light golden shimmer eyeshadow on both of her upper eyelids, subtle and child-like", LIDS, base=CAP),
    small("core_makeupblush_peach", "Peach Blush", "makeup", "Add round soft peach blush on both of her cheeks", CHEEKS, base=CAP),
    small("core_makeupblush_rose", "Rosy Blush", "makeup", "Add round rosy pink blush on both of her cheeks with a tiny sparkle", CHEEKS, base=CAP),
    small("core_makeuplip_cherry", "Cherry Gloss", "makeup", "Make her lips a glossy cherry-pink tint, child-like and soft", LIPS, base=CAP),
    small("core_makeuplip_coral", "Coral Tint", "makeup", "Make her lips a soft coral tint, child-like", LIPS, base=CAP),
    small("core_makeuplip_berry", "Berry Gloss", "makeup", "Make her lips a light glossy berry-pink tint, child-like", LIPS, base=CAP),
    small("core_sticker_heart", "Heart Gem", "sticker,sparkle", "Add a tiny shiny pink heart gem sticker on her left cheek", FACE, base=CAP),
    small("core_sticker_star", "Star Gem", "sticker,sparkle", "Add a tiny shiny gold star sticker next to her right eye", FACE, base=CAP),
    small("core_sticker_butterfly", "Butterfly", "sticker,facepaint", "Add a tiny blue and purple butterfly face-paint on her right cheek", FACE, base=CAP),
    small("in_sticker_bindi", "Bindi Gem", "indian,sticker", "Add a tiny round red bindi with a little gold rim between her eyebrows", FACE, base=CAP),
]


def write(name, notes, jobs):
    (HERE / f"{name}.json").write_text(json.dumps({"name": name, "notes": notes, "jobs": jobs}, indent=1), encoding="utf-8")
    print(name, len(jobs), "items,", sum(len(j["seeds"]) for j in jobs), "images")


write("12_dresses", "0.2 wardrobe: 30 child-appropriate dresses on template_v1 (fronts, 3 seeds).", dresses)
write("13_hairstyles", "0.2: 10 hairstyles on the hair-cap base (fronts, 3 seeds).", hairs)
write("14_accessories", "0.2: tops, bottoms, shoes, jewellery, hair accessories, bags/handhelds (fronts, 2 seeds).", others)
write("15_makeup", "0.2: makeup (lid, blush, lip) and face stickers as edits of the hair-cap base, cut by difference.", makeup)
