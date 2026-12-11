# Eva Fashion Studio 0.3.1

**File:** `EvaGames-0.3.1-arm64.apk` (53.1 MB, version code 2004). It installs over 0.3.0 and 0.2.0 and keeps the child's name and settings, because it is signed with the same key.
There is still no internet permission.

Fixes from Akash's review of 0.3.0 (2026-12-10).

## Fixed

- **"Make me from a photo" now works.** Every photo failed in 0.3.0, so the cause was not the photos:
  - The release build's code shrinker (R8) had renamed parts of the MediaPipe face-detector library that it looks up by name. Loading the detector crashed with "Field platform_ … not found", and then "no caller found on the stack", so every photo ended on "That photo didn't work".
  - Keep rules for MediaPipe, protobuf and Flogger are now in `android/app/proguard-rules.pro`.
  - Also improved:
    - Photos stored sideways with an EXIF rotation are turned upright before detection.
    - When no face is found in the whole photo, overlapping crops are tried, so a child far from the camera is found.
    - If there are several faces, the biggest one is used; it only asks for another photo when two faces are about the same size.
    - The detection threshold is lower (0.3).
    - Photo pickers that return the photo in a different field are handled.
    - The screen can no longer get stuck on the spinner.
  - The diagnostics log records the reason for a failure. It never records the photo, the colours or the name. Photos are still never saved.
- **One voice at a time.** Switching tabs stops the current line. A new line also stops anything still playing, so a clip and a TTS line can no longer overlap, and a line that was still being prepared is dropped.
- **Challenge: Mimi is now the same size as the child's doll,** standing side by side, with her name under her feet and her speech bubble above her. Before, she was a small card.
- **Bags no longer bring a second hand.**
  - The leftover finger, hand and white bits around Eva's hands were removed from every bag.
  - The hand-carried bags (potli, flower basket, kinchaku) keep a complete handle, which now meets her hand.
- **Shoes cover the feet.** All 21 shoes were cut again from the original generated pictures. Before, only the part the parser called "shoe" was kept, so toe caps and soles were lost and her toes showed through.
  - The whole shoe below its top edge is kept. White soles, toe caps and socks inside the outline count as shoe, while the background between the legs does not.
  - Bare skin stays Eva's own, so sandal toes still follow the skin-tone setting.
  - Shoes whose soles ended a little above her toes were moved down by up to 18 px.

## New

- **Young Woman** (about 20) is in the model picker marked "Soon". Her art is being made on the laptop:
  - Tonight's 02:00 run starts with her 8 base pictures.
  - After a picture is picked, her hair cap and starter wardrobe (teal kurti with trousers, floral maxi dress, white blouse, jeans, tan flats, gold juttis) follow on the next night.

## Known issues

- A few shoes (Kolhapuri, wellies) still show a tiny bit of toe at the very edge, and the original art of 4 older shoes leaves a short line at the ankle.
- Bag handles do not curl around the fingers: Eva's hand is drawn open.
- New models' own shoes and bags were not re-cut, only Eva's.
- Everything listed for 0.3.0 still applies, apart from what is fixed above.

## Checks

- `flutter analyze` finds no issues, and all 84 `flutter test` tests pass.
- Signer SHA-256 `c3104c58…a7415f5a`, the same as 0.2.0 and 0.3.0. No `INTERNET` permission.
- Emulator, release build:
  - Make me worked on 4 test photos (a portrait, a large photo with the face off centre, an EXIF-rotated photo, and a small face in a wide shot). These are copies of scikit-image's public sample portrait, not real family photos.
  - The Challenge shows the two dolls side by side.
  - Shoes and bags were tried on Eva.
- Screenshots, plus sheets of every bag and shoe on Eva: `art-src/review/smoke_0.3.1/`.
- The voice change was not checked by ear on the emulator.
