# Eva Fashion Studio 0.4.0-preview1 (preview)

**File:** `EvaGames-0.4.0-preview1-arm64.apk` (61.8 MB, version code 2006). It is signed with the same key as 0.2.0 to 0.3.2, so it installs over them and keeps the child's name and settings. There is still no internet permission.

This is a **preview** made from the art finished so far (Akash, 16 Dec). About 400 side and back views are still being made. The full 0.4.0 follows when every section works for every model.

## New

- **Clothes bend between bodies.** Eva's clothes, shoes, bags and jewellery are drawn on Little Sister and Big Sister, bent to fit their shoulders, waist and legs. Little Brother gets Eva's tops, trousers, shorts, shoes and bags the same way, but not her skirts or girls' shoes.
- **Hairstyles for every person model.** Young Woman, Dad, Little Sister, Big Sister and Little Brother each have 6 hairstyles. Where a hairstyle leaves the old swim cap showing, the cap is now painted dark brown.
- **New clothes:**
  - Young Woman: 6 tops, 6 bottoms, 5 dresses (saree, kimono, shirt dress and more), 6 pairs of shoes.
  - Dad: 6 tops, 6 bottoms, 6 outfits (sherwani, yukata, tracksuit, raincoat and more), 6 pairs of shoes.
  - Little Brother: 6 tops, 6 bottoms, 6 outfits (jinbei, dungarees, raincoat and more), 6 pairs of shoes.
  - Bunny: 6 tops, 6 bottoms, 6 dresses, 6 pairs of shoes.
- **Bags:** 4 crossbody bags each for Young Woman, Dad, Little Brother and Bunny.
- **Jewellery and accessories:**
  - Young Woman: heart necklace, studs, glass bangles, hair clips.
  - Dad and Little Brother: cap, sunglasses, watch, bow tie.
  - Bunny: bell collar, glasses, bracelet, scarf.
- **Bunny's head pieces** (under Hair bits): fur tuft, bow, sun hat, daisy, party hat, flower crown.
- **Makeup and face paint:**
  - Makeup for Young Woman, Little Sister and Big Sister.
  - Face paint for Dad, Little Brother and Bunny: tiger, superhero mask, stars, rainbow.
- For models other than Eva, the studio shows only the sections that work for them, with no "coming soon" tiles.

## Still missing (coming in 0.4.0)

- **360° turn for the new models.** They show the front only; the turn arrows appear only for Eva. Their side and back views are being made now (about 400 pictures left).
- **Hair colour, skin tone and stickers** for the models other than Eva. These sections are hidden for them for now.
- **Challenge** still plays with Eva only.
- **Small art issues:**
  - Big Sister's own shorts can show under a short tee.
  - Dad's white shorts can peek beside his jeans.
  - A few hairstyles leave a thin edge of the cap.
  - The thumbnails of the face looks are pale.
- **Retries:** Young Woman's anarkali is still being redone.

## Checks

- `flutter analyze`: no issues. `flutter test`: 90 tests pass. One new test: Eva's items bend onto the sisters and Little Brother, never onto Dad or the Bunny, and every person model has hairstyles with a default.
- Emulator smoke test of all 7 models (start look, a dress or top, hairstyles, bags, makeup or face paint, Challenge). The screenshots are in `art-src/review/smoke_0.4.0p1/`, which is not in git.
