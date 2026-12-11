# EvaGames · Fashion Studio — Architecture

> Living document. Update when a module's contract changes. See [PLAN.md](PLAN.md) for phasing and [ASSET_MANIFEST.md](ASSET_MANIFEST.md) for asset data formats.

## 1. Overview

```
┌──────────────────────────────── Flutter app ────────────────────────────────┐
│  UI layer (screens, widgets)                                                 │
│    Onboarding · Shell(tab bar + name badge) · Studio · Makeup · PhotoShoot   │
│    Compete · MakeMe(photo→avatar) · GrownUps(settings) · AssetViewer(debug)  │
│                                                                              │
│  State layer (Riverpod providers / Notifiers)                                │
│    profileProvider · lookProvider · catalogProvider · audioProvider          │
│    competeProvider · fxProvider                                              │
│                                                                              │
│  Engine layer (pure Dart, unit-tested)                                       │
│    AvatarRenderer · SlotRules · RecolorShaders · FxSystem · IdleAnimator     │
│    VoiceCoach · AiStylist · StyleScorer · AvatarMapper                       │
│                                                                              │
│  Data layer                                                                  │
│    Catalog (bundled pack JSON) · LocalStore (JSON files, prefs) · ImageCache │
├──────────────────────────────────────────────────────────────────────────────┤
│  Platform channels (Kotlin)                                                  │
│    vision: MediaPipe Face Landmarker + Hair Segmenter (in-memory only)       │
│    gallery: MediaStore save                                                  │
└──────────────────────────────────────────────────────────────────────────────┘
          Android manifest: NO INTERNET permission in release builds
```

Code layout under `app/lib/`:
```
lib/
  main.dart, app.dart              bootstrap, theme, router
  core/                            theme tokens, sizes, sounds, constants
  data/                            catalog loader, local_store, image_cache
  engine/
    avatar/                        renderer, layer_stack, slot_rules, recolor
    fx/                            particle pool, effect library, shimmer shader host
    idle/                          blink, breathe, expression controller
    voice/                         voice_coach, phrase_bank
    compete/                       ai_stylist, style_scorer, themes
    makeme/                        avatar_mapper (pure mapping from vision features)
  features/
    onboarding/, shell/, studio/, makeup/, photoshoot/, compete/, makeme/, grownups/, debug/
  platform/                        vision_channel.dart, gallery_channel.dart
```

## 2. Navigation

Router: `go_router`.

```
/onboarding            (only if no profile exists)
/  (Shell)             persistent top bar: [name badge]  ...  [sound toggle] [grown-ups ⚙ (gated)]
   /studio             Tab 1 · Fashion Studio (default)
   /compete            Tab 2 · Style Challenge
   /looks              Tab 3 · My Looks (saved photos, in-app only)
   /<future-game>      new tabs added by registering a TabSpec
/studio/makeup         full-screen makeup sub-mode (close-up face)
/photoshoot            pushed from Studio "Done"
/makeme                photo → avatar flow (pushed from avatar picker, grown-up gated)
/grownups              settings (gated)
/debug/assets          Asset Viewer (debug builds only)
```

**Tab bar:** large icon tabs (≥ 64 dp tall, icon ≥ 32 dp, short label below). Defined as a list of `TabSpec { id, icon, label, route, isNew }` so new mini-games are added by appending one entry. On phones it is a bottom bar; on tablets in landscape it becomes a left rail.

**Grown-up gate:** press-and-hold a button for 3 seconds while a ring fills, then answer a simple "tap the number seven" style prompt using written numbers. It guards settings, photo-to-avatar and delete data. Renaming through the name badge is deliberately *not* gated, so it stays easy as requested.

## 3. State management

Riverpod with immutable state classes (`freezed` optional). Key providers:

| Provider | State | Persisted |
|----------|-------|-----------|
| `profileProvider` | `Profile { name, sayItLike?, createdAt }` | `profile.json` |
| `settingsProvider` | `{ voiceOn, sfxOn, musicOn, voiceRate, voicePitch }` | prefs |
| `catalogProvider` | Loaded `Catalog` (items, avatars, themes, backgrounds) | bundled, read-only |
| `lookProvider` | `Look` = current avatar + equipped items + makeup + expression | `current_look.json` (debounced 1 s) |
| `savedLooksProvider` | List of saved looks + their thumbnail file paths | `looks/` folder |
| `fxProvider` | Queue of effect requests → FxSystem | no |
| `voiceProvider` | VoiceCoach state (cooldowns, last phrase) | no |
| `competeProvider` | Round state machine | no |

`Look` model:
```dart
class Look {
  final AvatarSpec avatar;          // skinTone, faceId, eyeColor, hairId, hairColor, browColor
  final Map<Slot, ItemRef> equipped;// ItemRef = itemId + optional colorVariant
  final MakeupState makeup;         // per makeup channel: color, opacity, finish, styleId
  final List<StickerPlacement> stickers;
  // innerwear is intentionally NOT here: see §4.5
}
```

Undo: the studio keeps a bounded history (last 20 Looks) so a "whoops" button can undo.

## 4. Avatar rendering & layering system

### 4.1 One body template
All avatars share **one body template**: same pose, same proportions, same canvas. Template space is **1024 × 2048** (app resolution; masters are painted at 2048 × 4096). Every item is painted *in place* on that template, so alignment is guaranteed by construction rather than by runtime fitting.

### 4.2 Layers, parts and z-order
- An item has one or more **parts** (e.g. a dupatta has `back` and `front` parts; long hair has `back` and `front`).
- Each part is a trimmed image plus an `offset` (top-left in template space) and a `z` value from the z-band table in ASSET_MANIFEST §3.
- The renderer collects parts from: base body, face, innerwear, equipped items, hair, makeup tints and stickers, then **sorts by `z`** (stable sort, ties broken by slot order) and paints.
- Each part belongs to a **transform group**: `body` or `head`. The head group can tilt ±3° around the neck pivot anchor for giggle/react animations; body parts never move relative to each other. The neck overlap region is painted on the body layer so a tilt never shows a gap.

### 4.3 Renderer
`AvatarRenderer` is a single `CustomPainter`:
1. Applies the whole-avatar idle transform (breathing scale, sway).
2. For each sorted part: applies the group transform, picks a paint (plain, or gradient-map shader for recolourable parts), draws `drawImageRect` from the cached `ui.Image`.
3. Draws the blink overlay and mouth expression (face sub-layers).

The avatar is wrapped in a `RepaintBoundary`; the item carousels and FX overlays are separate boundaries so carousel scrolling never repaints the avatar.

Scaling: the template is fitted into the available area (contain); the same painter renders the studio, the photo shoot (larger) and compete (two avatars) at any size.

### 4.4 Recolouring (gradient maps)
Recolourable parts are painted as greyscale value + optional untinted detail overlay. A `FragmentProgram` shader maps luminance through a 256×1 gradient texture (e.g. `hair_auburn.png`). Used for skin, hair, brows, iris, and fabrics flagged `recolor: true`. Shaders are warmed during splash. Fallback if shaders are unavailable: pre-baked colour variants exported by the asset tool.

**As built (Phase 0, 2026-12-08):** layers are painted in colour (not greyscale), so the map keeps detail: for brightness Y, `src` = the layer's own painted colour at Y (a measured *source palette*), `dst` = the target palette at Y, and `out = dst * (1 + detail * (rgb / src - 1))` (skin detail 1, hair 0.5). This keeps shading, rosy cheeks and lip tint. Each recoloured layer has a **region map** of the same size: R = skin, G = hair (the base's hair cap), B = lashes and brows, which only darken (`rgb * min(1, luma(dst)/luma(src))`) so they stay darker than deep skin. Eye whites, iris, teeth, mouth inside and innerwear have zero weight. The shader (`shaders/recolor.frag`) renders each layer once per colour choice into an offscreen image (`avatarImagesProvider`); if it fails to load, `CpuRecolorer` runs the same maths (`recolorPixels`). `tools/assets/recolor.py` is the reference and makes the palettes and maps (`make_palettes.py`, `export_face.py`).

### 4.5 Modesty base layer (hard rule)
- Innerwear (camisole + shorts) is part of the **body**, not the wardrobe. It is drawn by the renderer in every code path, at the fixed z-band 210, directly above skin and below every clothing band.
- `Slot` has no innerwear value, so there is no API to unequip it.
- `test/safety/modesty_test.dart` renders every built-in avatar with an empty look and with every item, and asserts the innerwear part is present in the draw list. It also renders the photo shoot capture path and the compete path.
- Asset validator rejects any wardrobe part with `z` in 200–219 (body + innerwear band). Parts below 200 sit behind the body, never between skin and innerwear.

### 4.6 Slot rules
`SlotRules` resolves conflicts when equipping:
- `dress` (full-body) removes `top` and `bottom`; equipping `top` or `bottom` removes `dress`.
- Items can declare `requires` (e.g. kimono suggests an obi; auto-equip a default obi if none) and `hides` (e.g. a lehenga hides `shoes` mostly, so shoes draw only their visible toe part).
- `hairAccessory` items declare compatible hairstyle tags (e.g. a kanzashi needs an updo tag); incompatible combos are greyed out with a gentle wiggle, not an error.
- One item per slot, except stackable slots (`bangles`, `stickers` up to 6).

### 4.7 Makeup as tints, not stickers
Makeup must survive blinking and expression changes, so it is applied as **tinted masks** owned by the face:
- Each face provides mask images per region: `lid`, `lash_line`, `cheek`, `lip` for each eye state (open, half, closed) and each mouth expression.
- `MakeupState` stores colour + opacity + finish (matte, gloss, glitter) per region. The renderer tints the mask (`BlendMode.srcATop` over the face layer, multiply for shadow-type, screen/add for shimmer) and overlays a glitter texture for glitter finishes.
- Lashes and eyeliner styles are small painted layers per face + eye state.
- Face stickers/gems are free-placed sprites in the `head` group, snapped to allowed areas (cheeks, forehead, near eyes), at z 560.

### 4.8 360° turnaround: DECIDED 2026-12-07 — 8 painted views
Kids swipe the doll left/right to see her from all sides.

| Approach | How it works | Look | Art cost per item | Risk |
|----------|--------------|------|-------------------|------|
| **Turnaround views (recommended: 4 views)** | Every layer is painted in 4 views: front, 3/4 right, back, 3/4 left. Swiping steps through views with a quick spin transition (squash + motion blur + sparkle) that hides the jump between angles. Dressing and makeup happen in the front view; other views are for admiring, the photo shoot and the runway. | Same painted quality as now | ×4 images, ×4 cleanup | Keeping one outfit consistent across views. Asymmetric items (one-shoulder dupatta, kimono left-over-right wrap) cannot be mirrored and need every view drawn. |
| Turnaround, 8 views (every 45°) | Same, finer steps; feels close to a smooth spin | Same | ×8 | Double the cleanup of 4 views |
| Front + back only | A "twirl" button flips her around | Same | ×2 | Not really 360° |
| Real 3D | Rigged 3D doll, clothes as 3D meshes; likely a Unity engine switch | Toy-like 3D, hard to match the painted look; AI 3D generators give single static meshes, not separate, fitted, rigged clothes | Very high (3D modelling + rigging + cloth per item) | Breaks the art pipeline and the "no programmer art" bar on our budget |

**Decision:** 8 views every 45°: `f` (0°), `fr` (45°), `r` (90°), `br` (135°), `b` (180°), `bl` (225°), `l` (270°), `fl` (315°). Swipe distance maps to angle; the view snaps to the nearest 45° with a short spin blend. Symmetric items may mirror `fr`↔`fl`, `r`↔`l`, `br`↔`bl` (flag `mirrorable: true`); asymmetric items (one-shoulder dupatta, kimono/hanfu wraps, side bags) are drawn in all 8.

Turnaround data model: each part gets a `view` (one of the 8 ids above); the renderer draws the current view's parts; anchors and z-bands are defined per view (in the back view, hair.back is drawn **over** the body, so each view has its own z-order table). Generation uses Qwen-Image-Edit with the Apache-2.0 "multiple angles" LoRA to turn the dressed front image into the other views, then the same extract → cleanup → export flow. The art trial (Phase 0) must prove the views stay consistent before the wardrobe is scaled.

**As built (Phase 0, 2026-12-08):**
- Base views: `fr` and `r` made with the multiple-angles LoRA, `br` and `b` with plain Qwen edit (the LoRA does not turn past 90°), 4 seeds each (`tools/artgen/jobs/07_turnaround_base.json`). `tools/artgen/turnaround_views.py` scores every seed (and its mirror) against the front (colour histogram, rescale needed), scales each pick to the front's height with the feet on the same ground line, and writes `art-src/template/views/base_<v>.png`. The base is symmetric, so `fl`, `l`, `bl` are mirrors. Convention: in `fr`, `r`, `br` her face points to the viewer's right; the right arrow and a left-to-right swipe turn her that way.
- Item views: one multi-image Qwen edit per item and view (image 1 = that view's base, image 2 = the dressed front, "dress her in exactly the same outfit / hairstyle, seen from this angle"; `09_turnaround_items.json`). `tools/assets/export_views.py` cuts each seed out against its view's base (same parser + difference cut as the front), scores it against the item's front art (colour histogram, area vs the expected area for that view), exports the best seed and writes a review sheet with every candidate. Mirrorable items (all but the yukata, whose wrap is asymmetric) have `fr`, `r`, `br`, `b`; the app flips them for `fl`, `l`, `bl`.
- Storage: view images stay at the generator's resolution (736×1440 canvas) and are placed in template space like the front base, so they are about half the pixels of the front layers. In non-front views every hair part sits above the dress (z 602 > 322); there are no face sub-layers (no blink).
- App: `Catalog.baseFor(view)` / `ItemSpec.partsFor(view)` return the parts and a flip flag; `availableViews` is the set of views the whole look has art for and `resolveView` snaps a missing view to the nearest one (ties towards the front). `ViewImageCache` decodes and recolours a view's layers lazily (prefetched ~1 s after an equip) and keeps only the current look's views. The painter's `SpinBlend` crossfades old → new view over 0.24 s with a horizontal squash. A swipe of 56 dp is one 45° step; the round arrow buttons are 64 dp; eight dots under the feet show the view. Tapping an item or a colour first spins her back to the front.

### 4.10 Body types, models and bending (0.4, decided 2026-12-11)
Models no longer need their own copy of every item. The work is split into body types and models:
- **Body type**: a body with its own pose and proportions. `app/assets/packs/core/bodies.json` holds, per body, 9 joint lines (head top, chin, shoulders, chest, waist, hips, knees, ankles, soles), each with a left edge, right edge and centre, plus points (hands, eyes, face width). Lines are measured by `tools/assets/body_anchors.py` from the clothes parser's labels of the body's hair-cap picture; the bunny's are set by hand. There are 7 bodies in 3 families: child (`girl` = Eva, `girl6`, `girl11`, `boy7`), adult (`woman20`, `dad`) and `bunny`.
- **Model**: a body type plus a face, hairstyle, skin, eye colour and name. Adding a model costs a face and a few hairstyles, not a wardrobe.
- **Bending** (`lib/engine/avatar/body_warp.dart`): an item drawn for one body is drawn on another body of the **same family** as a triangle mesh. The mesh rows follow the joint lines and the columns follow the body edges and centre (`bendMesh`, drawn with `Canvas.drawVertices`). Families share a pose, so this works: Eva's dresses, tops, jeans and kimonos bend onto Little Sister, Big Sister and Little Brother (`tools/assets/bend_preview.py`). Items never bend across families. The adults and the bunny get native art.
- **Universal items** (crossbody bags, hats, glasses, necklaces, stickers) are placed with `placeAt`: they move to the target body's matching point (hand, eyes, neck) and scale by shoulder or face width.
- Each item is checked per body: if bending leaves the body's own underwear showing, the item gets an `under` fill part or is not offered on that body. A section is never left empty; see `docs/MATRIX_0.4.md`.
- Sections that do not suit a body get an equivalent instead of being hidden: face paint in place of makeup for Little Brother, Dad and the Bunny; accessories (cap, sunglasses, watch, bow tie) in place of jewellery; head pieces in place of hairstyles, and fur colours, for the Bunny.
- 360°: each body has base views fr, r, br and b (the other side is mirrored). Bent items reuse Eva's views, bent with the body's view anchors.

## 5. Animation systems

### 5.1 Idle life (`IdleAnimator`)
- **Blink:** random interval 2.5–6 s, occasionally a double-blink; 3 frames (open → half → closed → half → open) over ~160 ms (40 / 80 / 40 ms). As built: `FaceAnimator` (pure, tested); the half frame is the closed-lid sub-layer at 55% opacity.
- **Breathing:** whole avatar scaleY 1.000 ↔ 1.006, anchored at the feet, 3.4 s sine loop.
- **Sway:** ±0.6° rotation around the feet anchor, 7 s loop, phase-offset from breathing.
- **Reactions:** on equip → smile expression for 1.2 s and a little head tilt; after 3 items in a row → giggle (mouth frames + tiny bounce + optional giggle SFX); on idle 20 s → look around (iris offset). As built: big smile for 1.2 s on equip; every third equip within 6 s of the previous one → giggle (closed happy eyes + open smile + two soft hops). Head tilt, giggle SFX and look-around are not built yet (the head is not a separate layer).
All driven by one `Ticker`; values are passed to the painter, no widget rebuilds.

### 5.2 Apply effects (`FxSystem`)
When an item is equipped, `fxProvider` gets `FxRequest { kind, targetAnchor, itemBounds, slot }`. The effect is picked **randomly** from the slot's pool, never repeating the previous one twice in a row.

| Effect | Used for | Notes |
|--------|----------|------|
| Sparkle burst | any | 18–30 textured sparkle sprites radiate from the item centre, ease-out, fade, slight gravity |
| Shimmer wave | clothes | Shader sweeps a diagonal light band across the *item's own alpha* (so only the new clothes shine) |
| Ribbon swirl | clothes, hair | A painted ribbon sprite follows a spiral path around the body, trailing |
| Floating hearts / stars | any | 6–10 sprites float up with sine drift |
| Scale-bounce | accessories, shoes | The new part pops 0.92 → 1.04 → 1.0 (back-out curve); others stay still |
| Twirl | full outfits | Whole avatar does a quick 3D-ish flip using scaleX 1 → 0 → 1 with the item swapped at the midpoint |
| Brush / puff sweep | makeup | A painted brush or powder-puff sprite sweeps the region; the tint is revealed along the stroke via a mask progress uniform |

Effects are interruptible: tapping another item fast-forwards the running effect to its end state immediately, so input is never blocked. Particle sprites come from a pre-allocated pool (max 128 live particles).

### 5.3 Hero animations
Larger celebration moments (photo shoot entrance, runway walk, star scoring, onboarding mascot) can be authored in **Rive** if the art source can supply Rive files; otherwise they are built from the same sprite + curve system. Rive is optional, not a dependency of the core.

## 6. Voice & feedback (`VoiceCoach`)

- Engine: Android `TextToSpeech` via `flutter_tts`. At startup the app queries voices and prefers an installed **offline** English voice (`isNetworkConnectionRequired == false`). Since the app has no network permission, network voices could not work anyway.
- Phrase bank (`assets/packs/core/phrases.json`) keyed by event: `equip`, `makeup`, `outfit_complete`, `photo`, `compete_start`, `compete_win`, `compete_lose`, `idle_nudge`, `greeting`. Each phrase uses `{name}` (e.g. "Beautiful choice, {name}!").
- Pacing (as built: `VoicePacer`, unit-tested, v0.2): about 45% of equips get a line (random; the first equip of a session always speaks; a greeting counts as a line), at least 8 s apart, never over another phrase, always on milestones (first outfit, photo, compete result). Each line is **one utterance** with the name inside it; the spoken copy drops commas next to the name so there is no pause before it (the bubble keeps normal punctuation). Pitch 1.05–1.25 and rate 0.9–1.05× are drawn per line (`VoiceStyler`); all installed offline en-IN voices are used in turn (Indian names sound right), else the single best offline English voice. 46 equip lines + 5 greetings, the name first in some and last in others; no line repeats within the last third of the list. Every spoken line also shows a **speech bubble** near the avatar's head for 2.5 s, so it works with voice off.
- `sayItLike` lets a grown-up set a phonetic spelling used only for speech.
- Mute: a large speaker toggle in the top bar mutes voice (and stops a line in progress); bubbles still show. Grown-up settings split voice / sound effects / music (later). Android 11+ needs the `TTS_SERVICE` `<queries>` entry in the manifest to see the engine.
- Tone: rate ~0.95, pitch ~1.1; no negative words in the phrase bank (validated by a test with a deny-list).

## 7. Photo shoot & capture
- "Done" → transition: curtain/sparkle wipe into the photo stage.
- Stage = background layer + avatar (large, centred, pose via expression) + frame overlay + optional floor shadow. UI controls sit *outside* the capture `RepaintBoundary`.
- Capture: `RenderRepaintBoundary.toImage(pixelRatio)` sized to produce 1080×1920 → PNG bytes → Kotlin `gallery` channel → `MediaStore.Images` in `Pictures/EvaGames/`.
  - API 29+: no permission needed.
  - API 24–28: requests `WRITE_EXTERNAL_STORAGE` (declared with `maxSdkVersion="28"`) the first time, with a grown-up gate.
- Shutter: white flash 120 ms + sparkle ring + shutter SFX; the saved photo then "drops" into a little polaroid that flies to the My Looks tab.
- A copy (thumbnail + Look JSON) is also kept in app-private storage for the in-app album.

## 8. Compete mode

State machine (`competeProvider`):
```
pickTheme → intro (both models appear on the runway, theme card) → styling → reveal → scoring → celebrate → (again | back)
```
- **Themes**: `themes.json` (Royal Party, Festival Glam, Cultural Runway, Sunny Day, …), each with weighted tags, preferred colours, and suggested collections.
- **AI stylist** (`AiStylist`): builds a look by choosing, per slot, an item weighted by tag overlap with the theme, colour harmony with items already chosen, and randomness. Difficulty is tuned so the AI's score lands slightly *below* a typical engaged child's look most of the time.
- **Side by side**: on tablets / landscape both avatars are shown at once and the AI's model gets an item every ~6–8 s with its own effects. On phones the AI model is a picture-in-picture card that pops up with a "Mimi picked a crown!" bubble each time.
- **No timers** that pressure young children; the child taps "Ready!" when done (the AI finishes its look at the same moment).
- **Scoring** (`StyleScorer`): categories Outfit Style (colour harmony + completeness), Makeup Glow (makeup channels used, harmony with outfit), Theme Match (tag overlap). Each category shows 3–5 animated stars (never below 3 for the child), Total as a big sparkly number. Ties and AI wins always end with a name-based celebration ("{name}, your look is so creative! Let's play again!"). Confetti for everyone.

## 9. Photo-to-avatar ("Make me!"): removed in 0.3.3 (Akash, 2026-12-11)

Flow: grown-up gate → choose photo (system Photo Picker) or take one (system camera intent) → analysing animation → result → "Is this you?" tweak screen → save as a custom avatar.

Pipeline (all on device, in memory):
1. Bitmap decoded at ≤ 1024 px in Kotlin. Never written to disk, never cached; the Uri is released after decoding.
2. **MediaPipe Face Landmarker** → 478 landmarks. If no face or more than one face: friendly retry message.
3. **Skin tone:** sample cheek and forehead patches (landmark-defined), convert to CIELAB, white-balance using the image's grey-world estimate, then pick the nearest of the template's 10 skin tones.
4. **Eye colour:** sample iris pixels from iris landmarks → nearest of 6 eye colours (brown, dark brown, hazel, green, blue, grey).
5. **Hair:** MediaPipe Image Segmenter (hair model) → hair mask → median colour → nearest of 12 hair colours; mask extent relative to the face box → length class (short / shoulder / long); edge roughness → texture hint (straight / wavy / curly); presence of fringe over the forehead → bangs flag. Mapped to the closest hairstyle.
6. **Face vibe:** face width/height ratio and eye spacing → nearest of the template face variants.
7. Result is an `AvatarSpec` (a handful of enum choices). The bitmap and all intermediate buffers are released; only the `AvatarSpec` is stored.
8. The child (or grown-up) can change any choice on the tweak screen before saving.

Being candid: this produces a cute doll that shares the child's colouring and hair, not a likeness. The UI calls it "inspired by you".

## 10. Local storage

All in app-private storage (`getApplicationDocumentsDirectory`), nothing on external storage except photos the child chooses to save:
```
profile.json            name, sayItLike (as built: {version, name, createdAt})
settings.json           soundOn (as built; prefs later)
avatar.json             chosen skin tone + hair colour palette ids
current_look.json       autosaved look
avatars/custom_*.json   AvatarSpec from Make Me
looks/<id>.json + .webp saved looks (thumbnail 512 px)
```
Settings in `shared_preferences`. A grown-up "Delete all data" action wipes these. Schema has a `version` field; migrations run at startup. Android auto-backup is **disabled** (`android:allowBackup="false"`) so nothing goes to cloud backup.

## 11. Content packs & weekly updates
- The catalog is a set of pack JSON files (`assets/packs/<pack>/pack.json`) listing items, avatars, themes, backgrounds and phrases, following ASSET_MANIFEST.
- A weekly update = new pack (art + JSON) + version bump; code changes only when a new feature is needed. Items from a pack newer than the last-seen version get a "New!" badge.
- The asset tool validates every pack in CI-style checks before a build (`tools/assets/validate.py`), and `flutter test` loads every pack.

## 12. Privacy & safety summary
- Release manifest: no `INTERNET`, no `ACCESS_NETWORK_STATE`, no location, no contacts, no microphone; `CAMERA` is not declared (camera via system intent); storage write only on API ≤ 28.
- No analytics, crash reporting or ads SDKs. A build check fails if a dependency adds a network permission to the merged manifest.
- `allowBackup=false`.
- No outbound links or share intents.
- Photos for Make Me: in-memory only (see §9).

## 13. Testing
- Unit: slot rules, z-sort, modesty invariant, recolour palette mapping, AvatarMapper nearest-match, StyleScorer bounds (child never below 3 stars), phrase-bank deny-list.
- Golden tests: render each built-in avatar + sample looks to PNG and compare (catches misalignment regressions).
- Pack validation tests: every manifest entry resolves to a file, offsets inside template, z in allowed band.
- Manual: Asset Viewer review, performance check in profile mode on the reference phone.
