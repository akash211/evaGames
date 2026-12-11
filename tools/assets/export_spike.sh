#!/usr/bin/env bash
# Phase 0: export the spike items + base body into app/assets and build packs/core/pack.json.
set -e
cd "$(dirname "$0")/../.."
I=art-src/items; E=art-src/export/core; mkdir -p "$E"
# hair below the shoulder line (camisole strap top, template y 761) is drawn behind the body
SPLIT=761
x(){ uv run tools/assets/export_item.py --app app --out-json "$E/$1.json" --id "$@" > /dev/null; }
x we_dress_ballgown_rose --part main=$I/we_dress_ballgown_rose/main.png --z 322 --name "Rose Ballgown" --tags western,princess,party,sparkle
x jp_dress_yukata_goldfish --part main=$I/jp_dress_yukata_goldfish/main.png --z 322 --name "Goldfish Yukata" --tags japanese,cultural,summer
x in_dress_lehenga_peacock --part main=$I/in_dress_lehenga_peacock/main.png --z 322 --name "Peacock Lehenga" --tags indian,cultural,festive,royal
x hair_bob_wavy --part main=$I/hair_bob_wavy/main.png --split-y $SPLIT --name "Wavy Bob" --tags short,wavy,bangs
x hair_puffs_curly --part main=$I/hair_puffs_curly/main.png --split-y $SPLIT --name "Curly Puffs" --tags updo,curly
x hair_long_wavy --part main=$I/hair_long_wavy/main.png --split-y $SPLIT --name "Long Waves" --tags long,wavy
uv run tools/assets/export_base.py --app app --image art-src/template/base_haircap_v1.png --out-json "$E/_base.json" > /dev/null
# skin/hair region map + gradient-map palettes (also writes art-src/review/skin_tones.png)
SEG=art-src/template/base_haircap_v1.seg.png
uv run tools/assets/make_palettes.py --app app --labels $SEG
# living face: eye + mouth sub-layers cut from the 06_face_states edits (picked seeds)
G=art-src/gen/06_face_states
uv run tools/assets/export_face.py --app app --labels $SEG \
  --state eyes:closed=$G/face_eyes_closed_s1.png --state eyes:giggle=$G/face_giggle_s3.png \
  --state mouth:giggle=$G/face_giggle_s3.png --state mouth:bigsmile=$G/face_bigsmile_s3.png
# 360 turnaround (ARCHITECTURE 4.8): base views (picked by tools/artgen/turnaround_views.py) + item views from
# 09_turnaround_items, auto-picked by consistency with the front (review art-src/review/09_turnaround_items_picks.jpg)
# picks checked by eye (the drift check over-rejects back views, where the legs are redrawn a little)
G11=art-src/gen/11_turnaround_items_v2
# the bob's fr and r come from yukata edits that also drew the bob (the hair edits for those views turned her to the front)
VIEW_PICKS="--pick we_dress_ballgown_rose:b=101 --pick jp_dress_yukata_goldfish:fr=101 --pick jp_dress_yukata_goldfish:b=101 --pick jp_dress_yukata_goldfish:fl=101 --pick in_dress_lehenga_peacock:b=101 --pick hair_bob_wavy:br=101 --pick hair_long_wavy:b=101 --extra hair_bob_wavy:fr=$G11/jp_dress_yukata_goldfish__fr_s2.png --extra hair_bob_wavy:r=$G11/jp_dress_yukata_goldfish__r_s2.png --pick hair_bob_wavy:fr=1102 --pick hair_bob_wavy:r=1102"
uv run tools/assets/export_views.py --app app $VIEW_PICKS
# painted category icons for the studio rail
G8=art-src/gen/08_ui_icons
uv run tools/assets/export_icons.py --app app cat_dresses=$G8/icon_dresses_s1.png cat_hairstyles=$G8/icon_hairstyles_s2.png \
  cat_haircolour=$G8/icon_haircolour_s2.png cat_skintone=$G8/icon_skintone_s2.png cat_tops=$G8/icon_tops_s2.png \
  cat_bottoms=$G8/icon_bottoms_s1.png cat_shoes=$G8/icon_shoes_s1.png cat_jewellery=$G8/icon_jewellery_s1.png \
  cat_hairacc=$G8/icon_hairacc_s1.png cat_bags=$G8/icon_bags_s2.png cat_makeup=$G8/icon_makeup_s1.png \
  cat_stickers=$G8/icon_stickers_s2.png
uv run tools/assets/build_pack.py --app app --pack core --version 0.3.0 --base "$E/_base.json" \
  --face "$E/_face.json" --palettes "$E/_palettes.json" --views "$E/_views.json" \
  "$E/hair_bob_wavy.json" "$E/hair_puffs_curly.json" "$E/hair_long_wavy.json" \
  "$E/we_dress_ballgown_rose.json" "$E/jp_dress_yukata_goldfish.json" "$E/in_dress_lehenga_peacock.json"
uv run tools/assets/validate.py --app app
