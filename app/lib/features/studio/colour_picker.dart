import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// A colour as the kid picker sees it: a hue (0..360) and a tone (0 deep .. 0.5 pure .. 1 pastel).
@immutable
class PickerColour {
  const PickerColour(this.hue, this.tone);

  final double hue;
  final double tone;

  Color get color => colourAt(hue, tone);

  /// Deep shades on the left, the pure colour in the middle, soft pastels on the right.
  static Color colourAt(double hue, double tone) {
    final pure = HSVColor.fromAHSV(1, hue % 360, 0.88, 1).toColor();
    if (tone <= 0.5) {
      return HSVColor.fromAHSV(1, hue % 360, 0.9, 0.28 + 0.72 * (tone / 0.5)).toColor();
    }
    return Color.lerp(pure, Colors.white, (tone - 0.5) / 0.5 * 0.82)!;
  }

  /// Nearest picker position for any colour (swatches set the colour directly; this only moves the thumbs).
  factory PickerColour.of(Color c) {
    final hsv = HSVColor.fromColor(c);
    final tone = hsv.saturation < 0.5 && hsv.value > 0.8
        ? 0.5 + (1 - hsv.saturation / 0.88).clamp(0.0, 1.0) * 0.5
        : (hsv.value - 0.28) / 0.72 * 0.5;
    return PickerColour(hsv.hue, tone.clamp(0.0, 1.0));
  }
}

/// A big draggable strip with a round thumb of at least [Sizes.minTap] (kid fingers). [gradient] paints the
/// track; [value] is 0..1; [thumbColour] fills the thumb.
class ColourStrip extends StatelessWidget {
  const ColourStrip({
    super.key,
    required this.colours,
    required this.value,
    required this.thumbColour,
    required this.onChanged,
    this.onEnd,
    this.semanticsLabel = 'Colour',
  });

  final List<Color> colours;
  final double value;
  final Color thumbColour;
  final ValueChanged<double> onChanged;
  final VoidCallback? onEnd;
  final String semanticsLabel;

  static const thumb = Sizes.minTap;
  static const track = 30.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        double at(double dx) => ((dx - thumb / 2) / (w - thumb)).clamp(0.0, 1.0);
        return Semantics(
          slider: true,
          label: semanticsLabel,
          value: '${(value * 100).round()}%',
          onIncrease: () => onChanged((value + 0.05).clamp(0, 1)),
          onDecrease: () => onChanged((value - 0.05).clamp(0, 1)),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => onChanged(at(d.localPosition.dx)),
            onTapUp: (_) => onEnd?.call(),
            onHorizontalDragUpdate: (d) => onChanged(at(d.localPosition.dx)),
            onHorizontalDragEnd: (_) => onEnd?.call(),
            child: SizedBox(
              height: thumb,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: thumb / 2 - track / 2,
                    right: thumb / 2 - track / 2,
                    top: (thumb - track) / 2,
                    height: track,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(track / 2),
                        gradient: LinearGradient(colors: colours),
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Palette.amethyst.withValues(alpha: 0.2),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: value * (w - thumb),
                    top: 0,
                    child: Container(
                      width: thumb,
                      height: thumb,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: thumbColour,
                        border: Border.all(color: Colors.white, width: 5),
                        boxShadow: [
                          BoxShadow(
                            color: Palette.plumInk.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Hue strip + tone strip + a row of quick swatches. Drags update live ([onChanged]); a finished drag or a
/// swatch tap calls [onCommit] (the studio plays the brush sweep then).
class KidColourPicker extends StatelessWidget {
  const KidColourPicker({
    super.key,
    required this.value,
    required this.current,
    required this.swatches,
    required this.onChanged,
    required this.onCommit,
  });

  final PickerColour value;

  /// The colour actually applied (a swatch may sit between picker positions).
  final Color current;
  final List<Color> swatches;
  final void Function(PickerColour p, Color c) onChanged;
  final void Function(Color c) onCommit;

  static final _hues = [for (var h = 0; h <= 360; h += 30) HSVColor.fromAHSV(1, h.toDouble(), 0.88, 1).toColor()];

  @override
  Widget build(BuildContext context) {
    final tones = [for (var i = 0; i <= 8; i++) PickerColour.colourAt(value.hue, i / 8)];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ColourStrip(
          key: const Key('hue_strip'),
          semanticsLabel: 'Colour',
          colours: _hues,
          value: value.hue / 360,
          thumbColour: PickerColour.colourAt(value.hue, 0.5),
          onChanged: (v) {
            final p = PickerColour(v * 360, value.tone);
            onChanged(p, p.color);
          },
          onEnd: () => onCommit(value.color),
        ),
        const SizedBox(height: 6),
        ColourStrip(
          key: const Key('tone_strip'),
          semanticsLabel: 'Dark or light',
          colours: tones,
          value: value.tone,
          thumbColour: current,
          onChanged: (v) {
            final p = PickerColour(value.hue, v);
            onChanged(p, p.color);
          },
          onEnd: () => onCommit(value.color),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            itemCount: swatches.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final c = swatches[i];
              final on = c.toARGB32() == current.toARGB32();
              return Semantics(
                button: true,
                selected: on,
                label: 'Colour ${i + 1}',
                child: GestureDetector(
                  key: Key('quick_$i'),
                  onTap: () {
                    onChanged(PickerColour.of(c), c);
                    onCommit(c);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: const Alignment(-0.3, -0.35),
                        colors: [Color.lerp(c, Colors.white, 0.45)!, c, Color.lerp(c, Colors.black, 0.15)!],
                        stops: const [0, 0.55, 1],
                      ),
                      border: Border.all(color: on ? Palette.rubyPink : Colors.white, width: on ? 4 : 3),
                      boxShadow: [
                        BoxShadow(
                          color: Palette.amethyst.withValues(alpha: 0.22),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: on
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 26,
                            shadows: [Shadow(blurRadius: 4)],
                          )
                        : null,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Small painted pictograms for the makeup subsections (no Material glyphs on the kid-facing chips).
class MakeupIconPainter extends CustomPainter {
  MakeupIconPainter(this.kind, this.colour);

  final String kind;
  final Color colour;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final ink = Paint()
      ..color = Palette.plumInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.05
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = colour;
    Path eye() => Path()
      ..moveTo(w * 0.12, h * 0.55)
      ..quadraticBezierTo(w * 0.5, h * 0.18, w * 0.88, h * 0.55)
      ..quadraticBezierTo(w * 0.5, h * 0.86, w * 0.12, h * 0.55);
    switch (kind) {
      case 'lipstick':
        c.drawRRect(
          RRect.fromLTRBR(w * 0.35, h * 0.5, w * 0.65, h * 0.9, Radius.circular(w * 0.05)),
          Paint()..color = Palette.topazGold,
        );
        c.drawPath(
          Path()
            ..moveTo(w * 0.38, h * 0.5)
            ..lineTo(w * 0.38, h * 0.22)
            ..quadraticBezierTo(w * 0.5, h * 0.08, w * 0.62, h * 0.18)
            ..lineTo(w * 0.62, h * 0.5)
            ..close(),
          fill,
        );
      case 'gloss':
        c.drawPath(
          Path()
            ..moveTo(w * 0.5, h * 0.1)
            ..quadraticBezierTo(w * 0.85, h * 0.55, w * 0.5, h * 0.88)
            ..quadraticBezierTo(w * 0.15, h * 0.55, w * 0.5, h * 0.1)
            ..close(),
          fill,
        );
        c.drawCircle(Offset(w * 0.42, h * 0.55), w * 0.08, Paint()..color = Colors.white);
      case 'blush':
        c.drawCircle(Offset(w * 0.3, h * 0.55), w * 0.2, fill);
        c.drawCircle(Offset(w * 0.7, h * 0.55), w * 0.2, fill);
      case 'liner':
        c.drawPath(eye(), ink);
        c.drawPath(
          Path()
            ..moveTo(w * 0.12, h * 0.55)
            ..quadraticBezierTo(w * 0.5, h * 0.18, w * 0.88, h * 0.55)
            ..lineTo(w * 0.97, h * 0.35),
          ink
            ..color = colour
            ..strokeWidth = w * 0.09,
        );
      case 'lashes':
        c.drawPath(eye(), ink);
        for (var i = 0; i < 5; i++) {
          final x = w * (0.25 + i * 0.125);
          c.drawLine(Offset(x, h * 0.33), Offset(x + (i - 2) * w * 0.04, h * 0.12), ink..color = colour);
        }
      case 'eyeshadow':
        c.drawRRect(
          RRect.fromLTRBR(w * 0.1, h * 0.25, w * 0.9, h * 0.75, Radius.circular(w * 0.12)),
          Paint()..color = Colors.white,
        );
        for (var i = 0; i < 3; i++) {
          c.drawCircle(
            Offset(w * (0.27 + i * 0.23), h * 0.5),
            w * 0.1,
            Paint()
              ..color = HSVColor.fromColor(colour).withHue((HSVColor.fromColor(colour).hue + i * 40) % 360).toColor(),
          );
        }
      case 'highlight':
        c.drawCircle(
          Offset(w * 0.5, h * 0.5),
          w * 0.3,
          Paint()
            ..shader = RadialGradient(colors: [Colors.white, colour.withValues(alpha: 0)])
                .createShader(Rect.fromCircle(center: Offset(w * 0.5, h * 0.5), radius: w * 0.3)),
        );
        c.drawCircle(
          Offset(w * 0.5, h * 0.5),
          w * 0.3,
          ink
            ..color = Palette.topazGold
            ..strokeWidth = w * 0.04,
        );
      case 'shimmer':
        for (final (x, y, r) in [(0.35, 0.4, 0.18), (0.7, 0.62, 0.12), (0.68, 0.25, 0.08)]) {
          final p = Path();
          for (var i = 0; i < 8; i++) {
            final a = i * math.pi / 4;
            final rr = (i.isEven ? r : r * 0.3) * w;
            final q = Offset(x * w + math.cos(a) * rr, y * h + math.sin(a) * rr);
            i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
          }
          c.drawPath(p..close(), Paint()..color = Palette.topazGold);
        }
      default: // gems
        c.drawPath(
          Path()
            ..moveTo(w * 0.5, h * 0.88)
            ..lineTo(w * 0.12, h * 0.4)
            ..lineTo(w * 0.3, h * 0.18)
            ..lineTo(w * 0.7, h * 0.18)
            ..lineTo(w * 0.88, h * 0.4)
            ..close(),
          fill,
        );
        c.drawLine(
          Offset(w * 0.12, h * 0.4),
          Offset(w * 0.88, h * 0.4),
          ink
            ..color = Colors.white
            ..strokeWidth = w * 0.04,
        );
    }
  }

  @override
  bool shouldRepaint(MakeupIconPainter old) => old.kind != kind || old.colour != colour;
}
