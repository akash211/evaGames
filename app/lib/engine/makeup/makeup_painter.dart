import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/painting.dart';

import 'face_geometry.dart';
import 'makeup_state.dart';

const _white = Color(0xFFFFFFFF);

/// A makeup channel being applied: the tint is revealed left to right behind a brush, puff or lipstick
/// sprite over [MakeupSweep.duration] (ART_DIRECTION 8: 600 ms, easeInOutQuad).
class MakeupSweep {
  const MakeupSweep(this.kind, this.start);

  final MakeupKind kind;
  final double start;

  static const duration = 0.6;

  double progress(double t) => Curves.easeInOutQuad.transform(((t - start) / duration).clamp(0.0, 1.0));
  bool done(double t) => t - start >= duration;
}

/// Paints [state] in template space (front view only), as tints through the face masks and procedural shapes
/// placed from [geo] (ARCHITECTURE 4.7). Drawn as one layer just under the eye and mouth sub-layers (z 499),
/// so blinks and smiles cover the lids and lips like the painted face does.
///
/// [eyeAlpha] fades liner and lashes with the blink (1 open, 0 closed). [masks] holds the decoded mask images.
void paintMakeup(
  Canvas canvas,
  FaceGeometry geo,
  MakeupState state,
  Map<String, ui.Image> masks, {
  required double t,
  double eyeAlpha = 1,
  MakeupSweep? sweep,
}) {
  if (state.isEmpty) return;
  for (final kind in _order) {
    final layer = state[kind];
    if (layer == null) continue;
    final p = sweep != null && sweep.kind == kind ? sweep.progress(t) : 1.0;
    if (p <= 0) continue;
    canvas.save();
    if (p < 1) {
      final b = regionOf(geo, kind).inflate(24);
      canvas.clipRect(Rect.fromLTRB(b.left, b.top, b.left + b.width * p, b.bottom));
    }
    switch (kind) {
      case MakeupKind.highlight:
        _glow(canvas, geo, layer);
      case MakeupKind.blush:
        _blush(canvas, geo, layer);
      case MakeupKind.eyeshadow:
        _eyeshadow(canvas, geo, layer, masks, t);
      case MakeupKind.liner:
        if (eyeAlpha > 0) _liner(canvas, geo, layer, eyeAlpha);
      case MakeupKind.lashes:
        if (eyeAlpha > 0) _lashes(canvas, geo, layer, eyeAlpha);
      case MakeupKind.lipstick:
        _lips(canvas, geo, layer, masks);
      case MakeupKind.gloss:
        _gloss(canvas, geo, layer, masks);
      case MakeupKind.shimmer:
        _shimmer(canvas, geo, layer, t);
      case MakeupKind.gems:
        _gems(canvas, geo, layer);
    }
    canvas.restore();
  }
  if (sweep != null && !sweep.done(t)) _tool(canvas, geo, sweep, state[sweep.kind]?.color, t);
}

/// Under-to-over order: powders first, gems last.
const _order = [
  MakeupKind.highlight,
  MakeupKind.blush,
  MakeupKind.eyeshadow,
  MakeupKind.liner,
  MakeupKind.lashes,
  MakeupKind.lipstick,
  MakeupKind.gloss,
  MakeupKind.shimmer,
  MakeupKind.gems,
];

/// Where a kind sits on the face (template space): the sweep's extent and the close-up's focus.
Rect regionOf(FaceGeometry g, MakeupKind k) {
  Rect eyes() => g.eyes.map((e) => e.box).reduce((a, b) => a.expandToInclude(b));
  return switch (k) {
    MakeupKind.lipstick || MakeupKind.gloss => g.lipBox.inflate(8),
    MakeupKind.blush => Rect.fromCenter(
      center: (g.cheeks[0] + g.cheeks[1]) / 2,
      width: (g.cheeks[1] - g.cheeks[0]).dx + g.cheekRadius * 2.4,
      height: g.cheekRadius * 1.8,
    ),
    MakeupKind.liner || MakeupKind.lashes || MakeupKind.eyeshadow => eyes(),
    _ => g.faceBox,
  };
}

const _sizes = [0.72, 1.0, 1.3];

double _strength(MakeupLayer l, List<double> bySize) => bySize[l.size.clamp(0, 2)];

ui.Image? _img(Map<String, ui.Image> masks, String file) => masks[file];

void _tintMask(Canvas c, ui.Image img, Rect dst, Color col, double k, {double cover = 0.45}) {
  final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
  // hue + saturation of the colour with the painted shading kept, then a little real colour on top for coverage
  c.drawImageRect(
    img,
    src,
    dst,
    Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(col.withValues(alpha: k), BlendMode.srcIn)
      ..blendMode = BlendMode.color,
  );
  c.drawImageRect(
    img,
    src,
    dst,
    Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(col.withValues(alpha: k * cover), BlendMode.srcIn),
  );
}

void _lips(Canvas c, FaceGeometry g, MakeupLayer l, Map<String, ui.Image> masks) {
  final img = _img(masks, g.lipMask.file);
  if (img == null) return;
  _tintMask(c, img, g.lipMask.rect, l.color, _strength(l, const [0.45, 0.7, 0.92]), cover: 0.55);
}

void _gloss(Canvas c, FaceGeometry g, MakeupLayer l, Map<String, ui.Image> masks) {
  final img = _img(masks, g.lipMask.file);
  if (img == null) return;
  final k = _strength(l, const [0.5, 0.75, 1.0]);
  // a light wash of the gloss colour...
  final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
  c.drawImageRect(
    img,
    src,
    g.lipMask.rect,
    Paint()
      ..colorFilter = ColorFilter.mode(l.color.withValues(alpha: 0.28 * k), BlendMode.srcIn)
      ..blendMode = BlendMode.screen,
  );
  // ...and wet shine on the lower lip: a soft white oval and a tiny sharp glint
  final b = g.lipBox;
  final shine = Rect.fromCenter(
    center: Offset(b.center.dx - b.width * 0.06, b.center.dy + b.height * 0.22),
    width: b.width * 0.42,
    height: b.height * 0.28,
  );
  c.drawOval(
    shine,
    Paint()
      ..color = _white.withValues(alpha: 0.55 * k)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2)
      ..blendMode = BlendMode.screen,
  );
  c.drawCircle(
    Offset(shine.left + shine.width * 0.3, shine.center.dy - 1),
    1.8,
    Paint()..color = _white.withValues(alpha: 0.9 * k),
  );
}

void _blush(Canvas c, FaceGeometry g, MakeupLayer l) {
  final r = g.cheekRadius * _sizes[l.size.clamp(0, 2)] * 0.85;
  final k = 0.55;
  for (final p in g.cheeks) {
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(1, 0.72);
    final shader = ui.Gradient.radial(
      Offset.zero,
      r,
      [l.color.withValues(alpha: k), l.color.withValues(alpha: k * 0.5), l.color.withValues(alpha: 0)],
      const [0, 0.55, 1],
    );
    c.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.multiply,
    );
    final soft = ui.Gradient.radial(Offset.zero, r, [
      l.color.withValues(alpha: k * 0.35),
      l.color.withValues(alpha: 0),
    ]);
    c.drawCircle(Offset.zero, r, Paint()..shader = soft);
    c.restore();
  }
}

void _eyeshadow(Canvas c, FaceGeometry g, MakeupLayer l, Map<String, ui.Image> masks, double t) {
  final m = g.lids[l.size.clamp(0, 2)];
  final img = _img(masks, m.file);
  if (img == null) return;
  _tintMask(c, img, m.rect, l.color, 0.75, cover: 0.5);
  if (l.style == 'sparkle') {
    final rng = math.Random(7);
    for (final e in g.eyes) {
      for (var i = 0; i < 14; i++) {
        final a = e.lash[rng.nextInt(e.lash.length)];
        final pos = a.translate(rng.nextDouble() * 6 - 3, -4 - rng.nextDouble() * m.rect.height * 0.45);
        final tw = 0.5 + 0.5 * math.sin(t * 4 + i * 1.7);
        c.drawCircle(pos, 1.1 + tw * 0.9, Paint()..color = _white.withValues(alpha: 0.4 + 0.5 * tw));
      }
    }
  }
}

Path _lashPath(List<Offset> pts, {double dy = 0}) {
  final path = Path()..moveTo(pts.first.dx, pts.first.dy + dy);
  for (var i = 1; i < pts.length - 1; i++) {
    final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2 + dy);
    path.quadraticBezierTo(pts[i].dx, pts[i].dy + dy, mid.dx, mid.dy);
  }
  path.lineTo(pts.last.dx, pts.last.dy + dy);
  return path;
}

void _liner(Canvas c, FaceGeometry g, MakeupLayer l, double eyeAlpha) {
  final w = [2.4, 3.6, 5.2][l.size.clamp(0, 2)];
  final col = l.color.withValues(alpha: 0.95 * eyeAlpha);
  final midX = (g.eyes.first.centre.dx + g.eyes.last.centre.dx) / 2;
  final stroke = Paint()
    ..color = col
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final fill = Paint()..color = col;
  for (final e in g.eyes) {
    c.drawPath(_lashPath(e.lash, dy: -0.5), stroke);
    final outer = e.outerCorner(midX);
    final sign = (outer.dx - midX).sign;
    if (l.style == 'wing' || l.style == 'cat') {
      final len = (l.style == 'cat' ? 1.5 : 1.0) * [14.0, 20.0, 28.0][l.size.clamp(0, 2)];
      final tip = outer + Offset(sign * len * 0.85, -len * 0.55);
      // the point on the lash line a little in from the corner, where the wing's top edge starts
      final inner =
          e.lash[(sign > 0 ? (e.lash.length * 0.72) : (e.lash.length * 0.28)).round().clamp(0, e.lash.length - 1)];
      c.drawPath(
        Path()
          ..moveTo(outer.dx, outer.dy + w * 0.6)
          ..quadraticBezierTo(outer.dx + sign * len * 0.4, outer.dy - len * 0.05, tip.dx, tip.dy)
          ..quadraticBezierTo(outer.dx + sign * len * 0.1, outer.dy - w * 1.6, inner.dx, inner.dy - w * 0.4)
          ..close(),
        fill,
      );
      if (l.style == 'cat') {
        final n = e.lash.length;
        final part = sign > 0 ? e.lash.sublist((n * 0.55).round()) : e.lash.sublist(0, (n * 0.45).round());
        if (part.length > 2) c.drawPath(_lashPath(part, dy: 0), stroke..strokeWidth = w * 1.8);
        stroke.strokeWidth = w;
      }
    }
    if (l.style == 'kajal') {
      // soft lower lid line, mirrored from the upper lash line
      final lower = [for (final p in e.lash) Offset(p.dx, e.lowerAt(p.dx, p.dy) - 1)];
      final n = lower.length;
      c.drawPath(
        _lashPath(lower.sublist((n * 0.12).round(), (n * 0.9).round())),
        Paint()
          ..color = col.withValues(alpha: 0.75 * eyeAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.85
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.9),
      );
    }
  }
}

void _lashes(Canvas c, FaceGeometry g, MakeupLayer l, double eyeAlpha) {
  final (count, base, bottom) = switch (l.style) {
    'flutter' => (10, 15.0, false),
    'doll' => (12, 17.0, true),
    _ => (7, 11.0, false),
  };
  final len0 = base * _sizes[l.size.clamp(0, 2)];
  final midX = (g.eyes.first.centre.dx + g.eyes.last.centre.dx) / 2;
  final paint = Paint()
    ..color = l.color.withValues(alpha: 0.95 * eyeAlpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.1
    ..strokeCap = StrokeCap.round;
  for (final e in g.eyes) {
    final outer = e.outerCorner(midX);
    final sign = (outer.dx - midX).sign;
    final pts = sign > 0 ? e.lash : e.lash.reversed.toList(); // inner -> outer
    for (var i = 0; i < count; i++) {
      final f = 0.15 + 0.85 * i / (count - 1);
      final idx = (f * (pts.length - 1)).round();
      final p = pts[idx];
      final len = len0 * (0.65 + 0.55 * f);
      final ang =
          -math.pi / 2 + sign * (0.15 + 0.85 * f) * 0.9; // straight up at the inner corner, outwards at the outer
      final tip = p + Offset(math.cos(ang), math.sin(ang)) * len;
      final ctrl = p + Offset(math.cos(ang - sign * 0.35), math.sin(ang - sign * 0.35)) * len * 0.55;
      c.drawPath(
        Path()
          ..moveTo(p.dx, p.dy)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy, tip.dx, tip.dy),
        paint,
      );
    }
    if (bottom) {
      for (var i = 0; i < 5; i++) {
        final f = 0.3 + 0.6 * i / 4;
        final p = pts[(f * (pts.length - 1)).round()];
        final q = Offset(p.dx, e.lowerAt(p.dx, p.dy));
        final ang = math.pi / 2 + sign * 0.4 * f;
        c.drawLine(q, q + Offset(math.cos(ang), math.sin(ang)) * len0 * 0.38, paint..strokeWidth = 1.5);
      }
      paint.strokeWidth = 2.1;
    }
  }
}

void _spot(Canvas c, Offset at, double rx, double ry, Color col, double k) {
  c.save();
  c.translate(at.dx, at.dy);
  c.scale(1, ry / rx);
  c.drawCircle(
    Offset.zero,
    rx,
    Paint()
      ..shader = ui.Gradient.radial(Offset.zero, rx, [col.withValues(alpha: k), col.withValues(alpha: 0)])
      ..blendMode = BlendMode.screen,
  );
  c.restore();
}

void _glow(Canvas c, FaceGeometry g, MakeupLayer l) {
  final k = _strength(l, const [0.2, 0.3, 0.42]);
  final s = g.eyeSpan;
  for (final p in g.cheekbones) {
    _spot(c, p, s * 0.2, s * 0.11, l.color, k);
  }
  _spot(c, g.noseBridge.translate(0, s * 0.12), s * 0.05, s * 0.16, l.color, k * 0.9);
  _spot(c, g.forehead.translate(0, s * 0.12), s * 0.2, s * 0.1, l.color, k * 0.7);
  _spot(c, g.chin.translate(0, -s * 0.12), s * 0.07, s * 0.05, l.color, k * 0.7);
}

void _star(Canvas c, Offset p, double r, Paint paint) {
  final path = Path();
  for (var i = 0; i < 8; i++) {
    final a = i * math.pi / 4;
    final rr = i.isEven ? r : r * 0.3;
    final q = p + Offset(math.cos(a), math.sin(a)) * rr;
    i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
  }
  c.drawPath(path..close(), paint);
}

void _shimmer(Canvas c, FaceGeometry g, MakeupLayer l, double t) {
  final n = [10, 18, 28][l.size.clamp(0, 2)];
  final rng = math.Random(11);
  final s = g.eyeSpan;
  final spots = [
    ...g.cheekbones,
    g.noseBridge.translate(0, s * 0.15),
    ...g.eyes.map((e) => e.centre.translate(0, -s * 0.2)),
  ];
  for (var i = 0; i < n; i++) {
    final base = spots[i % spots.length];
    final p = base + Offset((rng.nextDouble() - 0.5) * s * 0.34, (rng.nextDouble() - 0.5) * s * 0.16);
    final tw = 0.5 + 0.5 * math.sin(t * 3.2 + i * 2.3);
    final r = 2.2 + rng.nextDouble() * 2.6;
    _star(c, p, r * (0.6 + 0.6 * tw), Paint()..color = l.color.withValues(alpha: 0.35 + 0.6 * tw));
  }
}

/// One small faceted gem: rim, body gradient, a white glint.
void drawGem(Canvas c, Offset p, double r, Color col, {String shape = 'round'}) {
  final hsl = HSLColor.fromColor(col);
  final light = hsl.withLightness((hsl.lightness + 0.28).clamp(0, 0.95)).toColor();
  final dark = hsl.withLightness((hsl.lightness * 0.55).clamp(0, 1)).toColor();
  final body = Paint()
    ..shader = ui.Gradient.radial(p.translate(-r * 0.35, -r * 0.4), r * 1.5, [light, col, dark], const [0, 0.5, 1]);
  final rim = Paint()..color = const Color(0xFFE9C46A);
  Path shapePath(double rr) {
    switch (shape) {
      case 'heart':
        return Path()
          ..moveTo(p.dx, p.dy + rr * 0.9)
          ..cubicTo(p.dx - rr * 1.4, p.dy - rr * 0.1, p.dx - rr * 0.6, p.dy - rr * 1.2, p.dx, p.dy - rr * 0.45)
          ..cubicTo(p.dx + rr * 0.6, p.dy - rr * 1.2, p.dx + rr * 1.4, p.dy - rr * 0.1, p.dx, p.dy + rr * 0.9)
          ..close();
      case 'drop':
        return Path()
          ..moveTo(p.dx, p.dy - rr * 1.3)
          ..quadraticBezierTo(p.dx + rr * 1.1, p.dy + rr * 0.1, p.dx, p.dy + rr)
          ..quadraticBezierTo(p.dx - rr * 1.1, p.dy + rr * 0.1, p.dx, p.dy - rr * 1.3)
          ..close();
      default:
        return Path()..addOval(Rect.fromCircle(center: p, radius: rr));
    }
  }

  c.drawPath(shapePath(r * 1.18), rim);
  c.drawPath(shapePath(r), body);
  c.drawCircle(p.translate(-r * 0.32, -r * 0.36), r * 0.26, Paint()..color = _white.withValues(alpha: 0.9));
}

void _gems(Canvas c, FaceGeometry g, MakeupLayer l) {
  final r = [3.6, 5.0, 6.8][l.size.clamp(0, 2)];
  final midX = (g.eyes.first.centre.dx + g.eyes.last.centre.dx) / 2;
  final s = g.eyeSpan;
  switch (l.style) {
    case 'corners':
      for (final e in g.eyes) {
        final o = e.outerCorner(midX);
        final sign = (o.dx - midX).sign;
        for (var i = 0; i < 3; i++) {
          drawGem(c, o + Offset(sign * (10 + i * r * 2.3), 8 + i * r * 1.6), r * (1 - i * 0.18), l.color);
        }
      }
    case 'cheek':
      for (final p in g.cheekbones) {
        final sign = (p.dx - midX).sign;
        for (var i = 0; i < 3; i++) {
          drawGem(
            c,
            p + Offset(sign * (i - 1) * r * 2.6, s * 0.02 + (i == 1 ? -r : 0)),
            r * (i == 1 ? 1.1 : 0.8),
            l.color,
            shape: i == 1 ? 'heart' : 'round',
          );
        }
      }
    case 'crown':
      for (var i = -2; i <= 2; i++) {
        final x = g.browCentre.dx + i * s * 0.17;
        final y = g.browCentre.dy - s * 0.18 + (i * i) * s * 0.025;
        drawGem(c, Offset(x, y), r * (i == 0 ? 1.15 : 0.8), l.color, shape: i == 0 ? 'drop' : 'round');
      }
    default: // bindi: one gem between the brows
      drawGem(c, g.browCentre.translate(0, s * 0.06), r * 1.25, l.color);
  }
}

/// The applying tool, riding the sweep's edge: a brush for eyes, a puff for powders, a lipstick for lips.
void _tool(Canvas c, FaceGeometry g, MakeupSweep sweep, Color? colour, double t) {
  final p = sweep.progress(t);
  final b = regionOf(g, sweep.kind).inflate(24);
  final x = b.left + b.width * p;
  final y = b.center.dy + math.sin(p * math.pi * 3) * b.height * 0.12;
  final col = colour ?? const Color(0xFFE8457A);
  final fade = (1 - ((t - sweep.start) / MakeupSweep.duration)).clamp(0.0, 1.0) * 4;
  final alpha = fade.clamp(0.0, 1.0);
  c.save();
  c.translate(x, y);
  switch (sweep.kind) {
    case MakeupKind.blush || MakeupKind.highlight || MakeupKind.shimmer:
      // powder puff
      c.drawCircle(const Offset(0, -6), 30, Paint()..color = const Color(0xFFFFF1F5).withValues(alpha: alpha));
      c.drawCircle(
        const Offset(0, -6),
        30,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(-8, -14), 34, [
            _white.withValues(alpha: alpha),
            col.withValues(alpha: 0.5 * alpha),
          ]),
      );
      c.drawCircle(
        const Offset(0, -6),
        30,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFF6B8CD).withValues(alpha: alpha),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-14, -46, 28, 12), const Radius.circular(6)),
        Paint()..color = const Color(0xFFE8457A).withValues(alpha: alpha),
      );
    case MakeupKind.lipstick || MakeupKind.gloss:
      c.rotate(-0.5);
      c.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-9, -64, 18, 40), const Radius.circular(4)),
        Paint()..color = const Color(0xFFF9B934).withValues(alpha: alpha),
      );
      c.drawPath(
        Path()
          ..moveTo(-7, -24)
          ..lineTo(7, -24)
          ..lineTo(7, -6)
          ..quadraticBezierTo(0, 2, -7, -12)
          ..close(),
        Paint()..color = col.withValues(alpha: alpha),
      );
    default:
      // fluffy eye brush on a pink handle
      c.rotate(-0.7);
      c.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -78, 8, 58), const Radius.circular(4)),
        Paint()..color = const Color(0xFFE8457A).withValues(alpha: alpha),
      );
      c.drawRect(
        const Rect.fromLTWH(-5, -24, 10, 8),
        Paint()..color = const Color(0xFFD8D8E8).withValues(alpha: alpha),
      );
      c.drawOval(const Rect.fromLTWH(-8, -18, 16, 20), Paint()..color = col.withValues(alpha: alpha));
  }
  c.restore();
  // a few sparkles trailing the tool
  for (var i = 0; i < 4; i++) {
    final q = Offset(x - 10 - i * 12, y + math.sin(i * 1.9 + t * 9) * 10);
    _star(c, q, 4 - i * 0.6, Paint()..color = _white.withValues(alpha: (0.9 - i * 0.2) * alpha));
  }
}
