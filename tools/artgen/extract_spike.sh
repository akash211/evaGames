#!/usr/bin/env bash
# Re-extract the Phase 0 spike items (clothes + hair) with the picks recorded in docs/PLAN.md.
set -e
cd "$(dirname "$0")/../.."
T=art-src/template/template_v1.png; G2=art-src/gen/02_spike_items; G4=art-src/gen/04_spike_fixes; I=art-src/items
ex(){ uv run tools/artgen/extract_item.py --kind "$1" --template $T --dressed "$2" --out "$I/$3/main.png" "${@:4}" 2>&1 | grep -E "saved|aligned|Error|WARNING|Traceback|line [0-9]" || true; }
ex clothes $G2/we_dress_ballgown_rose_s3.png we_dress_ballgown_rose
ex clothes $G2/jp_dress_yukata_goldfish_s4.png jp_dress_yukata_goldfish
ex clothes $G4/in_dress_lehenga_peacock_v2_s3.png in_dress_lehenga_peacock --floor-cut 0.02
if [ "$1" != "--clothes-only" ]; then
  ex hair $G2/hair_puffs_curly_s1.png hair_puffs_curly
  ex hair $G2/hair_long_wavy_s2.png hair_long_wavy
  ex hair $T hair_bob_wavy
fi
