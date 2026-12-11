# Eva Fashion Studio 0.3.2

**File:** `EvaGames-0.3.2-arm64.apk` (54.5 MB, version code 2005). It is signed with the same key as 0.2.0, 0.3.0 and 0.3.1, so it installs over them and keeps the child's name and settings. There is still no internet permission.

## New models

- **Little Sister** (about 6, black ponytail). She comes from the young woman's first try, which came out as a little girl; Akash asked to keep her as her own model.
  - 6 items: star tee, pink leggings, yellow pinafore, pink and gold mini lehenga, purple sneakers, red sandals.
  - She starts in the star tee, leggings and sneakers.
- **Young Woman** (about 20, slim, ponytail).
  - 5 items: teal kurti with white trousers, yellow floral maxi dress, blue jeans, tan flats, gold juttis.
  - She starts in her white t-shirt, the jeans and the flats.
- Both models' shoes cover the whole foot. They were cut with the same method as Eva's 0.3.1 shoes.
- The young woman's ponytail is drawn over her kurti and maxi dress. Before, it disappeared under them.
- Under Little Sister's leggings, the parts of her own wider shorts that showed at the hips are filled in pink.
- There are now 7 models in the picker: Eva, Big Sister, Little Brother, Dad, Bunny, Little Sister and Young Woman.

## Left out

- **The young woman's white blouse:** in all 3 tries the art was drawn shifted, so the blouse sat off her shoulders. The cut is kept in `art-src/_removed_2026-12-11/`.

## Known issues

- Little Sister's leggings look a little wide at the hips, where her shorts are filled in.
- The new models have no hairstyles or hair colours of their own; the same is true of the other new models.
- The round model button overlaps the young woman's hair a little, because she is taller than the others.
- Everything listed for 0.3.1 still applies.

## Art made today

Akash allowed GPU work during the day today. The GPU ran from 13:27 to 14:50 and made 50 images, with no pauses for heat. Picks and contact sheets are in `art-src/review/`: `woman20_round2.png`, `woman20_haircap.png`, `girl6_haircap.png` and `new_models_dressed.png`.

## Checks

- `flutter analyze` found no issues, and all 84 `flutter test` tests passed.
- `validate.py` found 0 errors in 216 items. Signer SHA-256 `c3104c58…a7415f5a`. No `INTERNET` permission.
- On the emulator, in the release build: both models are in the picker. Each was dressed in her starter outfit and two dresses. Screenshots are in `art-src/review/smoke_0.3.2/`.
