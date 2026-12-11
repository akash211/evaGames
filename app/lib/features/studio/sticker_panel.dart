import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../engine/stickers/stickers.dart';
import 'colour_picker.dart';

/// Stickers section (0.3): tap a sticker to put it on the doll, then drag it anywhere on her (pinch or use the
/// size bar to resize, press and hold on her to take it off). Up to [StickerRules.max] per look.
class StickerPanel extends StatelessWidget {
  const StickerPanel({
    super.key,
    required this.defs,
    required this.images,
    required this.count,
    required this.selected,
    required this.onAdd,
    required this.onScale,
    required this.onRemove,
  });

  final List<StickerDef> defs;
  final Map<String, ui.Image> images;
  final int count;

  /// The sticker last touched on the doll, if any: the size bar and the remove button act on it.
  final StickerPlacement? selected;
  final ValueChanged<StickerDef> onAdd;
  final ValueChanged<double> onScale;
  final VoidCallback onRemove;

  static const phoneHeight = Sizes.carouselTile + 28 + Sizes.minTap + 30;

  @override
  Widget build(BuildContext context) {
    final sel = selected;
    return Column(
      children: [
        SizedBox(
          height: Sizes.carouselTile + 16,
          child: ListView.separated(
            key: const Key('sticker_row'),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            itemCount: defs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _StickerTile(def: defs[i], images: images, onTap: () => onAdd(defs[i])),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Row(
            children: [
              Text(
                '$count/${StickerRules.max}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Palette.plumInk),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: sel == null ? 0.35 : 1,
                  child: IgnorePointer(
                    ignoring: sel == null,
                    child: ColourStrip(
                      key: const Key('sticker_size'),
                      semanticsLabel: 'Sticker size',
                      colours: const [Color(0xFFFCE4EC), Palette.rubyPink],
                      value: sel == null
                          ? 0.4
                          : (sel.scale - StickerPlacement.minScale) /
                                (StickerPlacement.maxScale - StickerPlacement.minScale),
                      thumbColour: Palette.topazGold,
                      onChanged: (v) => onScale(
                        StickerPlacement.minScale + v * (StickerPlacement.maxScale - StickerPlacement.minScale),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: 'Take the sticker off',
                child: GestureDetector(
                  key: const Key('sticker_remove'),
                  onTap: sel == null ? null : onRemove,
                  child: Opacity(
                    opacity: sel == null ? 0.35 : 1,
                    child: Container(
                      width: Sizes.minTap,
                      height: Sizes.minTap,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: const Color(0xFFEBDDF5), width: 2),
                      ),
                      child: const Icon(Icons.delete_outline_rounded, color: Palette.plumInk, size: 30),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StickerTile extends StatelessWidget {
  const _StickerTile({required this.def, required this.images, required this.onTap});

  final StickerDef def;
  final Map<String, ui.Image> images;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const size = Sizes.carouselTile;
    return Semantics(
      button: true,
      label: def.name,
      child: GestureDetector(
        key: Key('sticker_${def.id}'),
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, Palette.cloudCream],
            ),
            borderRadius: BorderRadius.circular(Sizes.radius),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(color: Palette.amethyst.withValues(alpha: 0.22), blurRadius: 10, offset: const Offset(0, 4)),
            ],
          ),
          child: CustomPaint(painter: _StickerPreview(def, images)),
        ),
      ),
    );
  }
}

class _StickerPreview extends CustomPainter {
  _StickerPreview(this.def, this.images);

  final StickerDef def;
  final Map<String, ui.Image> images;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / (StickerPlacement.baseSize * 1.35);
    canvas.scale(k);
    paintStickers(
      canvas,
      StickerSet([StickerPlacement(id: 1, sticker: def.id, pos: Offset(size.width / k / 2, size.height / k / 2))]),
      {def.id: def},
      images,
    );
  }

  @override
  bool shouldRepaint(_StickerPreview old) => old.def != def || !identical(old.images, images);
}
