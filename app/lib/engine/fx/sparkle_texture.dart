import 'dart:math' as math;
import 'dart:ui' as ui;

/// A soft, painted-looking four-point sparkle, built only from radial gradients (no flat shapes):
/// a warm glow, two long soft rays, two short diagonal rays and a bright core.
/// White, so particles can be tinted with [ui.BlendMode.modulate] in drawAtlas.
Future<ui.Image> buildSparkleTexture({int size = 128}) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final c = ui.Offset(size / 2, size / 2);
  final r = size / 2;

  void glow(double radius, List<ui.Color> colors, List<double> stops) {
    final paint = ui.Paint()..shader = ui.Gradient.radial(ui.Offset.zero, radius, colors, stops);
    canvas.drawCircle(ui.Offset.zero, radius, paint);
  }

  canvas.translate(c.dx, c.dy);
  // outer glow
  glow(r * 0.62, const [ui.Color(0x66FFFFFF), ui.Color(0x22FFFFFF), ui.Color(0x00FFFFFF)], const [0, 0.45, 1]);
  // long rays: a radial gradient squashed into a thin soft streak
  for (final angle in [0.0, math.pi / 2]) {
    canvas.save();
    canvas.rotate(angle);
    canvas.scale(1, 0.085);
    glow(r, const [ui.Color(0xFFFFFFFF), ui.Color(0x99FFFFFF), ui.Color(0x00FFFFFF)], const [0, 0.35, 1]);
    canvas.restore();
  }
  // short diagonal rays
  for (final angle in [math.pi / 4, -math.pi / 4]) {
    canvas.save();
    canvas.rotate(angle);
    canvas.scale(1, 0.07);
    glow(r * 0.5, const [ui.Color(0xCCFFFFFF), ui.Color(0x44FFFFFF), ui.Color(0x00FFFFFF)], const [0, 0.4, 1]);
    canvas.restore();
  }
  // hot core
  glow(r * 0.16, const [ui.Color(0xFFFFFFFF), ui.Color(0xCCFFFFFF), ui.Color(0x00FFFFFF)], const [0, 0.5, 1]);
  return recorder.endRecording().toImage(size, size);
}
