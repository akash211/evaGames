# Fashion Studio (app)

Flutter app for EvaGames Fashion Studio. See `../docs/PLAN.md` and `../docs/ARCHITECTURE.md`.

App v1 (Phase 0 + first Phase 1 pieces): first-launch onboarding (child's name, "Superstar" if skipped), a shell with
name badge (tap to rename), sound toggle and tab bar (Studio; Challenge and My Looks "coming soon"), and the studio:
the avatar drawn by one `CustomPainter` with breathing, blinking, a big smile on equip and a giggle every third item,
a sparkle burst, a painted-icon category rail (Dresses, Hairstyles, Hair colour, Skin tone live; Tops, Bottoms, Shoes,
Jewellery, Hair bits, Bags, Makeup, Stickers greyed "coming soon" with a sparkle badge), an item row that scrolls with
momentum on phones (the last tile peeks so children see there is more) and a grid on tablets and in landscape (side
panel), a 360° turnaround (swipe the doll or tap the round arrows; 8 views, dressing always happens in the front
view), and skin-tone (10) / hair-colour (6) pickers recoloured by `shaders/recolor.frag`
(CPU fallback). Equips get spoken lines ("Beautiful choice, {name}!") with an offline TTS voice, at most 1 in 3 equips
and 12 s apart, always shown in a speech bubble. Profile, sound and colours are JSON files in app-private storage.

- Assets: `uv run tools/assets/export_spike.sh` (from the repo root) exports the art from `art-src/items` and the
  base body, writes `assets/packs/core/pack.json`, and validates it.
- Checks: `flutter analyze`, `flutter test` (modesty in every view, turnaround view lookup + mirroring + snapping,
  every item in a category reachable (row and grid), every item in exactly one category, slot rules, recolour leaves innerwear untouched, face animator,
  voice pacing + phrase deny-list, name persistence, an off-screen render of every outfit).
  `flutter test test/render --dart-define=WRITE_COMPOSITES=<png>` writes a contact sheet.
- Release: bump `version:` in `pubspec.yaml`, then `flutter build apk --release` (universal APK for sideloading;
  add `--split-per-abi` for the per-ABI ones). Copy it to `releases/EvaGames-<version>.apk` with a notes file.
- Signing: `android/app/build.gradle.kts` reads `C:/dev/keystores/evagames-key.properties` (or the file named by
  `EVAGAMES_KEY_PROPERTIES`) and signs with `evagames-release.jks`; with no key file it falls back to debug keys.
  The key lives outside the repo and must be kept (back it up): every later version has to be signed with the same key
  to install over the previous one. Check with `apksigner verify --print-certs` (signer `CN=EvaGames`).

Privacy: the main manifest removes `INTERNET` and `ACCESS_NETWORK_STATE` (`tools:node="remove"`), so release builds
have no network access even if a plugin asks for it. Debug builds keep INTERNET for hot reload. `allowBackup` is off.

Phase 0 notes: innerwear is painted into the base body image (z 200), so it can never be removed. Hair is one
extracted image per style, split automatically at the shoulder line into `back` (behind the body) and `front`.

## 0.2 additions

- **Voice:** `engine/voice/`: `PhraseBank` (line ids `<event>_<nn>`), `VoicePacer` (~45% of equips, >= 8 s apart),
  `VoiceStyler` (pitch/rate per line, en-IN voices rotate), `ClipRouter` + `VoiceCoach` (bundled clips in
  `assets/audio/voice/<engine>/<name>/<line_id>.ogg`, random engine, never 3x the same in a row, TTS fallback for names
  without clips). Clips are rendered at build time: `tools/voicegen/modal_parler_bank.py` (Indic Parler on Modal),
  `tools/voice/render_lines.py` (ElevenLabs, quota-capped), then `tools/voice/compress_clips.py` (Opus 48 kbps + index).
  Add a name: put it in `tools/voice/names.txt`, run the two renderers and the compressor, then
  `uv run python tools/assets/sync_pubspec_assets.py` (Flutter needs every nested asset folder listed).
- **Content:** `tools/artgen/autopick.py` picks and cuts the generated fronts; `tools/assets/export_round2.py` exports
  them and rebuilds `assets/packs/core/pack.json`. Item layers are decoded lazily for the worn look (`ViewImageCache`).

## Diagnostics log

`lib/core/app_log.dart` writes `evagames-YYYY-MM-DD.log` (2 MB cap with a `.1` rollover; files older than 7 days are
deleted at start) to the app-specific external folder, falling back to app-private storage:

- On the phone: Files → Android → data → com.evagames.fashion_studio → files → logs
  (some newer Android versions hide Android/data in the phone's own Files app; it is visible over USB).
- On Windows over USB: This PC → (phone) → Internal storage → Android\data\com.evagames.fashion_studio\files\logs
- Or: `adb pull /storage/emulated/0/Android/data/com.evagames.fashion_studio/files/logs`

It records errors (Flutter, platform, isolate, zone and Kotlin uncaught exceptions), app start (version, device,
Android version), screens, equips and rotations, the voice engine used per line and any failures, asset load failures,
and a slow-frame summary (frames over 32 ms) every 60 s. It never records the child's name or anything typed ("name
set" only, and the name is redacted from every line). There is no log UI in the app and no network access.
