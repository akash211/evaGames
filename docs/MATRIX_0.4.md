# 0.4.0 completeness matrix

Akash's rule (2026-12-11): 0.4.0 ships only when every section works for every model. Nothing may be "coming soon" or look unusable, and there are no interim versions. Where a section does not suit a model, it gets a fitting equivalent instead of being hidden.

The plan is in ARCHITECTURE 4.10. The job files are in `tools/artgen/jobs/make_round4_jobs.py` (27–32).

## Body types

| Body | Family | Models today | Clothes come from |
|---|---|---|---|
| `girl` (Eva's body) | child | Eva | Eva's own wardrobe (190 items) |
| `girl6` | child | Little Sister | Eva's items, **bent** onto her body |
| `girl11` | child | Big Sister | Eva's items, **bent** |
| `boy7` | child | Little Brother | Eva's neutral items (tees, jeans, shorts, hoodies, kurtas), bent, plus native boys' clothes |
| `woman20` | adult | Young Woman | native |
| `dad` | adult | Dad | native |
| `bunny` | bunny | Bunny | native |

New models are a body plus a face, hairstyle, skin, eye colour and name (4.10). 30–40 models need only these 7 bodies.

The bending check on 2026-12-11 (`art-src/review/bend_preview.png`) bent the ballgown, anarkali, star tee, jeans, kimono and pinafore onto Little Sister, Big Sister and Little Brother, and all of them fit. Two small gaps showed: the body's own shorts peek out under a short tee, and a sleeve can be missing under the pinafore. Gaps like these are checked automatically per item and body: an item that leaves the body's underwear showing gets a fill (the `under` part, as in 0.3.2) or is left off that body.

## Matrix

Key: **E** = Eva's art; **B** = bent from Eva; **N** = new native art (in tonight's queue); **R** = recolour on the phone (no art); **S** = shared and placed by anchors; **V** = needs turnaround views.

| Section | Eva | Little Sister | Big Sister | Little Brother | Young Woman | Dad | Bunny |
|---|---|---|---|---|---|---|---|
| Tops (≥6) | E 29 | B 29 | B 29 | B ~8 + N 4 (+2 now) | N 6 | N 3 + 3 now | N 5 + 1 now |
| Bottoms (≥6) | E 30 | B 30 | B 30 | B ~8 + N 4 (+2) | N 5 + 1 now | N 4 + 2 now | N 5 + 1 |
| Dresses / outfits (≥6) | E 33 | B 33 | B 33 | B (kurta) + N 3 (+3) | N 4 + 2 now | N 4 + 2 now | N 3 + 3 |
| Footwear (≥6) | E 21 | B 21 | B 21 | B ~6 + N 4 (+2) | N 4 + 2 now | N 4 + 2 now | N 6 |
| Bags (≥4) | E 9 | B 9 | B 9 | N 4 | N 4 | N 4 | N 4 |
| Jewellery (≥4) | E 13 | B 13 | B 13 | **accessories** N 4 (cap, sunglasses, watch, bow tie) | N 4 | **accessories** N 4 | N 4 (bell collar, glasses, bracelet, scarf) |
| Hairstyles (≥6) | E 13 | N 6 | N 6 | N 6 | N 6 | N 6 | **head pieces** N 6 (fur tuft, bow, sun hat, daisy, beanie, tiara) |
| Hair colour | R | R | R | R | R | R | **fur/bow colour** R |
| Skin tone | R | R | R | R | R | R | **fur colour** R (white, cream, grey, brown) |
| Makeup | E 8 | N 4 | N 4 | **face paint** N 4 | N 4 | **face paint** N 4 | **face paint** N 4 |
| Stickers | S | S | S | S | S | S | S |
| 360° views | V base done | V base N 4 | V base N 4 | V base N 4 | V base N 4 | V base N 4 | V base N 4 |
| Challenge | ok | needs a body-matched rival | same | same | same | same | same |
| Photo shoot | ok | ok | ok | ok | ok | ok | ok |

"now" = items the model already has from 0.3.

## Images

| Batch | Images | When |
|---|---|---|
| 28 hairstyles and head pieces (36 × 3 seeds) | 108 | night 1 (Dec 12) |
| 29 native wardrobe (68 × 3) | 204 | night 1 |
| 30 bags (16 × 3) | 48 | nights 1–2 |
| 31 jewellery and accessories (16 × 3) | 48 | night 2 |
| 32 makeup and face paint (24 × 3) | 72 | night 2 |
| 27 base views, 4 views × 6 bodies (× 3) | 72 | night 2 |
| **Fronts total** | **552** | **~2 nights** |
| Item turnaround views (1 seed each): about 126 Eva items without views, about 160 native items and 12 sister hairstyles, × 4 views (fr, r, br, b; the other side is mirrored) | ~1,200 | nights 3–9 |
| Retries for items with no usable seed (estimated 10%) | ~150 | spread over the nights |

That is about 1,900 images, roughly 9 nights at the measured speed: about 80 s per front and 155 s per view. Bent items reuse Eva's views, bent with the body's view anchors, so the sisters need no views of their own clothes. If GPU time during the day is allowed on some days, it goes faster.

## What else must work before 0.4.0

- Code:
  - body types and anchors (started 2026-12-11: `body_warp.dart`, `bodies.json`, tests);
  - bent drawing in the avatar painter (`drawVertices`);
  - placing universal items;
  - a model = body + face + hair;
  - the Challenge rival on the same body as the player;
  - the hair, colour and makeup sections per body, with the bunny's equivalents.
- Checks:
  - an automatic underwear-showing check per bent item and body;
  - a contact sheet per model and section, reviewed before release;
  - an emulator pass of every section for every model.
