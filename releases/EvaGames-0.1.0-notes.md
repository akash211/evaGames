# Eva Fashion Studio 0.1.0 (first test build)

**File:** `EvaGames-0.1.0.apk` (universal, about 51 MB, runs on any Android 7.0+ phone).
`EvaGames-0.1.0-arm64.apk` (19.5 MB) is the same app for modern 64-bit phones only; either one is fine.

No internet permission, no ads, no tracking, no accounts. Everything stays on the phone.

## What's in it

- **Onboarding:** type the child's name (or skip and be "Superstar"); the name shows at the top of the studio.
- **Living avatar:** she breathes, blinks and smiles in the front view.
- **Category rail** with painted icons:
  - Live: Dresses, Hairstyles, Hair colour, Skin tone.
  - Coming soon (greyed with a sparkle): Tops, Bottoms, Shoes, Jewellery, Hair bits, Bags, Makeup, Stickers.
- **Dresses:** ballgown, yukata, lehenga. **Hairstyles:** wavy bob, long hair, puffs.
- **Colours:** hair colours and skin tones recolour her live.
- **Scrolling item row** on phones (swipe sideways); a grid on tablets and in landscape.
- **360° rotate:** tap the round arrows or swipe on her to turn her through 8 views. Picking an item turns her back to the front.
- Sparkle burst when an item is put on; spoken prompts (speaker button toggles voice).

## Known issues

- **Hair side views incomplete:** the wavy bob turns all the way round, but long hair has only front and back, and puffs is front-only. When a view is missing, the nearest one is shown, so the hairstyle can jump as she turns.
- The bob looks straighter from the side than from the front.
- The yukata looks a little shorter from the side and back.
- Colours shift slightly between views; lighting flips in mirrored (left-side) views.
- Her face animates (blink, smile) in the front view only.
- Tab-bar icons (Studio / Challenge / My Looks) are still stock icons; Challenge and My Looks are "Soon".
- Landscape on a phone is cramped. Portrait is the intended way to play.
- The first launch shows a plain white screen with a blue logo for a few seconds while the art loads.

## How to install

1. Copy `EvaGames-0.1.0.apk` to the phone (USB cable, Google Drive, or Nearby Share).
2. Open it from the phone's Files / Downloads app.
3. The first time, Android asks to **allow installs from this source** (e.g. Files or Drive): allow it once, then go back and tap **Install**.
4. If Play Protect says the app is unrecognised, tap **More details → Install anyway** (it's unrecognised only because it isn't on the Play Store).
5. Open **Eva Fashion Studio** from the app drawer.

Future versions are signed with the same key, so they install over this one and keep the child's name and settings.
