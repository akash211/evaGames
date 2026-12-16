import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../data/catalog.dart';
import '../fx/sparkle_burst.dart';
import '../idle/breathing.dart';
import '../idle/face_animator.dart';
import 'body_warp.dart';
import 'layer_stack.dart';

/// A short spin between two turnaround views: the old view fades out while the new one fades in, and the
/// figure squashes horizontally as if turning (ARCHITECTURE 4.8).
class SpinBlend {
  const SpinBlend({required this.from, required this.start, required this.dir});

  /// Layers of the view being left.
  final List<Layer> from;

  /// Clock time (s) the spin began.
  final double start;

  /// +1 turning clockwise (towards fr, r, ...), -1 the other way.
  final int dir;

  static const duration = 0.24;

  /// 0..1 progress at [t]; 1 when done.
  double progress(double t) => ((t - start) / duration).clamp(0.0, 1.0);
}

/// A hem lift: which item, and how many template px its hem is raised at clock time t.
class HemLift {
  const HemLift(this.itemId, this.start, this.amount);

  final String itemId;
  final double start;

  /// Full lift in template px (~8% of the skirt's height).
  final double amount;

  static const rise = 0.2, hold = 0.6, fall = 0.9;

  /// Up fast with a little overshoot, hold, settle back down.
  double at(double t) {
    final e = t - start;
    if (e <= 0 || e >= fall) return 0;
    if (e < rise) return amount * Curves.easeOutBack.transform(e / rise);
    if (e < hold) return amount;
    return amount * (1 - Curves.easeInOutCubic.transform((e - hold) / (fall - hold)));
  }
}

/// Paints the whole avatar from its sorted layers with one CustomPainter (ARCHITECTURE.md section 4.3),
/// fitted (contain) into the available area, plus the FX overlay on top.
///
/// [clock] drives idle animation and FX: the painter repaints on each tick without rebuilding widgets.
class AvatarPainter extends CustomPainter {
  AvatarPainter({
    required this.layers,
    required this.images,
    required this.clock,
    this.fx,
    this.sparkle,
    this.face,
    this.faceAnimator,
    this.view = const Rect.fromLTWH(0, 0, kTemplateWidth, kTemplateHeight),
    this.spin,
    this.overlayPainter,
    this.viewAt,
    this.hem,
  }) : super(repaint: clock);

  /// Footwear peek (0.3): the item whose lower part is lifted, and the lift (template px) at time t.
  final HemLift? hem;

  /// Animated [view] (e.g. the makeup close-up zoom); null uses [view].
  final Rect Function(double t)? viewAt;

  /// Paints a procedural layer ('makeup', 'stickers') in template space at its place in the stack.
  final void Function(Canvas canvas, String overlay, FaceFrame frame, double t)? overlayPainter;

  final List<Layer> layers;
  final Map<String, ui.Image> images;

  /// Seconds since the studio started.
  final ValueListenable<double> clock;
  final SparkleBurst? fx;
  final ui.Image? sparkle;

  /// Face sub-layers (eyes/mouth states). Null: the base's painted open-eyed smile only.
  final FaceSpec? face;

  /// Blink + reactions; null draws the resting face.
  final FaceAnimator? faceAnimator;

  /// Part of template space to fit on screen.
  final Rect view;

  /// Running view change, if any.
  final SpinBlend? spin;

  final _paint = Paint()..filterQuality = FilterQuality.medium;
  final _fadePaint = Paint()..filterQuality = FilterQuality.medium;

  /// eyes:half is drawn as the closed lids at this opacity over the open eyes (a soft in-between frame).
  static const halfBlinkOpacity = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final view = viewAt?.call(t) ?? this.view;
    final s = (size.width / view.width).clamp(0.0, size.height / view.height);
    final dx = (size.width - view.width * s) / 2 - view.left * s;
    final dy = (size.height - view.height * s) / 2 - view.top * s;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(s);

    final frame = faceAnimator?.frameAt(t) ?? FaceFrame.rest;
    final bounce = faceAnimator?.bounceAt(t) ?? 1.0;

    // idle breathing (+ giggle bounce), anchored at the feet
    canvas.save();
    canvas.translate(feetGround.$1, feetGround.$2);
    canvas.scale(bounce, breathScaleY(t) * bounce);
    canvas.translate(-feetGround.$1, -feetGround.$2);
    final p = spin?.progress(t) ?? 1.0;
    if (p < 1) {
      // squash towards the centre line while turning, crossfade old -> new view
      final squash = 1 - 0.22 * math.sin(math.pi * p);
      canvas.translate(kTemplateWidth / 2, 0);
      canvas.scale(squash, 1);
      canvas.translate(-kTemplateWidth / 2, 0);
      final bounds = Rect.fromLTWH(0, 0, kTemplateWidth, kTemplateHeight);
      final ease = Curves.easeInOut.transform(p);
      canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - ease));
      _drawLayers(canvas, spin!.from, frame);
      canvas.restore();
      canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, ease));
      _drawLayers(canvas, layers, frame);
      canvas.restore();
    } else {
      _drawLayers(canvas, layers, frame);
    }
    canvas.restore();

    if (fx != null && sparkle != null) fx!.paint(canvas, sparkle!, t);
    canvas.restore();
  }

  void _drawLayers(Canvas canvas, List<Layer> layers, FaceFrame frame) {
    for (final layer in layers) {
      if (layer.isOverlay) {
        overlayPainter?.call(canvas, layer.overlay!, frame, clock.value);
        continue;
      }
      var part = layer.part;
      var paint = _paint;
      if (layer.isFace) {
        final resolved = _facePart(layer.faceChannel!, frame);
        if (resolved == null) continue;
        part = resolved.$1;
        if (resolved.$2 < 1) paint = _fadePaint..color = Color.fromRGBO(0, 0, 0, resolved.$2);
      }
      final img = images[part.file];
      if (img == null) continue;
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final lift = (hem != null && layer.itemId == hem!.itemId && !layer.flip) ? hem!.at(clock.value) : 0.0;
      if (lift > 0.5) {
        // squash the skirt's lower part upwards so the new shoes peek out under the hem
        final r = part.rect;
        final cut = 0.55;
        final sy = img.height * cut, dy = r.top + r.height * cut;
        canvas.drawImageRect(img, Rect.fromLTRB(0, 0, src.width, sy), Rect.fromLTRB(r.left, r.top, r.right, dy), paint);
        // the lower slice starts 1.5 px higher so no seam shows between the two
        canvas.drawImageRect(
          img,
          Rect.fromLTRB(0, sy - 1.5, src.width, src.height),
          Rect.fromLTRB(r.left, dy - 1.5, r.right, r.bottom - lift),
          paint,
        );
        continue;
      }
      if (layer.bend != null) {
        _drawBent(canvas, img, part, layer.bend!, paint);
        continue;
      }
      if (layer.flip) {
        canvas.save();
        canvas.translate(kTemplateWidth, 0);
        canvas.scale(-1, 1);
        canvas.drawImageRect(img, src, part.rect, paint);
        canvas.restore();
      } else {
        canvas.drawImageRect(img, src, part.rect, paint);
      }
    }
  }

  /// Bend meshes by part file and target body (the mesh depends only on the part's rect and the two bodies).
  static final _meshes = <String, ui.Vertices>{};

  /// Draws [part] bent from bend.from onto bend.to (ARCHITECTURE 4.10): a joint-line mesh sampling the image.
  void _drawBent(Canvas canvas, ui.Image img, PartSpec part, ({BodySpec from, BodySpec to}) bend, Paint paint) {
    final r = part.rect;
    final key = '${part.file}|${bend.from.id}>${bend.to.id}';
    final v = _meshes.putIfAbsent(key, () {
      final m = bendMesh(bend.from, bend.to, r, cols: 16, rowsBetween: 3);
      // texture coordinates in image pixels
      final sx = img.width / r.width, sy = img.height / r.height;
      return ui.Vertices(
        ui.VertexMode.triangles,
        m.positions,
        textureCoordinates: [for (final t in m.texCoords) Offset((t.dx - r.left) * sx, (t.dy - r.top) * sy)],
        indices: m.indices,
      );
    });
    final shader = ui.ImageShader(img, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage,
        filterQuality: FilterQuality.medium);
    final p = Paint()
      ..shader = shader
      ..color = paint.color
      ..filterQuality = FilterQuality.medium;
    canvas.drawVertices(v, BlendMode.srcOver, p);
  }

  /// The face sub-layer (and its opacity) for [channel] in [frame]; null when the base already shows it.
  (PartSpec, double)? _facePart(String channel, FaceFrame frame) {
    final f = face;
    if (f == null) return null;
    if (channel == 'eyes') {
      return switch (frame.eyes) {
        EyeState.open => null,
        EyeState.half => _with(f.part('eyes', 'closed'), halfBlinkOpacity),
        EyeState.closed => _with(f.part('eyes', 'closed'), 1),
        EyeState.giggle => _with(f.part('eyes', 'giggle'), 1),
      };
    }
    return switch (frame.mouth) {
      MouthState.smile => null,
      MouthState.bigsmile => _with(f.part('mouth', 'bigsmile'), 1),
      MouthState.giggle => _with(f.part('mouth', 'giggle'), 1),
    };
  }

  static (PartSpec, double)? _with(PartSpec? p, double o) => p == null ? null : (p, o);

  @override
  bool shouldRepaint(AvatarPainter old) =>
      !identical(old.layers, layers) ||
      !identical(old.images, images) ||
      old.sparkle != sparkle ||
      !identical(old.spin, spin);
}
