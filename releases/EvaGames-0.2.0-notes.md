# Eva Fashion Studio 0.2.0

**File:** `EvaGames-0.2.0-arm64.apk` (38.8 MB, for modern 64-bit Android phones, Android 7.0+).
It installs over 0.1.0 and keeps the child's name and settings, because both are signed with the same key.

The app has no internet permission, no ads, no tracking and no accounts. Everything stays on the phone.

## What's new

- **Wardrobe: 93 items (up from 6).** Every category is now live except Bags.
  - 33 dresses: Indian, Pakistani, Western party and ballgowns, Chinese, Japanese, fairy, mermaid, rainbow, winter coat.
  - 13 hairstyles. Hair colours recolour all of them.
  - 6 tops, 6 bottoms and 7 pairs of shoes.
  - Jewellery: 3 earrings, 3 necklaces and 2 bangle sets.
  - 8 hair accessories: tiaras, bows, kanzashi, daisy pins, flower crown, maang tikka.
  - Makeup: 3 eyelid colours, 2 blushes and 3 lip colours.
  - 4 face stickers, including a bindi.
- **A voice that sounds human.** The coach now plays recorded clips with the child's name in the line. Each clip comes from one of two voices, chosen at random:
  - an Indian-accented voice (Indic Parler);
  - a bright American voice (ElevenLabs "Jessica").

  The same voice is never used 3 times in a row. Names with clips: Eva, Mishika, Tashi, Aanya, Mishi, Trisha, Toto, Twesha, Dhwiti. Any other name uses the phone's own voice, with randomly varied pitch and speed and the name spoken inside the sentence (no pause before it).
- **Calmer talking.** The coach speaks on about 45% of dress-ups, at least 8 seconds apart. The first dress-up always gets a line.
- **Faster wardrobe.** Item art loads on demand, so scrolling a long list stays smooth.
- **New app icon and start screen.** The icon shows Eva in her red polka-dot party dress with sparkles, on a soft pink-lilac background. It works with round, squircle and square launcher masks, and with Android 13+ themed icons. The start screen now shows the same pastel background with her picture, instead of a plain white screen.
- **Diagnostics log** (no screen for it; see below).

## Known issues

- **No turning while she wears a new item.** The 87 new items are drawn from the front only, and she only turns to views that every item she's wearing has. So while any new item is on, the rotate arrows are hidden. Makeup, stickers and earrings don't block turning: they just hide in the other views. Turnaround art for the new hairstyles and dresses is queued for the laptop's overnight runs.
- **Bags are still "coming soon".** Every bag the generator drew also changed her arm pose, so none were usable.
- **Small thumbnails.** For shoes, earrings and bangles the item is small and the tile looks mostly empty.
- **Some voice lines have no ElevenLabs clip.** Lines 30–46 use only the Indian voice: the free ElevenLabs quota ran out.
- **3 voice clips left out.** "Toto" (2 lines) and "Dhwiti" (1 line) failed the automatic check, so those lines use the other voice.
- **Straight bangs.** The fringe edge is a little rough.
- **Carried over from 0.1.** Tab-bar icons are still stock icons, and Challenge and My Looks are still marked "Soon".
- **App icon rebuilt from existing art.** The icon is made from a picture she already wears in the game, not newly drawn, so the edge of her hair has a faint light outline when viewed large.

## Diagnostics log (for bug reports)

The app quietly writes a log on the phone. There's no screen for it, and it never records the child's name or anything typed.

- **Location:** `Android/data/com.evagames.fashion_studio/files/logs/evagames-YYYY-MM-DD.log`, one file per day.
- **Size and age:** each file is capped at 2 MB (with one `.1` overflow file), and files older than 7 days are deleted automatically.
- **Contents:** crashes and errors, start-up info (app version, phone model, Android version), screens opened, items put on, turns, voice choices and failures, missing art, and slow-frame counts.

**To get it after a problem:**
1. Connect the phone to the laptop with a USB cable. On the phone, choose **File transfer**.
2. On Windows, open **This PC → (phone) → Internal storage → Android → data → com.evagames.fashion_studio → files → logs**.
3. Copy that day's file.

Or with adb: `adb pull /storage/emulated/0/Android/data/com.evagames.fashion_studio/files/logs`

Newer Android versions often hide `Android/data` in the phone's own Files app, so the USB route is the reliable one.

## How to install

1. Copy `EvaGames-0.2.0-arm64.apk` to the phone (USB cable, Google Drive or Nearby Share).
2. Open it from the phone's Files or Downloads app and tap **Install** (or **Update**).
3. If Play Protect says the app is unrecognised, tap **More details → Install anyway**. It's unrecognised only because it isn't on the Play Store.
