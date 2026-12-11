# Eva Fashion Studio 0.3.0

**File:** `EvaGames-0.3.0-arm64.apk` (51.2 MB, for modern 64-bit Android phones, Android 7.0+).
It installs over 0.2.0 and keeps the child's name and settings, because both are signed with the same key.
Version code 2003.

The app still has no internet permission, no ads, no tracking and no accounts. Everything stays on the phone.
The only permission is storage on Android 7–9, asked the first time a photo is saved to the phone (Android 10+ needs none).

## What's new

- **Four new models.** The button next to **Done!** opens "Who shall we dress up?": Eva, Big Sister, Little Brother, Dad and Bunny.
  - Each new model starts in their own outfit and has their own wardrobe: Big Sister 9 items, Little Brother 9, Dad 9, Bunny 7.
  - New models keep their own hair; hairstyles, hair colour, skin tone, makeup and stickers are for Eva only (see known issues).
  - The chosen model is remembered and comes back dressed when the app is opened again.
- **Much bigger wardrobe for Eva: 171 items (up from 93).**
  - Tops 28 (was 6) and bottoms 30 (was 6), in styles from Korea, Mexico, Scandinavia, India, Pakistan, Japan, China, Ghana, Morocco, Hawaii, the Netherlands, Russia, Ukraine, Vietnam and the West.
  - Footwear 21 (was 7): sandals, chappals, low block heels and more.
  - Shoe peek: putting shoes on under a long dress or skirt lifts the hem for a moment so the shoes show.
  - **Bags are live: 9 bags** (heart and bunny crossbody, denim shoulder bag, bow handbag, rainbow backpack, gold potli, flower basket, beaded bag, kinchaku).
  - More jewellery: 5 necklaces, 4 bangle sets, an anklet; 11 hair accessories.
- **Big Makeup section.** Lipstick, lip gloss, blush, kajal & liner, eyelashes, eyeshadow, glow, shimmer and face gems. Each has a rainbow colour picker plus a light-to-dark slider, quick colour swatches and sizes. Tapping a colour zooms in on the face.
- **Stickers go anywhere.** Drag a sticker anywhere on the doll, pinch or use the slider to resize, long-press to remove, up to 10. They never land on the underwear area.
- **Photo Shoot.** **Done!** opens a stage with 8 scenes and 6 frames. The camera button takes a clean picture, which goes into **My Looks**; **Save to phone** puts it in the gallery (Pictures/EvaGames).
- **My Looks tab is live:** all saved photos, big view, save to phone, delete (with "are you sure").
- **Challenge tab is live: Style Challenge with Mimi.** Pick a theme (Royal Party, Festival Glam, Cultural Runway, Sunny Day, Winter Wonderland, Fairy Garden…), dress up while Mimi dresses up too, then both get stars for outfit, makeup and theme match. The Challenge is always played with Eva; if another model was chosen, it comes back afterwards.
- **Make me from a photo (grown-ups).** In the model picker, behind a grown-up sum. Pick a photo with one face: the phone works out skin tone, hair colour and hair length and offers them for Eva. The photo is never saved or sent anywhere; only those three values are kept.

## Fixed during the release check (since preview 3)

- New models opened in their underwear instead of their starter outfit.
- A new model reopened in its underwear after the app was restarted.
- Hair colour and skin tone were offered for new models but did nothing.
- Bunny's ears and white fur were cut off at the edges.
- During a Challenge with a new model chosen, the model button covered the theme label and the round was played on the wrong body.
- The tab bar covered the "Make me from a photo" button.
- Eva could open without her hair until something was tapped.
- Bags carried leftover bits of arms, hands and outlines; these are cleaned now.
- Dad's icon in the picker looked like a girl.

## Known issues

- **New models are simpler than Eva.** They have their own fixed hair and only their starter wardrobe; no hairstyles, makeup, stickers, hair colour or skin tone yet. Each needs its own fitted art, which is queued for the night runs.
- **Big Sister looks like a younger, fuller girl** rather than an 11-year-old.
- **Left out:** the ruffle top, the sling bag, the star backpack and the straw bag (cut-outs not clean enough), and Bunny's sneakers.
- **New items are front view only.** While Eva wears any of them, the turn arrows are hidden (as in 0.2). Turnaround art is being made overnight.
- **Some bag straps are a little thin or broken in places** after the clean-up, and a bag no longer has a hand holding the handle.
- **Make me** has no camera option yet (photo picker only).
- Carried over from 0.2: some voice lines have only the Indian voice, rough fringe edge on straight bangs.

## How it was checked

- `flutter analyze`: no issues. `flutter test`: all 84 tests pass.
- Signer certificate SHA-256 `c3104c58…a7415f5a`, the same as 0.2.0; installed over 0.2.0 on the emulator and the profile was kept.
- No `INTERNET` permission in the APK.
- Emulator run (1080×2400 phone): each model, new tops/bags, makeup with the colour picker, stickers (add and drag), Photo Shoot with save to phone, Challenge (from Eva and from Little Brother), Make me opening, app restart. Screenshots in `art-src/review/smoke_0.3.0/`.
