# Art generation (Phase 0 art trial)

Pipeline: generate on Modal → pick → extract item → clean up → export → validate → review in Asset Viewer.

1. **Template candidates**  `uv run modal run tools/artgen/modal_gen.py --jobs tools/artgen/jobs/01_template.json`
   Output: `art-src/gen/01_template/`. Pick the best one, save it as `art-src/template/template_v1.png`.
2. **Items on the template**  `uv run modal run tools/artgen/modal_gen.py --jobs tools/artgen/jobs/02_spike_items.json`
   (`--only in_dress_lehenga_peacock` runs a single job). Finished images are skipped on re-runs.
3. **Extract**  `uv run tools/artgen/extract_item.py --template art-src/template/template_v1.png --dressed <chosen.png> --out art-src/items/<id>/main.png`
   Needs `uv sync --group seg`. Use `--kind clothes` (default) or `--kind hair` (segmentation-guided). Clothes mode drops
   bare feet, the floor shadow (`--floor-cut`, fraction of figure height; use 0.02 for ankle-length skirts) and fills pin-holes.
   Check: `uv run tools/artgen/compose_check.py --template <tpl> --hair-base art-src/gen/04_spike_fixes/base_haircap_s6.png --clothes <items...> --hair <items...> --out art-src/review/<name>.jpg`
4. **Clean up** in Krita/Photoshop if needed (edges, hands, hair strands). Check against docs/ART_DIRECTION.md §10.
5. **Export**  `uv run tools/assets/export_item.py --app app --id <id> --part main=art-src/items/<id>/main.png`
   and paste the printed entry into the pack JSON.
6. **Validate**  `uv run tools/assets/validate.py --app app`

Costs: H100 on Modal ≈ $0.0012/s. One image ≈ 20–30 s, so ~$0.03 each; the first run also downloads the
model weights (~once, cached in the `evagames-hf-cache` volume). The art trial should be ~$10–20.
Python deps are managed with uv (`pyproject.toml` + `uv.lock` at the repo root). `uv sync` installs them; `uv run ...` always uses the locked environment.

**If runs die with `StreamTerminatedError: Connection lost`** (long calls dropped by the network), run the job loop in the cloud instead:
1. Once: `uv run modal run --detach tools/artgen/modal_prefetch.py` caches the model weights (CPU only, cheap).
2. `uv run modal run --detach tools/artgen/modal_gen.py --jobs tools/artgen/jobs/02_spike_items.json --remote`
   (safe to close the terminal; images go to the `evagames-artgen-out` volume).
3. Fetch: `uv run modal volume get evagames-artgen-out 02_spike_items art-src/gen/ --force`
Contact sheet for review: `uv run python tools/artgen/contact_sheet.py art-src/gen/<job> art-src/review/<job>_sheet.jpg`

**Face states and colours (2026-12-08):** `jobs/06_face_states.json` edits the base into blink/giggle/big-smile states
(sheet: `art-src/review/06_face_states_sheet.jpg`). `tools/assets/export_spike.sh` then runs `make_palettes.py`
(region map, 10 skin + 6 hair palettes, review `art-src/review/skin_tones.png`) and `export_face.py` (eye/mouth
sub-layers, review `art-src/review/face_layers.png`).

**360° turnaround and painted icons (2026-12-08):**
1. `jobs/07_turnaround_base.json`: fr and r of the base with the multiple-angles LoRA (`mode: angle`), br and b with plain
   edit. Then `uv run tools/artgen/turnaround_views.py --front art-src/template/base_haircap_v1.png --cand fr=<png>[:flip] ...`
   scores every seed (and its mirror) against the front, normalises the best one (same height, feet on the same line) and
   writes `art-src/template/views/base_<view>.png` plus mirrors for fl, l, bl (sheet: `art-src/review/turnaround_base.png`).
   Convention: in fr, r, br her face points to the viewer's right.
2. `jobs/09_turnaround_items.json`: two-image edits (image 1 = the view's base, image 2 = the dressed front). Mirrorable
   items get fr, r, br, b; the yukata gets all 7. `uv run tools/assets/export_views.py --app app [--pick id:view=seed]`
   cuts out every seed (`extract_item.extract`), picks the most consistent with the front and writes
   `art-src/review/09_turnaround_items_picks.jpg` (every candidate, pick outlined) for the visual check.
3. `jobs/08_ui_icons.json`: painted category icons (T2I, 768 px); `tools/assets/export_icons.py` cuts them out
   (sheet: `art-src/review/ui_icons.png`).
Measured speed on H100: angle/edit with one image ~50 s, two-image edits ~70–80 s, 768 px icons ~10 s.
