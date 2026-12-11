import 'dart:math' as math;
import 'dart:ui';

/// Photo Shoot scenery (0.3): 8 painted backgrounds and 6 frames, all procedural (no art files), drawn in
/// stage space (any size; the capture uses 1080 x 1920). Each is deterministic for a given size and time, so
/// the saved picture matches what the child saw.
class Backdrop {
  const Backdrop(this.id, this.label, this.swatch);
  final String id;
  final String label;

  /// Two colours for the picker chip.
  final List<Color> swatch;
}

const backdrops = [
  Backdrop('studio', 'Pink Studio', [Color(0xFFFFE3EE), Color(0xFFF7A8C8)]),
  Backdrop('garden', 'Garden', [Color(0xFFBFE8FF), Color(0xFF7CCB6B)]),
  Backdrop('beach', 'Sunset Beach', [Color(0xFFFFB37A), Color(0xFF4FC3D9)]),
  Backdrop('night', 'Starry Night', [Color(0xFF1D1747), Color(0xFF5A3D99)]),
  Backdrop('castle', 'Castle', [Color(0xFFE6D5FF), Color(0xFFB08BE8)]),
  Backdrop('candy', 'Candy Land', [Color(0xFFFFF0F6), Color(0xFFFF8FB8)]),
  Backdrop('snow', 'Snowy Day', [Color(0xFFDDF1FF), Color(0xFFFFFFFF)]),
  Backdrop('runway', 'Runway', [Color(0xFF8E1F4A), Color(0xFFFFD36E)]),
];

const photoFrames = [
  Backdrop('none', 'No frame', [Color(0xFFFFFFFF), Color(0xFFE0E0E0)]),
  Backdrop('gold', 'Gold', [Color(0xFFFFE7A3), Color(0xFFD99A1E)]),
  Backdrop('hearts', 'Hearts', [Color(0xFFFFB3CF), Color(0xFFE8457A)]),
  Backdrop('stars', 'Stars', [Color(0xFFD9C2FF), Color(0xFF9B5DE5)]),
  Backdrop('flowers', 'Flowers', [Color(0xFFC9F2D8), Color(0xFFFF9EC4)]),
  Backdrop('polaroid', 'Instant Photo', [Color(0xFFFFFFFF), Color(0xFFF3E8FF)]),
  Backdrop('rainbow', 'Rainbow', [Color(0xFFFF6B6B), Color(0xFF4361EE)]),
];

/// Where the doll stands on the stage (fractions of the stage), leaving room for floors and frames.
Rect dollBox(Size s, {required bool closeUp}) => closeUp
    ? Rect.fromLTWH(s.width * 0.06, s.height * 0.10, s.width * 0.88, s.height * 0.80)
    : Rect.fromLTWH(s.width * 0.08, s.height * 0.07, s.width * 0.84, s.height * 0.88);

/// The polaroid frame shrinks the picture; this is the inner photo area for [frame].
Rect photoArea(Size s, String frame) => frame == 'polaroid'
    ? Rect.fromLTRB(s.width * 0.07, s.width * 0.07, s.width * 0.93, s.height - s.width * 0.26)
    : Offset.zero & s;

void paintBackdrop(Canvas c, Size s, String id, {double t = 0}) {
  final r = Offset.zero & s;
  final w = s.width, h = s.height;
  final rng = math.Random(id.hashCode);
  Paint grad(List<Color> cs, {List<double>? stops, Offset? from, Offset? to}) =>
      Paint()..shader = Gradient.linear(from ?? Offset(0, 0), to ?? Offset(0, h), cs, stops);
  switch (id) {
    case 'garden':
      c.drawRect(r, grad([const Color(0xFF9FD8FF), const Color(0xFFE4F6FF)]));
      _sun(c, Offset(w * 0.82, h * 0.12), w * 0.09, const Color(0xFFFFE27A));
      _cloud(c, Offset(w * 0.22, h * 0.14), w * 0.12);
      _cloud(c, Offset(w * 0.62, h * 0.22), w * 0.09);
      _hill(c, s, h * 0.66, const Color(0xFFA6DE8A), 0.15);
      _hill(c, s, h * 0.74, const Color(0xFF7CCB6B), 0.55);
      for (var i = 0; i < 26; i++) {
        final p = Offset(rng.nextDouble() * w, h * (0.78 + rng.nextDouble() * 0.2));
        _flower(c, p, w * (0.014 + rng.nextDouble() * 0.012), _bloom[i % _bloom.length]);
      }
    case 'beach':
      c.drawRect(
        Rect.fromLTWH(0, 0, w, h * 0.62),
        grad(
          [const Color(0xFFFF8A65), const Color(0xFFFFC48A), const Color(0xFFFFE6B0)],
          stops: const [0, 0.6, 1],
          to: Offset(0, h * 0.62),
        ),
      );
      _sun(c, Offset(w * 0.5, h * 0.56), w * 0.16, const Color(0xFFFFF0A8));
      c.drawRect(
        Rect.fromLTWH(0, h * 0.56, w, h * 0.16),
        grad([const Color(0xFF3FB6D3), const Color(0xFF2A8FB8)], from: Offset(0, h * 0.56), to: Offset(0, h * 0.72)),
      );
      final shine = Paint()
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = h * 0.004
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 9; i++) {
        final y = h * (0.58 + i * 0.015);
        final half = w * (0.12 - i * 0.01);
        c.drawLine(Offset(w * 0.5 - half, y), Offset(w * 0.5 + half, y), shine);
      }
      _hill(c, s, h * 0.70, const Color(0xFFF6D9A0), 0.3);
      for (var i = 0; i < 10; i++) {
        c.drawCircle(
          Offset(rng.nextDouble() * w, h * (0.8 + rng.nextDouble() * 0.18)),
          w * 0.008,
          Paint()..color = const Color(0x55C99A5B),
        );
      }
    case 'night':
      c.drawRect(
        r,
        grad([const Color(0xFF120E33), const Color(0xFF3B2A78), const Color(0xFF6A4FB0)], stops: const [0, 0.6, 1]),
      );
      for (var i = 0; i < 70; i++) {
        final p = Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.75);
        final tw = 0.55 + 0.45 * math.sin(t * 2 + i);
        _star(c, p, w * (0.004 + rng.nextDouble() * 0.01), Color.fromRGBO(255, 248, 220, tw));
      }
      c.drawCircle(Offset(w * 0.78, h * 0.13), w * 0.085, Paint()..color = const Color(0xFFFFF4C9));
      c.drawCircle(Offset(w * 0.81, h * 0.115), w * 0.075, Paint()..color = const Color(0xFF1E1748));
      _hill(c, s, h * 0.82, const Color(0xFF2A1F5C), 0.4);
    case 'castle':
      c.drawRect(
        r,
        grad([const Color(0xFFF3E8FF), const Color(0xFFD7BFFF), const Color(0xFFFFD6EA)], stops: const [0, 0.55, 1]),
      );
      _cloud(c, Offset(w * 0.18, h * 0.12), w * 0.1);
      _castle(c, s);
      _hill(c, s, h * 0.80, const Color(0xFFB6E3A5), 0.5);
    case 'candy':
      c.drawRect(r, Paint()..color = const Color(0xFFFFF0F6));
      final stripe = Paint()..color = const Color(0xFFFFD3E4);
      for (var x = -h; x < w; x += w * 0.16) {
        c.drawPath(
          Path()
            ..moveTo(x, h)
            ..lineTo(x + w * 0.08, h)
            ..lineTo(x + w * 0.08 + h, 0)
            ..lineTo(x + h, 0)
            ..close(),
          stripe,
        );
      }
      for (final (fx, fy, col) in const [
        (0.12, 0.30, Color(0xFFFF6FA5)),
        (0.88, 0.24, Color(0xFF7FD6E8)),
        (0.10, 0.72, Color(0xFFFFC94D)),
        (0.90, 0.66, Color(0xFFB38CFF)),
      ]) {
        _lollipop(c, Offset(w * fx, h * fy), w * 0.08, col);
      }
      _hill(c, s, h * 0.86, const Color(0xFFFFB3CF), 0.2);
    case 'snow':
      c.drawRect(r, grad([const Color(0xFFBFE3FF), const Color(0xFFEAF6FF)]));
      _hill(c, s, h * 0.72, const Color(0xFFF2F8FF), 0.35);
      _hill(c, s, h * 0.80, _white, 0.6);
      for (var i = 0; i < 60; i++) {
        final x = rng.nextDouble() * w;
        final y = (rng.nextDouble() * h + t * h * 0.04 * (1 + i % 3)) % h;
        c.drawCircle(Offset(x, y), w * (0.004 + rng.nextDouble() * 0.006), Paint()..color = const Color(0xDDFFFFFF));
      }
    case 'runway':
      c.drawRect(r, grad([const Color(0xFF5E1134), const Color(0xFF8E1F4A)]));
      final fold = Paint()..color = const Color(0x22000000);
      for (var x = 0.0; x < w; x += w * 0.07) {
        c.drawRect(Rect.fromLTWH(x, 0, w * 0.025, h * 0.7), fold);
      }
      final floor = Path()
        ..moveTo(w * 0.35, h * 0.62)
        ..lineTo(w * 0.65, h * 0.62)
        ..lineTo(w * 1.05, h)
        ..lineTo(-w * 0.05, h)
        ..close();
      c.drawRect(Rect.fromLTWH(0, h * 0.62, w, h * 0.38), Paint()..color = const Color(0xFF2B1022));
      c.drawPath(floor, grad([const Color(0xFFF7E6EE), const Color(0xFFFFFFFF)], from: Offset(0, h * 0.62)));
      for (var i = 0; i < 7; i++) {
        final x = w * (0.08 + i * 0.14);
        c.drawCircle(Offset(x, h * 0.05), w * 0.03, Paint()..color = const Color(0xFFFFE9A8));
        c.drawPath(
          Path()
            ..moveTo(x - w * 0.02, h * 0.05)
            ..lineTo(x + w * 0.02, h * 0.05)
            ..lineTo(x + w * 0.12, h * 0.65)
            ..lineTo(x - w * 0.12, h * 0.65)
            ..close(),
          Paint()..color = Color.fromRGBO(255, 230, 160, 0.06 + 0.03 * math.sin(t * 1.5 + i)),
        );
      }
    default: // 'studio'
      c.drawRect(r, grad([const Color(0xFFFFF4F8), const Color(0xFFFFD6E6)]));
      c.drawCircle(
        Offset(w * 0.5, h * 0.42),
        w * 0.6,
        Paint()
          ..shader = Gradient.radial(Offset(w * 0.5, h * 0.42), w * 0.6, [
            const Color(0x99FFFFFF),
            const Color(0x00FFFFFF),
          ]),
      );
      c.drawOval(
        Rect.fromCenter(center: Offset(w * 0.5, h * 0.93), width: w * 1.3, height: h * 0.22),
        Paint()..color = const Color(0xFFF7B8D0),
      );
      for (var i = 0; i < 14; i++) {
        _star(c, Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.7), w * 0.012, const Color(0x88FFFFFF));
      }
  }
}

/// A soft shadow under the doll's feet so she stands on the scene.
void paintFloorShadow(Canvas c, Rect doll) {
  c.drawOval(
    Rect.fromCenter(
      center: Offset(doll.center.dx, doll.bottom - doll.height * 0.012),
      width: doll.width * 0.42,
      height: doll.height * 0.03,
    ),
    Paint()
      ..color = const Color(0x33000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, doll.width * 0.02),
  );
}

void paintFrame(Canvas c, Size s, String id) {
  final w = s.width, h = s.height;
  final rng = math.Random(id.hashCode);
  final edge = w * 0.045;
  switch (id) {
    case 'gold':
      final outer = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = edge
        ..shader = Gradient.linear(
          Offset.zero,
          Offset(w, h),
          const [Color(0xFFFFE7A3), Color(0xFFD99A1E), Color(0xFFFFE7A3), Color(0xFFB87A10)],
          const [0, 0.35, 0.65, 1],
        );
      c.drawRect(Rect.fromLTWH(edge / 2, edge / 2, w - edge, h - edge), outer);
      c.drawRect(
        Rect.fromLTWH(edge * 1.4, edge * 1.4, w - edge * 2.8, h - edge * 2.8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = edge * 0.18
          ..color = const Color(0xFFFFE7A3),
      );
      for (final p in [
        Offset(edge, edge),
        Offset(w - edge, edge),
        Offset(edge, h - edge),
        Offset(w - edge, h - edge),
      ]) {
        c.drawCircle(p, edge * 0.9, Paint()..color = const Color(0xFFF9B934));
        _star(c, p, edge * 0.7, _white);
      }
    case 'hearts':
      _border(c, s, edge * 1.2, const Color(0xFFFFD3E4));
      _alongEdge(
        s,
        edge * 0.6,
        w * 0.075,
        (p, i) => _heart(c, p, edge * 0.75, i.isEven ? const Color(0xFFE8457A) : const Color(0xFFFF8FB8)),
      );
    case 'stars':
      _border(c, s, edge * 1.2, const Color(0xFF3B2A78));
      _alongEdge(
        s,
        edge * 0.6,
        w * 0.07,
        (p, i) => _star(c, p, edge * (0.45 + rng.nextDouble() * 0.3), i % 3 == 0 ? const Color(0xFFF9B934) : _white),
      );
    case 'flowers':
      _border(c, s, edge * 1.1, const Color(0xFFC9F2D8));
      _alongEdge(s, edge * 0.55, w * 0.08, (p, i) => _flower(c, p, edge * 0.42, _bloom[i % _bloom.length]));
    case 'polaroid':
      final photo = photoArea(s, id);
      final paper = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & s)
        ..addRect(photo);
      c.drawPath(paper, Paint()..color = _white);
      c.drawRect(
        photo,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.004
          ..color = const Color(0x22000000),
      );
      for (var i = 0; i < 5; i++) {
        _heart(c, Offset(w * (0.3 + i * 0.1), h - w * 0.13), w * 0.025, _bloom[i % _bloom.length]);
      }
    case 'rainbow':
      const bands = [
        Color(0xFFFF6B6B),
        Color(0xFFFFA94D),
        Color(0xFFFFD43B),
        Color(0xFF69DB7C),
        Color(0xFF4DABF7),
        Color(0xFF9775FA),
      ];
      final bw = edge * 0.32;
      for (var i = 0; i < bands.length; i++) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bw * (i + 0.5), bw * (i + 0.5), w - bw * (2 * i + 1), h - bw * (2 * i + 1)),
            Radius.circular(edge * 1.5),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = bw
            ..color = bands[i],
        );
      }
    default: // 'none'
      return;
  }
}

// ---- little painted things ----------------------------------------------------------------------------------

const _white = Color(0xFFFFFFFF);

const _bloom = [Color(0xFFFF8FB8), Color(0xFFFFD43B), Color(0xFFB38CFF), Color(0xFFFFFFFF), Color(0xFFFF6B6B)];

void _border(Canvas c, Size s, double width, Color color) {
  final p = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & s)
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(width, width, s.width - 2 * width, s.height - 2 * width),
        Radius.circular(width),
      ),
    );
  c.drawPath(p, Paint()..color = color);
}

/// Calls [draw] at points spaced [step] apart around the border, [inset] in from the edge.
void _alongEdge(Size s, double inset, double step, void Function(Offset p, int i) draw) {
  var i = 0;
  for (var x = inset; x <= s.width - inset; x += step) {
    draw(Offset(x, inset), i++);
    draw(Offset(x, s.height - inset), i++);
  }
  for (var y = inset + step; y < s.height - inset; y += step) {
    draw(Offset(inset, y), i++);
    draw(Offset(s.width - inset, y), i++);
  }
}

void _sun(Canvas c, Offset p, double r, Color color) {
  c.drawCircle(
    p,
    r * 1.6,
    Paint()..shader = Gradient.radial(p, r * 1.6, [color.withValues(alpha: 0.5), color.withValues(alpha: 0)]),
  );
  c.drawCircle(p, r, Paint()..color = color);
}

void _cloud(Canvas c, Offset p, double r) {
  final paint = Paint()..color = const Color(0xEEFFFFFF);
  c.drawCircle(p, r * 0.55, paint);
  c.drawCircle(p.translate(-r * 0.55, r * 0.15), r * 0.4, paint);
  c.drawCircle(p.translate(r * 0.55, r * 0.15), r * 0.42, paint);
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTRB(p.dx - r * 0.9, p.dy, p.dx + r * 0.95, p.dy + r * 0.5),
      Radius.circular(r * 0.25),
    ),
    paint,
  );
}

void _hill(Canvas c, Size s, double top, Color color, double phase) {
  final path = Path()..moveTo(0, s.height);
  for (var x = 0.0; x <= s.width; x += s.width / 24) {
    path.lineTo(x, top + math.sin(x / s.width * math.pi * 2 + phase * 6) * s.height * 0.02);
  }
  path
    ..lineTo(s.width, s.height)
    ..close();
  c.drawPath(path, Paint()..color = color);
}

void _flower(Canvas c, Offset p, double r, Color petal) {
  final paint = Paint()..color = petal;
  for (var i = 0; i < 5; i++) {
    final a = i * math.pi * 2 / 5;
    c.drawCircle(p + Offset(math.cos(a), math.sin(a)) * r, r * 0.75, paint);
  }
  c.drawCircle(p, r * 0.6, Paint()..color = const Color(0xFFF9B934));
}

void _star(Canvas c, Offset p, double r, Color color) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final a = -math.pi / 2 + i * math.pi / 5;
    final rr = i.isEven ? r : r * 0.45;
    final q = p + Offset(math.cos(a), math.sin(a)) * rr;
    i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
  }
  c.drawPath(path..close(), Paint()..color = color);
}

void _heart(Canvas c, Offset p, double r, Color color) {
  final path = Path()
    ..moveTo(p.dx, p.dy + r * 0.9)
    ..cubicTo(p.dx - r * 1.4, p.dy - r * 0.1, p.dx - r * 0.7, p.dy - r * 1.1, p.dx, p.dy - r * 0.35)
    ..cubicTo(p.dx + r * 0.7, p.dy - r * 1.1, p.dx + r * 1.4, p.dy - r * 0.1, p.dx, p.dy + r * 0.9)
    ..close();
  c.drawPath(path, Paint()..color = color);
}

void _lollipop(Canvas c, Offset p, double r, Color color) {
  c.drawLine(
    p,
    p.translate(0, r * 2.4),
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = r * 0.18
      ..strokeCap = StrokeCap.round,
  );
  c.drawCircle(p, r, Paint()..color = color);
  final swirl = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * 0.16
    ..color = const Color(0xAAFFFFFF);
  c.drawArc(Rect.fromCircle(center: p, radius: r * 0.65), 0, math.pi * 1.5, false, swirl);
  c.drawArc(Rect.fromCircle(center: p, radius: r * 0.32), math.pi, math.pi * 1.5, false, swirl);
}

void _castle(Canvas c, Size s) {
  final w = s.width, h = s.height;
  final wall = Paint()..color = const Color(0xFFFFF5FB);
  final roof = Paint()..color = const Color(0xFFE8457A);
  final base = h * 0.80;
  c.drawRect(Rect.fromLTRB(w * 0.2, h * 0.48, w * 0.8, base), wall);
  for (final (cx, top, tw) in [(0.2, 0.36, 0.12), (0.8, 0.36, 0.12), (0.5, 0.28, 0.16)]) {
    final x0 = w * (cx - tw / 2), x1 = w * (cx + tw / 2);
    c.drawRect(Rect.fromLTRB(x0, h * top, x1, base), wall);
    c.drawPath(
      Path()
        ..moveTo(x0 - w * 0.015, h * top)
        ..lineTo(w * cx, h * (top - 0.09))
        ..lineTo(x1 + w * 0.015, h * top)
        ..close(),
      roof,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * cx, h * (top + 0.05)), width: w * 0.04, height: h * 0.035),
        Radius.circular(w * 0.02),
      ),
      Paint()..color = const Color(0xFFB08BE8),
    );
  }
  c.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromCenter(center: Offset(w * 0.5, base - h * 0.045), width: w * 0.12, height: h * 0.09),
      topLeft: Radius.circular(w * 0.06),
      topRight: Radius.circular(w * 0.06),
    ),
    Paint()..color = const Color(0xFFB08BE8),
  );
}
