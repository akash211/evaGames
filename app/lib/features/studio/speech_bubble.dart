import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// A soft speech bubble near the avatar's head. Shows every spoken line (also with the voice muted).
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.text});

  final ValueListenable<String?> text;

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.sizeOf(context).width * 0.5;
    return ValueListenableBuilder<String?>(
      valueListenable: text,
      builder: (context, line, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(scale: anim, alignment: Alignment.bottomLeft, child: child),
        ),
        child: line == null
            ? const SizedBox.shrink()
            : ConstrainedBox(
                key: ValueKey(line),
                constraints: BoxConstraints(maxWidth: maxW),
                child: CustomPaint(
                  painter: _BubblePainter(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 26),
                    child: Text(
                      line,
                      key: const Key('speech_bubble'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Palette.plumInk,
                        height: 1.15,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const tail = 14.0;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height - tail),
      const Radius.circular(22),
    );
    final path = Path()
      ..addRRect(body)
      ..moveTo(22, size.height - tail - 1)
      ..quadraticBezierTo(14, size.height - 2, 4, size.height)
      ..quadraticBezierTo(30, size.height - 4, 42, size.height - tail - 1)
      ..close();
    canvas.drawShadow(path, Palette.amethyst.withValues(alpha: 0.5), 6, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Palette.blushMist],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFFF6B8CD),
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) => false;
}
