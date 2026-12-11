import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/painting.dart';

import '../makeup/face_geometry.dart';
import '../makeup/makeup_painter.dart' show drawGem;

/// A sticker the child can put on the doll (0.3): painted ones use their item thumbnail as the sprite,
/// procedural ones are gems drawn by [drawGem].
@immutable
class StickerDef {
  const StickerDef.painted(this.id, this.name, String thumb) : image = thumb, shape = null, colour = null;
  const StickerDef.gem(this.id, this.name, String this.shape, Color this.colour) : image = null;

  final String id;
  final String name;

  /// Asset path (relative to assets/) of a painted sticker.
  final String? image;
  final String? shape;
  final Color? colour;
}

/// The procedural gem stickers offered next to the painted ones.
const gemStickers = [
  StickerDef.gem('gem_heart_pink', 'Pink Heart Gem', 'heart', Color(0xFFE8457A)),
  StickerDef.gem('gem_heart_purple', 'Purple Heart Gem', 'heart', Color(0xFF9B5DE5)),
  StickerDef.gem('gem_round_blue', 'Blue Gem', 'round', Color(0xFF4361EE)),
  StickerDef.gem('gem_round_gold', 'Gold Gem', 'round', Color(0xFFF9B934)),
  StickerDef.gem('gem_drop_aqua', 'Aqua Drop', 'drop', Color(0xFF34C6CF)),
  StickerDef.gem('gem_drop_ruby', 'Ruby Drop', 'drop', Color(0xFFE63946)),
  StickerDef.gem('gem_star_gold', 'Gold Star', 'star', Color(0xFFF9B934)),
  StickerDef.gem('gem_star_pink', 'Pink Star', 'star', Color(0xFFFF8FAB)),
];

/// One sticker on the doll, in template space (so it moves with breathing and the close-up zoom).
@immutable
class StickerPlacement {
  const StickerPlacement({required this.id, required this.sticker, required this.pos, this.scale = 1});

  /// Unique per placement (several of the same sticker may be on).
  final int id;
  final String sticker;
  final Offset pos;
  final double scale;

  static const minScale = 0.5, maxScale = 2.2;

  /// Base size in template px.
  static const baseSize = 46.0;
  double get size => baseSize * scale;

  StickerPlacement copyWith({Offset? pos, double? scale}) => StickerPlacement(
    id: id,
    sticker: sticker,
    pos: pos ?? this.pos,
    scale: (scale ?? this.scale).clamp(minScale, maxScale),
  );

  @override
  bool operator ==(Object other) =>
      other is StickerPlacement &&
      other.id == id &&
      other.sticker == sticker &&
      other.pos == pos &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(id, sticker, pos, scale);
}

/// Placement rules: at most [max] per look, never on the innerwear area, only on the doll.
abstract final class StickerRules {
  static const max = 10;

  /// Where a sticker dropped at [p] ends up: pushed out of a no-sticker area to its nearest edge (keeping
  /// modesty), or null when it fell off the doll.
  static Offset? settle(FaceGeometry g, Offset p, double size) {
    if (!g.dollBox.contains(p)) return null;
    var q = p;
    for (final r in g.noStickers) {
      final grown = r.inflate(size / 2);
      if (!grown.contains(q)) continue;
      // nearest way out: up (towards the face), left, right or down
      final options = [
        Offset(q.dx, grown.top - 1),
        Offset(grown.left - 1, q.dy),
        Offset(grown.right + 1, q.dy),
        Offset(q.dx, grown.bottom + 1),
      ];
      options.sort((a, b) => (a - q).distanceSquared.compareTo((b - q).distanceSquared));
      q = options.first;
    }
    return g.dollBox.contains(q) ? q : null;
  }

  static bool allowed(FaceGeometry g, Offset p, double size) =>
      g.dollBox.contains(p) && !g.noStickers.any((r) => r.inflate(size / 2).contains(p));
}

@immutable
class StickerSet {
  const StickerSet([this.items = const []]);

  static const empty = StickerSet();

  final List<StickerPlacement> items;

  bool get full => items.length >= StickerRules.max;
  int get nextId => items.isEmpty ? 1 : items.map((s) => s.id).reduce(math.max) + 1;

  StickerSet add(StickerPlacement s) => full ? this : StickerSet(List.unmodifiable([...items, s]));
  StickerSet update(StickerPlacement s) => StickerSet(List.unmodifiable([for (final i in items) i.id == s.id ? s : i]));
  StickerSet remove(int id) => StickerSet(List.unmodifiable(items.where((i) => i.id != id)));

  /// Topmost sticker under [p] (template space), with a generous touch radius.
  StickerPlacement? hit(Offset p, {double slop = 18}) {
    for (final s in items.reversed) {
      if ((s.pos - p).distance <= s.size / 2 + slop) return s;
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is StickerSet && listEquals(other.items, items);

  @override
  int get hashCode => Object.hashAll(items);
}

/// Draws the stickers (front view, template space). [pop] gives a scale for a sticker that was just placed.
void paintStickers(
  Canvas canvas,
  StickerSet set,
  Map<String, StickerDef> defs,
  Map<String, ui.Image> images, {
  double Function(int id)? pop,
  int? selected,
}) {
  for (final s in set.items) {
    final def = defs[s.sticker];
    if (def == null) continue;
    final k = pop?.call(s.id) ?? 1.0;
    final size = s.size * k;
    if (s.id == selected) {
      canvas.drawCircle(
        s.pos,
        size * 0.62,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xCCFFFFFF),
      );
    }
    if (def.image != null) {
      final img = images[def.image!];
      if (img == null) continue;
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      canvas.drawImageRect(
        img,
        src,
        Rect.fromCenter(center: s.pos, width: size, height: size),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else if (def.shape == 'star') {
      final path = Path();
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5;
        final r = (i.isEven ? 0.5 : 0.22) * size;
        final q = s.pos + Offset(math.cos(a), math.sin(a)) * r;
        i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = const Color(0xFFE9C46A));
      canvas.save();
      canvas.translate(s.pos.dx, s.pos.dy);
      canvas.scale(0.82);
      canvas.translate(-s.pos.dx, -s.pos.dy);
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.radial(s.pos.translate(-size * 0.1, -size * 0.15), size * 0.5, [
            const Color(0xFFFFFFFF),
            def.colour!,
          ]),
      );
      canvas.restore();
    } else {
      drawGem(canvas, s.pos, size * 0.36, def.colour!, shape: def.shape!);
    }
  }
}
