import 'dart:math' as math;
import 'dart:ui' show Color;

import '../../data/catalog.dart';

/// "Make me" (ARCHITECTURE 9), the pure part: turns colours measured on the photo (on device, in Kotlin)
/// into the nearest of the pack's skin tones and hair colours. Matching is done in CIELAB, so "nearest" is
/// what the eye sees. Only these palette ids are kept; the photo never leaves memory.
class AvatarMatch {
  const AvatarMatch({required this.skin, required this.hairColor});
  final String skin;
  final String hairColor;
}

/// What the native analysis reports (measured colours only; no image data).
class PhotoTraits {
  const PhotoTraits({required this.skin, this.hair, this.hairLength = 'shoulder'});

  /// 'short', 'shoulder' or 'long' (how far the hair reaches below the face).
  final String hairLength;

  /// Average cheek/forehead colour after grey-world white balance.
  final Color skin;

  /// Median hair colour from the hair mask; null when no hair was found (hats, scarves).
  final Color? hair;

  factory PhotoTraits.fromMap(Map<Object?, Object?> m) =>
      PhotoTraits(skin: Color(m['skin'] as int), hair: m['hair'] == null ? null : Color(m['hair'] as int));
}

AvatarMatch matchTraits(PhotoTraits t, RecolorSpec rc) {
  String nearest(List<PaletteSpec> ps, Color c, Color Function(PaletteSpec) ref) =>
      ps.reduce((a, b) => labDistance(ref(a), c) <= labDistance(ref(b), c) ? a : b).id;
  // skin palettes list shadow, mid, light: compare with the mid tone
  Color mid(PaletteSpec p) => p.swatch[p.swatch.length ~/ 2];
  return AvatarMatch(
    skin: nearest(rc.skin, t.skin, mid),
    hairColor: t.hair == null ? rc.hair.first.id : nearest(rc.hair, t.hair!, mid),
  );
}

double labDistance(Color a, Color b) {
  final x = toLab(a), y = toLab(b);
  return math.sqrt(math.pow(x.$1 - y.$1, 2) + math.pow(x.$2 - y.$2, 2) + math.pow(x.$3 - y.$3, 2));
}

(double, double, double) toLab(Color c) {
  double lin(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  final r = lin(c.r), g = lin(c.g), b = lin(c.b);
  final x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047;
  final y = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  final z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883;
  double f(double t) => t > 0.008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
  return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)));
}

/// A hairstyle of about the measured length (by the items' tags), or null to keep the current one.
String? hairstyleFor(Catalog c, String length) {
  final want = switch (length) {
    'short' => {'short', 'pixie'},
    'long' => {'long'},
    _ => {'medium', 'wavy'},
  };
  for (final i in c.items) {
    if (i.slot.id == 'hair' && i.tags.any(want.contains)) return i.id;
  }
  return null;
}
