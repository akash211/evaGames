# EvaGames · Fashion Studio — Art Direction

> Living style guide. Every asset, screen and animation is checked against this document. The reference app sets the *quality bar* (vibrancy, charm, polish) only; we do not copy its characters, art, layouts or look.

## 1. The feeling we want
**"A storybook fashion doll come to life."** Soft, glowing, cheerful, a little magical. A 5-year-old should gasp at the dresses; a parent should think it looks lovely and gentle, never grown-up or glamour-model.

Three words: **Charming · Luminous · Crafted**.

## 2. Style pillars
1. **Soft painted 2D.** Clean, slightly tapered lineart in a darker tone of the fill colour (never pure black), soft cel shading with gentle gradients, and painted highlights. Not flat vector, not 3D render, not anime-sharp.
2. **Rich detail where kids look.** Faces, hair, sleeves, hems and jewellery get the most detail: embroidery, lace edges, sequin sparkles, printed motifs, fabric folds. Large flat areas get subtle texture (silk sheen, cotton weave, velvet falloff).
3. **Light from the upper left.** Key light from upper-left, soft warm rim light on the right edge, gentle ambient occlusion where layers meet (under collar, under hair, under sash).
4. **Gentle and age-appropriate.** Child proportions, modest cuts, playful makeup. No adult fashion poses, no high heels over ~2 cm, no body-shaping garments, **no bare midriff** (cholis and crop tops meet the skirt or sit over a lining). Wherever an outfit leaves a gap, the innerwear shows, never skin: the extractor drops skin pixels from items.

## 3. Character proportions (the body template)
- **Head-to-body ratio:** ~1 : 3.6 (big head, chibi-leaning but not chibi). Total height in template = 1840 px of the 2048 px canvas (top margin for tiaras, bottom for shoes and shadow).
- **Pose:** standing, front-facing with a slight 3/4 turn of the hips (~10°), weight on one leg, arms relaxed slightly away from the body so sleeves read clearly; one hand at hip height able to hold a bag or fan (see hand overlay in ASSET_MANIFEST).
- **Head:** rounded face, soft chin, small nose (two-tone dot/curve), small mouth.
- **Eyes:** large, ~22% of face width each, set at the vertical middle of the head; big iris with a gradient (darker top), two catchlights (one large upper-left, one small lower-right), upper lash line thick and soft, lower lashes minimal.
- **Cheeks:** permanent soft rosy blush (makeup blush adds on top).
- **Hands/feet:** simplified but well drawn, four visible fingers, rounded.
- **One template, all avatars.** Diversity comes from skin tone, face variant (eye shape, brows, nose, face width within the same outline tolerance), eye colour, hair texture and colour, and expression, never from changing the silhouette.

## 4. Colour

### 4.1 UI palette (pastel + jewel)
| Role | Name | Hex |
|------|------|-----|
| Background base | Cloud Cream | `#FFF7F2` |
| Background tint | Blush Mist | `#FCE4EC` |
| Panel | Lilac Milk | `#F3E8FF` |
| Primary action | Ruby Pink | `#E8457A` |
| Primary action (pressed) | Deep Ruby | `#C2275C` |
| Secondary action | Sapphire | `#4361EE` |
| Accent / reward | Topaz Gold | `#F9B934` |
| Success | Emerald | `#2BB673` |
| Accent | Amethyst | `#9B5DE5` |
| Accent | Aqua Gem | `#34C6CF` |
| Text (minimal) | Plum Ink | `#3D2350` |

UI elements: rounded (radius 20–28 dp), soft drop shadows tinted with the panel colour (never grey), gentle inner highlight on buttons ("candy" look), category icons as small painted illustrations (same style as the game art, not system icons).

### 4.2 Skin tones (10, gradient maps)
Named in data as `skin_01` … `skin_10`, from very fair to deep. Each is a 3–5 stop gradient (shadow, mid, light, highlight) with warm undertones in shadows (never grey/green), plus a cheek blush tint per tone. Masters stored in `art-src/palettes/skin.ase`.

Reference base mids: `#FBE3D6`, `#F6D2BD`, `#EFC1A3`, `#E3AE8A`, `#D29A74`, `#BC8160`, `#A16A4C`, `#86543B`, `#6B412E`, `#4F2F22`.

### 4.3 Hair colours (12)
Black, soft black, dark brown, chestnut, auburn, copper, honey blonde, platinum blonde, plus fun colours: rose pink, lavender, mint, sky blue. Each gradient includes a light highlight stop for the painted shine band.

### 4.4 Eye colours (6)
Dark brown, brown, hazel, green, blue, grey. Iris gradient dark at top, lighter ring near the bottom.

### 4.5 Fabric palettes per collection
- **Indian:** marigold, ruby, rani pink, peacock blue, emerald, mango; gold zari trims.
- **Pakistani:** jade, ivory, dusty rose, maroon, teal; silver and gold gota/dabka work; pearls.
- **Western:** princess pastels (blush, baby blue, lilac, mint), party jewels (fuchsia, cobalt), denim blues, soft neutrals.
- **Chinese:** cinnabar red, jade green, peony pink, imperial gold, ink navy; silk sheen.
- **Japanese:** sakura pink, indigo, vermilion, wisteria purple, matcha green, cream; woven obi patterns.

## 5. Rendering rules per material
| Material | Rule |
|----------|------|
| Silk / satin | Long soft highlight band following the fold, cool reflected light in shadow |
| Cotton | Matte, subtle weave texture at 10–15% opacity |
| Velvet | Light edges, darker centres (inverse falloff) |
| Lace | Painted scallop edge with see-through holes showing the layer beneath |
| Tulle / chiffon | Semi-transparent (60–75% alpha) layered, with soft edges; dupattas use this |
| Embroidery / zari | Small raised strokes with 1–2 px highlight dots; gold = warm yellow highlight, orange shadow |
| Sequins / shimmer | Dot clusters + an `fx_glint` sprite allowed to twinkle at runtime |
| Denim | Indigo with lighter worn areas and visible stitching |
| Metal jewellery | Strong specular highlight, warm reflected colour, tiny gem facets |
| Hair | Clumped strands, 2-level highlights (broad sheen + thin sparkle strands), flyaway wisps at edges, soft shadow cast on the forehead/neck |

## 6. Faces & expressions
Each face variant ships these expressions (mouth + brows + eye shape states): **neutral smile** (default), **big smile**, **giggle** (eyes curved closed), **wow** (small O mouth, raised brows), **proud** (closed-eye smile). Plus blink frames for each open-eye expression. No sad, angry or crying expressions anywhere in the game.

Makeup appearance (kid-friendly): eyeshadow is soft and sheer on the lid, liner is a gentle wing at most, lashes are fluffy not dramatic, blush is round and rosy, lips are tinted/glossy candy colours, glitter is fine sparkle, stickers are cute shapes (hearts, stars, flowers, butterflies, little gems).

## 7. Cultural collections: detail guide
Research each item with real references before painting. Keep children's versions of each garment (shorter trains, simpler drapes, comfortable proportions). Use decorative motifs, not religious symbols, as ornament.

### Indian
- **Lehenga choli:** flared ankle-length skirt (kali panels visible), short choli with elbow or short sleeves, waistband with zari border; dupatta draped over one shoulder or both arms. Motifs: paisley (buta), lotus, peacock, mirror work (round mirrors with thread surround).
- **Anarkali:** fitted bodice, many-panelled floor-length flare, churidar leggings visible at ankles.
- **Festive salwar kameez:** knee-length kameez with side slits, salwar or churidar, dupatta.
- **Jewellery & accents:** stacked glass/metal bangles (layer per wrist), jhumka bell earrings, maang tikka, small decorative bindi (gem/dot shapes) offered as a face-gem sticker, mehndi-style hand pattern sticker (optional, simple floral).
- **Shoes:** juttis/mojaris with embroidery.

### Pakistani
- **Sharara:** wide-legged pants flaring from the knee, with gota at the knee seam; short or knee-length kurti.
- **Gharara:** pants fitted to the knee, then a gathered flare (distinct from sharara); characteristic knee band.
- **Shalwar kameez:** long kameez, wide gathered shalwar.
- **Dupatta:** large, ornate borders (gota, tilla, mirror), sheer chiffon.
- **Jewellery:** jhoomar/passa (side head ornament), tikka, chandbali earrings, pearl strands. Shoes: khussas.

### Western
- **Princess ballgown:** fitted bodice, puff or cap sleeves, full layered skirt, sparkles, bows; age-appropriate necklines.
- **Party dresses:** tutu skirts, tiered frills, sequin tops with tulle skirts.
- **Casual:** tees with cute prints, cardigans, denim jacket, skirts, jeans, leggings. Shoes: sneakers with colour accents, Mary-Janes, ankle boots, sparkly ballet flats.

### Chinese
- **Qipao (cheongsam):** mandarin collar, frog (pankou) buttons, side closure curve, knee or calf length for kids, silk brocade with peony/plum blossom/cloud motifs.
- **Hanfu:** cross-collar (jiaoling youren: the wearer's **left panel over the right**, forming a "y" shape from the viewer's side; never the reverse), wide flowing sleeves, high-waisted ruqun skirt, waist sash with ribbon ties.
- **Accessories:** silk flower hairpins, buyao dangling hairpins, round silk fans and folding fans. Shoes: embroidered flat slippers.

### Japanese
- **Kimono / yukata:** always wrapped **left over right** (the wearer's left side on top; the reverse is used for funerals, so it must never be drawn that way). Yukata is lighter cotton with bold summer prints (goldfish, fireworks, morning glories); kimono silk with seasonal motifs (cherry blossom, plum, cranes).
- **Obi:** wide sash with a bow at the back; for kids, a soft heko-obi bow or a bunko bow visible at the side silhouette.
- **Kanzashi:** tsumami flower hairpieces with dangling petals, worn with updo hairstyles.
- **Footwear:** geta (wooden, two teeth) and zori (flat), with tabi socks or bare feet for yukata.

Accuracy checks (enforced in review): kimono and hanfu wrap direction, sharara vs gharara silhouette, appropriate jewellery per collection, no mixing of sacred symbols into patterns.

## 8. Animation curves & timing
| Use | Duration | Curve |
|-----|----------|-------|
| Button press | 90 ms down / 160 ms up | `easeOut` / `elasticOut(0.8)` small overshoot |
| Item card select | 220 ms | `easeOutBack` (scale 1 → 1.08 → 1) |
| Item equip pop | 420 ms | `easeOutBack`, overshoot ~1.04 |
| Sparkle burst | 700 ms | particles `easeOutCubic` outward, alpha `easeInQuad` out |
| Shimmer wave | 650 ms | linear sweep, band softness 18% |
| Ribbon swirl | 900 ms | `easeInOutSine` along spiral |
| Hearts/stars float | 1200 ms | linear rise + sine drift (1.5 cycles), fade last 30% |
| Twirl | 520 ms | scaleX via `easeInOutCubic`, swap at 50% |
| Makeup brush sweep | 600 ms | `easeInOutQuad`, tint reveal follows brush |
| Blink | 160 ms | stepped frames 40/40/40/40 ms |
| Breathing | 3400 ms loop | sine |
| Screen transitions | 350–450 ms | `easeInOutCubic`; sparkle-wipe for celebrations |
| Star scoring | 250 ms per star, 120 ms stagger | `elasticOut`, chime pitch rises per star |

Motion should feel **bouncy and soft**, never snappy-mechanical or shaky. Never flash more than 3 times per second.

## 9. Kid UI rules
- Touch targets: **minimum 56 dp** for anything a child taps (48 dp only for grown-up-area controls). Item cards 88–112 dp.
- Icon-first: every category, action and tab is a painted icon; text labels are short and optional. Voice can read out a category name when long-pressed.
- Clean canvas: the avatar occupies ~55–65% of the screen; controls stay at the edges. Phone portrait: avatar centre, category rail bottom, item carousel above it. Tablet landscape: avatar left/centre, category rail left, item grid right.
- Feedback for every tap: sound + visual response within 1 frame.
- No failure states: incompatible items wiggle gently with a playful sound.
- Font: a rounded, highly legible face (e.g. *Baloo 2* or *Nunito*, bundled, OFL licence), large sizes (≥ 18 sp body, 28–40 sp titles).

## 10. Visual acceptance checklist (the "no programmer art" gate)
An asset or screen passes only if all are true:
- [ ] No plain geometric shapes standing in for art (circles, boxes, stick figures, flat untextured fills).
- [ ] Linework is coloured (not black), tapered, and consistent in weight with the template.
- [ ] Has shading (at least two tones) + highlight + contact shadow where it overlaps other layers.
- [ ] Has at least one detail element (pattern, trim, embroidery, texture, sparkle) for clothes; strand clumping and highlights for hair.
- [ ] Aligns on the template with no gaps or clipping at neck, wrists, waist, ankles, on all 10 skin tones.
- [ ] Looks correct with blink frames and all expressions (for face-related items).
- [ ] Culturally accurate per §7.
- [ ] Reads clearly at thumbnail size (256 px) and at full tablet size.
- [ ] Reviewed in the Asset Viewer by Akash (or the assigned art reviewer).

## 11. Art source & style lock
- **Style bible:** `art-src/style/` holds the approved template, 6–10 hero reference images from the Phase 0 spike, the palettes above, and the generation prompt/settings if AI generation is used. Everything new is compared against these, not against outside apps.
- **If AI-generated:** fixed model + style references (+ LoRA trained on approved spike art if consistency drifts), generation done in place on the template, then manual cleanup. Only models whose licence permits the intended use are used, and the model + licence are recorded in the asset's manifest `source` field.
- **If illustrated or purchased:** the licence file lives next to the art in `art-src/licences/`.
