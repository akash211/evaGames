import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/catalog.dart';

/// A round, glossy "turn her around" button (>= 56 dp) with a painted curved arrow.
class RotateButton extends StatelessWidget {
  const RotateButton({super.key, required this.clockwise, required this.onTap, this.size = 64});

  /// true: the arrow curls to the right.
  final bool clockwise;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: clockwise ? 'Turn right' : 'Turn left',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              center: Alignment(-0.3, -0.45),
              colors: [Color(0xFFFFFFFF), Color(0xFFFCE4F1), Color(0xFFF4C6E0)],
              stops: [0, 0.55, 1],
            ),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(color: Palette.amethyst.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4)),
            ],
          ),
          child: CustomPaint(painter: _ArrowPainter(clockwise)),
        ),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter(this.clockwise);
  final bool clockwise;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.26;
    if (!clockwise) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    // a 3/4 circle arc ending in an arrow head, like turning around
    const start = math.pi * 0.85, sweep = math.pi * 1.35;
    final rect = Rect.fromCircle(center: c, radius: r);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.11;
    canvas.drawArc(
      rect.shift(const Offset(0, 1.5)),
      start,
      sweep,
      false,
      stroke..color = Palette.deepRuby.withValues(alpha: 0.35),
    );
    stroke.shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFF8DB5), Palette.rubyPink, Palette.amethyst],
    ).createShader(rect.inflate(6));
    canvas.drawArc(rect, start, sweep, false, stroke);
    final end = start + sweep;
    final tip = c + Offset(math.cos(end), math.sin(end)) * r;
    final tangent = Offset(-math.sin(end), math.cos(end)); // direction of travel
    final normal = Offset(math.cos(end), math.sin(end));
    final h = size.width * 0.17;
    final head = Path()
      ..moveTo(tip.dx + tangent.dx * h, tip.dy + tangent.dy * h)
      ..lineTo(tip.dx + normal.dx * h * 0.85, tip.dy + normal.dy * h * 0.85)
      ..lineTo(tip.dx - normal.dx * h * 0.85, tip.dy - normal.dy * h * 0.85)
      ..close();
    canvas.drawPath(head, Paint()..color = Palette.amethyst);
    // sparkle highlight on the arc
    canvas.drawCircle(
      c + Offset(math.cos(start + 0.5), math.sin(start + 0.5)) * r,
      size.width * 0.03,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.clockwise != clockwise;
}

/// Eight little dots under the doll: which way she is facing. Missing views are faint.
class ViewDots extends StatelessWidget {
  const ViewDots({super.key, required this.view, required this.available});

  final String view;
  final Set<String> available;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final v in kViews)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: v == view ? 18 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: v == view
                  ? Palette.rubyPink
                  : available.contains(v)
                  ? Palette.amethyst.withValues(alpha: 0.45)
                  : Palette.amethyst.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}
