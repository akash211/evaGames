"""Shared constants for the EvaGames asset pipeline. Mirrors docs/ASSET_MANIFEST.md."""
import re

TEMPLATE_W, TEMPLATE_H = 1024, 2048
MASTER_W, MASTER_H = 2048, 4096
THUMB = 256
PART_BUDGET_BYTES = 4 * 1024 * 1024  # decoded RGBA
# full-body dresses with wide skirts span almost the whole template width (ASSET_MANIFEST section 1)
PART_BUDGET_BYTES_BY_SLOT = {"dress": 6 * 1024 * 1024}

# slot -> (z_min, z_max)  (ASSET_MANIFEST.md section 3)
Z_BANDS = {
    "hair.back": (100, 109), "hairAcc.back": (110, 119),
    "drape.back": (120, 139), "outer.back": (120, 139), "bag.back": (120, 139),
    "legwear": (220, 229), "shoes": (230, 239), "anklets": (240, 249), "bottom": (300, 309),
    "top": (310, 319), "dress": (320, 329), "waist": (330, 339),
    "outer": (340, 349), "bangles": (350, 359), "bracelets": (350, 359),
    "necklace": (360, 369), "drape": (370, 379), "handheld": (380, 389),
    "sticker": (560, 569), "hair.front": (600, 609),
    # earrings above the front hair (0.2): the cut-outs are exactly what the model drew over the hair (a jhumka hangs
    # in front of a bob), so under the hair they vanished
    "earrings": (610, 612), "hairAcc": (613, 619), "eyewear": (620, 629),
    # makeup as cut-out layers (0.2): lid tint under the eye sub-layers (500) so blinking covers it; lip tint under the
    # mouth expression sub-layers (535) so a smile replaces it; blush between them
    "makeupLid": (496, 499), "makeupBlush": (528, 531), "makeupLip": (532, 534),
}
INNERWEAR_Z = 210
MIN_WARDROBE_Z = 220

# part name -> which band key to use for a given slot
PART_BAND = {
    ("hair", "back"): "hair.back", ("hair", "front"): "hair.front",
    ("hairAcc", "back"): "hairAcc.back", ("drape", "back"): "drape.back",
    ("outer", "back"): "outer.back", ("handheld", "back"): "bag.back",
}

COLLECTIONS = {"in", "pk", "we", "cn", "jp", "ev", "core",
               # 0.3 clothes from around the world (country codes)
               "gh", "id", "ke", "kr", "ma", "mx", "ng", "nl", "no", "ru", "sc", "ua", "us", "vn"}
CATEGORY_TO_SLOT = {
    "dress": "dress", "top": "top", "bottom": "bottom", "outer": "outer",
    "waist": "waist", "drape": "drape", "legwear": "legwear", "shoes": "shoes",
    "necklace": "necklace", "earrings": "earrings", "bangles": "bangles",
    "hairacc": "hairAcc", "eyewear": "eyewear", "handheld": "handheld",
    "bag": "handheld", "anklet": "anklets",
    "sticker": "sticker", "hair": "hair",
    "makeuplid": "makeupLid", "makeupblush": "makeupBlush", "makeuplip": "makeupLip",
}
# items with front art only that are hidden (not blocking the turn) in the other views
HIDE_IN_VIEWS_SLOTS = {"makeupLid", "makeupBlush", "makeupLip", "sticker", "earrings"}
# "over" and "under" (0.3.2): extra pieces of an item drawn in its own band, e.g. the young woman's ponytail over a dress
# (z 329) or a fill under leggings that hides the model's own wider shorts (z 300)
PARTS = {"main", "back", "front", "visible", "thumb", "over", "under"}
VIEWS = ("f", "fr", "r", "br", "b", "bl", "l", "fl")  # ARCHITECTURE 4.8; files of non-front views end in _<view>
MIRROR_OF = {"fl": "fr", "l": "r", "bl": "br"}

ITEM_FILE_RE = re.compile(
    r"^(?P<collection>[a-z]+)_(?P<category>[a-z]+)_(?P<name>[a-z0-9_]+?)__(?P<part>[a-z]+)(_(?P<view>fr|r|br|b|bl|l|fl))?\.(webp|png)$"
)


def band_for(slot: str, part: str) -> tuple[int, int]:
    key = PART_BAND.get((slot, part), slot)
    return Z_BANDS[key]
