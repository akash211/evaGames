# EvaGames · Fashion Studio — Asset Manifest

> The contract between art and code. The asset tool (`tools/assets/validate.py`) enforces every rule marked **[V]**. Update this file first whenever a new slot, anchor or band is needed.

## 1. Coordinate system
- **Template space:** 1024 × 2048 px, origin top-left, y down. All offsets and anchors are in template space.
- **Master space:** 2048 × 4096 (art-src files). The tool scales masters by 0.5 on export.
- Every exported part is **trimmed** to its alpha bounding box (with 2 px padding) and stored with its `offset` = top-left of the trimmed box in template space. **[V]** offset + size must lie inside the template.
- Format: WebP lossless with alpha for line-heavy parts; WebP lossy q90 with alpha for large painted fabrics (tool decides by size; both under the per-part budget). **[V]** decoded part ≤ 4 MB, except `dress` parts ≤ 6 MB (a full ballgown or lehenga skirt spans ~95% of the template width; changed 2026-12-08 after the Phase 0 spike).

## 2. Named anchors (template space, px)
Anchors are used for effect origins, the head-tilt pivot, sticker snapping and validation. Values are the Phase 0 template's planned positions and **must be re-measured from the final template** (the tool writes them to `assets/avatar/anchors.json`).

| Anchor | x | y | Used for |
|--------|---|---|----------|
| `head_top` | 512 | 150 | tiaras, effect origin for hair items |
| `face_center` | 512 | 400 | makeup fx, expression bubbles |
| `eye_l` / `eye_r` | 445 / 579 | 395 | eye makeup brush paths (viewer's left/right) |
| `cheek_l` / `cheek_r` | 425 / 599 | 470 | blush puff, sticker snap |
| `mouth` | 512 | 505 | lip brush |
| `ear_l` / `ear_r` | 360 / 664 | 420 | earrings |
| `forehead` | 512 | 300 | bindi, tikka, gems |
| `neck_pivot` | 512 | 590 | head-group rotation pivot |
| `neck_base` | 512 | 640 | necklaces |
| `shoulder_l` / `shoulder_r` | 405 / 619 | 680 | dupatta, straps |
| `chest` | 512 | 780 | tops fx origin |
| `waist` | 512 | 930 | belts, obi, sashes |
| `hip` | 512 | 1040 | bottoms fx origin |
| `wrist_l` / `wrist_r` | 330 / 700 | 1080 | bangles, bracelets |
| `hand_hold` | 712 | 1120 | handbags, fans (right hand, viewer's right) |
| `knee` | 512 | 1430 | sharara/gharara band |
| `ankle_l` / `ankle_r` | 462 / 566 | 1760 | shoes fx, anklets |
| `feet_ground` | 512 | 1880 | idle-animation scale/rotate origin, floor shadow |

## 3. Z-index band map
Lower draws first. Items pick a `z` inside their slot's band; ties are broken by slot order in this table. **[V]** z within band.

| z band | Slot / layer | Group | Removable | Notes |
|--------|--------------|-------|-----------|-------|
| 100–109 | `hair.back` | head | swap only | long hair behind body |
| 110–119 | `hairAcc.back` | head | yes | bows/ribbons behind head, obi-style hair bows |
| 120–139 | `drape.back`, `outer.back`, `bag.back` | body | yes | dupatta back fall, cape/coat back, bag strap behind |
| 200 | `body.skin` | body | no | recoloured skin, includes neck overlap |
| 202 | `body.face` | head | no | face skin details, nose, permanent cheek tint |
| **210** | **`base.innerwear`** | body | **NEVER** | camisole + shorts. Drawn always. No wardrobe part may use z 200–219; parts below 200 are behind the body (e.g. dupatta back). **[V]** |
| 220–229 | `legwear` | body | yes | tights, socks, tabi, churidar leggings |
| 230–239 | `shoes` | body | yes | may define a `visible` part when a long skirt hides most of the shoe |
| 300–309 | `bottom` | body | yes | skirts, jeans, salwar, sharara, gharara |
| 310–319 | `top` | body | yes | choli, tees, kurti, kameez |
| 320–329 | `dress` | body | yes | full-body: gowns, lehenga set, anarkali, qipao, kimono, yukata, hanfu (excludes top + bottom) |
| 330–339 | `waist` | body | yes | belts, obi, sashes, kamarbandh |
| 340–349 | `outer.front` | body | yes | jackets, cardigans |
| 350–359 | `bangles`, `bracelets` | body | yes | stackable, per wrist |
| 360–369 | `necklace` | body | yes | |
| 370–379 | `drape.front` | body | yes | dupatta front part over the shoulder/arms |
| 380–389 | `bag.front`, `handheld` | body | yes | bags, fans |
| 390 | `body.handOverlay` | body | auto | fingers redrawn over a handheld; shown only when `handheld`/`bag` equipped |
| 500 | `face.eyes` | head | no | eye whites, iris (recoloured), catchlights; per expression/blink state |
| 505 | `makeup.lid` (tint) | head | yes | eyeshadow tint applied to the face's lid mask |
| 510 | `face.lids` | head | no | lid line, crease; blink frames |
| 515 | `makeup.liner` | head | yes | painted per face × eye state |
| 520 | `makeup.lashes` | head | yes | painted per face × eye state |
| 525 | `face.brows` | head | no | recoloured to match hair |
| 530 | `makeup.blush` (tint) | head | yes | cheek mask tint |
| 535 | `face.mouth` + `makeup.lip` (tint) | head | expression | lip mask tint per mouth expression |
| 540 | `makeup.shimmer` | head | yes | glitter texture through face shimmer mask |
| 560–569 | `face.stickers`, `bindi`, `tikka` | head | yes | free-placed within allowed zones |
| 600–609 | `hair.front` | head | swap only | fringe, front locks, top of head |
| 610–612 | `earrings` | head | yes | above hair front since 0.2: the cut-outs are what shows over the hair, and below it the jhumkas vanished (hairAcc moved to 613–619) |
| 613–619 | `hairAcc.front` | head | yes | tiaras, hairpins, kanzashi, ribbons, jhoomar |
| 620–629 | `eyewear` | head | yes | sunglasses |
| 900+ | fx overlays | — | — | not part of the avatar; never captured with item data |

**As built in 0.2:** makeup is a set of cut-out layers rather than tints (the face masks of §4.7 are not built yet):
`makeupLid` z 496–499 (under the eye sub-layers at 500, so a blink covers it), `makeupBlush` z 528–531, `makeupLip`
z 532–534 (under the mouth expression sub-layers at 535, so a smile replaces it); stickers z 560–569. Makeup, stickers and
earrings carry `"hideInViews": true`: they have front art only and are simply not drawn in the other views, instead of
stopping the doll from turning. Bangles have their own `bangles` slot (z 350–359).

## 4. Slots
| Slot | Max | Conflicts / rules |
|------|-----|-------------------|
| `hair` | 1 (required) | provides `hair.front` and, for styles that fall behind the body, `hair.back`; tags e.g. `updo`, `long`, `curly`, `bangs`. Phase 0: the asset tool splits a single extracted hair image at the shoulder line (template y 761): below it becomes `back` (z 102), the rest `front` (z 602). Short styles (bob, puffs) have only `front`. A hand-painted back/front split replaces this later. |
| `dress` | 1 | removes `top`, `bottom` |
| `top`, `bottom` | 1 each | remove `dress` |
| `outer` | 1 | |
| `waist` | 1 | kimono/yukata auto-add default obi if empty |
| `drape` | 1 | dupattas, shawls |
| `legwear` | 1 | |
| `shoes` | 1 | |
| `necklace`, `earrings`, `eyewear`, `handheld` | 1 each | `handheld` covers bags + fans; enables hand overlay |
| `bangles` | 2 (one per wrist) | |
| `hairAcc` | 2 | each declares `needsHairTags` |
| `stickers` | 6 | includes bindi and face gems |
| makeup channels | 1 each | `lid`, `liner`, `lashes`, `blush`, `lip`, `shimmer` |

## 5. File naming
Lowercase, `snake_case`, ASCII only. **[V]**

```
<collection>_<category>_<name>[_<variant>]__<part>.webp
```
- `collection`: `in` (Indian), `pk` (Pakistani), `we` (Western), `cn` (Chinese), `jp` (Japanese), `ev` (everyday), `core`
- `category`: `dress`, `top`, `bottom`, `outer`, `waist`, `drape`, `legwear`, `shoes`, `necklace`, `earrings`, `bangles`, `hairacc`, `eyewear`, `handheld`, `sticker`
- `part`: `main`, `back`, `front`, `visible`, `thumb`
- 360° turnaround (ARCHITECTURE §4.8, 8 views): every part has a view suffix: `__main_f`, `__main_fr`, `__main_r`, `__main_br`, `__main_b`, `__main_bl`, `__main_l`, `__main_fl`. Items flagged `mirrorable` may omit `_fl`, `_l`, `_bl` (rendered as flipped `_fr`, `_r`, `_br`). Anchors (§2) and z-bands (§3) get one table per view; the tables above are the `f` view.
  As built: the front keeps its plain name (`__main.webp`); other views add `_<view>` (`we_dress_ballgown_rose__main_r.webp`, `core_hair_bob_wavy__front_b.webp`, `core_body_template__base_br.webp` + `_br_region.webp`). In pack.json an item has `"mirrorable": true|false` and `"views": {"fr": [parts], ...}`; the base has `"mirrorable"` and `"views": {"fr": {file, offset, size, region}, ...}`. View images are stored at the generator's resolution (736×1440 canvas) and placed (stretched) into their template-space rect, like the front base. In views every hair part is `front` (z 602, over the dress).

Examples:
```
in_dress_lehenga_peacock__main.webp
in_drape_dupatta_mirror__back.webp
in_drape_dupatta_mirror__front.webp
pk_bottom_gharara_jade__main.webp
jp_dress_yukata_goldfish__main.webp
jp_waist_obi_bunko_red__main.webp
cn_hairacc_buyao_peony__front.webp
we_shoes_maryjane_pink__visible.webp
we_dress_ballgown_rose__thumb.webp
```

Avatar base assets:
```
core_body_template__skin.webp           greyscale, recoloured
core_body_template__innerwear.webp      fixed colours, z 210
core_body_template__handoverlay.webp
core_face_<faceid>__<layer>_<state>.webp
   layer: skin | eyes | lids | brows | mouth | liner_<style> | lashes_<style>
   state: open | half | closed  (eyes/lids/liner/lashes) ;  smile | bigsmile | giggle | wow | proud (mouth)
core_face_<faceid>__mask_<region>_<state>.webp   region: lid | cheek | lip | shimmer
core_hair_<hairid>__back.webp / __front.webp   greyscale, recoloured
palette_<kind>_<name>.png                       256×1 gradient maps (skin, hair, eyes, fabric)
```

As built (Phase 0, 2026-12-08):
```
avatar/core_body_template__base_region.webp        region map for the base: R skin, G hair cap, B lashes+brows
avatar/core_face_01__eyes_closed.webp (+ _region)  eyes:closed, eyes:giggle (z 500); mouth:bigsmile, mouth:giggle (z 535)
palettes/palette_skin_01..10.png                   target skin tones (very fair → deep), indexed by painted brightness
palettes/palette_hair_<black|darkbrown|chestnut|honey|rose|lavender>.png
palettes/palette_skinsrc_base.png, palette_hairsrc_cap.png, palette_hairsrc_<hair id>.png   measured source palettes
```
The base's painted open eyes + gentle smile are the default state; `eyes:half` is drawn as `eyes:closed` at 55%. In pack.json: `base.region`, a `face` section (`{id, parts: [{channel, state, file, region, offset, size, z}]}`), a `recolor` section (`skinSource`, `hairSource`, `defaultSkin`, `defaultHair`, `skin[]`, `hair[]` with `{id, name, file, swatch}`), and hair items get `recolor: {kind: "hair", source}`. The validator checks region sizes, face set completeness, palette sizes (256×1) and 10 skin tones.

Folder layout in `app/assets/`:
```
avatar/   body + faces + anchors.json
hair/
wardrobe/<collection>/
makeup/   liner/lashes styles, sticker sprites, glitter textures
palettes/
fx/       sparkle, glint, heart, star, ribbon, brush, puff sprites; shaders/*.frag
backgrounds/, frames/, ui/icons/, audio/
packs/<pack_id>/pack.json
```

## 6. Item entry (pack.json schema)
```json
{
  "id": "in_dress_lehenga_peacock",
  "collection": "in",
  "slot": "dress",
  "name": "Peacock Lehenga",
  "parts": [
    { "part": "main", "file": "wardrobe/in/in_dress_lehenga_peacock__main.webp",
      "offset": [318, 640], "size": [402, 1220], "z": 322, "group": "body" }
  ],
  "thumb": "wardrobe/in/in_dress_lehenga_peacock__thumb.webp",
  "recolor": { "enabled": true, "palettes": ["fabric_ruby", "fabric_peacock", "fabric_marigold"] },
  "tags": ["festive", "royal", "cultural", "indian", "sparkle"],
  "colors": ["#1B6F8A", "#F2B134"],
  "hides": { "shoes": "visible" },
  "requires": [],
  "needsHairTags": [],
  "fxPool": ["sparkle", "shimmer", "twirl", "ribbon"],
  "since": "1.0.0",
  "source": { "kind": "generated+cleanup", "model": "<model id>", "licence": "<licence>", "reviewedBy": "Akash", "reviewedOn": "2026-12-xx" }
}
```
`offset` and `size` are written by the asset tool, never typed by hand.

Avatar preset entry:
```json
{ "id": "avatar_amara", "skin": "skin_08", "face": "face_02", "eyes": "eye_darkbrown",
  "hair": "hair_puffs_curly", "hairColor": "hair_black", "expression": "smile",
  "starterLook": ["we_dress_party_tulle_yellow", "ev_shoes_flats_gold"] }
```

## 7. Validation rules [V] (tools/assets/validate.py)
1. Every file referenced exists; every file in `assets/` is referenced (no orphans).
2. Naming matches §5.
3. Offsets inside template; `z` inside the slot's band; no wardrobe `z` in 200–219 (body + innerwear).
4. Required parts present per slot (`hair` needs `front`, `back` only when the style falls behind the body; `drape` needs `front`).
11. A pack defines the avatar `base` (skin + innerwear in Phase 0) at z 200, inside the template.
5. Thumbnails exist, are 256×256, and are not blank (alpha coverage ≥ 15%).
6. Face sets complete: every face has every eye state and every expression, plus all masks.
7. Alignment check: each wardrobe part's alpha must not extend outside the template's "allowed area" mask for its slot (catches mis-painted or shifted items), and neck/wrist/ankle seam rows must be covered when the slot claims to cover them.
8. Recolour items are greyscale (saturation ≤ 0.05 in the recoloured region).
9. Budgets: per-part decoded ≤ 4 MB (`dress` ≤ 6 MB); per-pack total ≤ 40 MB compressed.
10. No file from `_placeholder/` in a release build.

## 8. Thumbnails
- 256 × 256 WebP, item centred on a transparent background, scaled to fit 85% of the box, with a soft 8% contact shadow. Generated by the tool from the main part(s), with a manual override allowed (`__thumb.webp` in art-src).
- Hair thumbnails show the style on a neutral head silhouette in the default colour; colour swatches render from palettes.
