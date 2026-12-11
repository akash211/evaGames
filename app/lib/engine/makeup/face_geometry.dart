import 'dart:convert';
import 'dart:ui';

/// Measured face landmarks of the base doll (template space, front view), written by
/// tools/assets/make_face_geometry.py into assets/makeup/face_geometry.json. Makeup tints and face gems are
/// placed from these (ARCHITECTURE 4.7).
class FaceGeometry {
  const FaceGeometry({
    required this.eyes,
    required this.lipBox,
    required this.lipMask,
    required this.lids,
    required this.cheeks,
    required this.cheekRadius,
    required this.cheekbones,
    required this.noseTip,
    required this.noseBridge,
    required this.forehead,
    required this.browCentre,
    required this.chin,
    required this.faceBox,
    required this.eyeSpan,
    this.noStickers = const [],
    this.dollBox = const Rect.fromLTWH(0, 0, 1024, 2048),
  });

  /// Areas stickers may never sit on (the innerwear: camisole + shorts).
  final List<Rect> noStickers;

  /// The doll's bounding box (stickers dropped outside it fall off).
  final Rect dollBox;

  final List<EyeGeometry> eyes;
  final Rect lipBox;
  final MaskSpec lipMask;

  /// Eyeshadow masks, small / medium / bold (how far up towards the brow).
  final List<MaskSpec> lids;
  final List<Offset> cheeks;
  final double cheekRadius;
  final List<Offset> cheekbones;
  final Offset noseTip;
  final Offset noseBridge;
  final Offset forehead;
  final Offset browCentre;
  final Offset chin;
  final Rect faceBox;
  final double eyeSpan;

  Offset get lipCentre => lipBox.center;

  /// Mask files to decode with the studio's images.
  List<String> get maskFiles => [lipMask.file, for (final l in lids) l.file];

  static Offset _pt(Object? j) {
    final l = (j as List).cast<num>();
    return Offset(l[0].toDouble(), l[1].toDouble());
  }

  static Rect _box(Object? j) {
    final l = (j as List).cast<num>();
    return Rect.fromLTRB(l[0].toDouble(), l[1].toDouble(), l[2].toDouble(), l[3].toDouble());
  }

  factory FaceGeometry.fromJson(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    final lip = j['lip'] as Map<String, dynamic>;
    final lids = j['lids'] as Map<String, dynamic>;
    return FaceGeometry(
      eyes: [for (final e in j['eyes'] as List) EyeGeometry.fromJson(e as Map<String, dynamic>)],
      lipBox: _box(lip['box']),
      lipMask: MaskSpec.fromJson(lip),
      lids: [
        for (final k in const ['s', 'm', 'b']) MaskSpec.fromJson(lids[k] as Map<String, dynamic>),
      ],
      cheeks: [for (final p in j['cheeks'] as List) _pt(p)],
      cheekRadius: (j['cheekRadius'] as num).toDouble(),
      cheekbones: [for (final p in j['cheekbones'] as List) _pt(p)],
      noseTip: _pt(j['noseTip']),
      noseBridge: _pt(j['noseBridge']),
      forehead: _pt(j['forehead']),
      browCentre: _pt(j['browCentre']),
      chin: _pt(j['chin']),
      faceBox: _box(j['faceBox']),
      eyeSpan: (j['eyeSpan'] as num).toDouble(),
      noStickers: [for (final r in (j['noStickers'] as List?) ?? const []) _box(r)],
      dollBox: j['dollBox'] == null ? const Rect.fromLTWH(0, 0, 1024, 2048) : _box(j['dollBox']),
    );
  }
}

class EyeGeometry {
  const EyeGeometry({required this.box, required this.centre, required this.lash, this.lower = const []});

  final Rect box;
  final Offset centre;

  /// Upper lash line, inner and outer corner in whatever order x runs (left to right on screen).
  final List<Offset> lash;

  /// Lower lid line (may be empty if it could not be measured).
  final List<Offset> lower;

  /// The lower lid's y below [x]: measured, or mirrored from the upper lash line.
  double lowerAt(double x, double upperY) {
    if (lower.length < 2) return centre.dy + 6 + (centre.dy + 6 - upperY) * 0.6;
    if (x <= lower.first.dx) return lower.first.dy;
    for (var i = 1; i < lower.length; i++) {
      if (x <= lower[i].dx) {
        final a = lower[i - 1], b = lower[i];
        return a.dy + (b.dy - a.dy) * (x - a.dx) / (b.dx - a.dx);
      }
    }
    return lower.last.dy;
  }

  /// The corner farther from the face's centre line ([midX]).
  Offset outerCorner(double midX) =>
      (lash.first.dx - midX).abs() > (lash.last.dx - midX).abs() ? lash.first : lash.last;

  factory EyeGeometry.fromJson(Map<String, dynamic> j) => EyeGeometry(
    box: FaceGeometry._box(j['box']),
    centre: FaceGeometry._pt(j['centre']),
    lash: [for (final p in j['lash'] as List) FaceGeometry._pt(p)],
    lower: [for (final p in (j['lower'] as List?) ?? const []) FaceGeometry._pt(p)],
  );
}

/// A soft mask image (white, the mask in alpha) placed in template space.
class MaskSpec {
  const MaskSpec(this.file, this.rect);

  final String file;
  final Rect rect;

  factory MaskSpec.fromJson(Map<String, dynamic> j) {
    final o = (j['offset'] as List).cast<num>();
    final s = (j['size'] as List).cast<num>();
    return MaskSpec(
      j['mask'] as String,
      Rect.fromLTWH(o[0].toDouble(), o[1].toDouble(), s[0].toDouble(), s[1].toDouble()),
    );
  }
}
