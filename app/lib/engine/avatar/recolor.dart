import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint;

/// Gradient-map recolouring of skin and hair (ARCHITECTURE 4.4).
///
/// Every recolourable layer comes with a region map of the same size (R = skin, G = hair, B = lashes and
/// brows); hairstyle parts are hair everywhere. For each pixel, with Y its brightness:
///   src = source palette at Y (the painted colour), dst = target palette at Y (the wanted colour)
///   out = dst * (1 + detail * (rgb / src - 1))   (skin: detail 1, i.e. rgb * dst / src; hair: detail 0.5)
/// so shading, the rosy cheeks and the lip tint survive; lashes/brows only ever darken. Pixels outside the
/// regions (innerwear, eye whites, iris) are returned unchanged.
///
/// The GPU path is shaders/recolor.frag; [recolorPixels] is the same maths on the CPU, used as the fallback
/// when the shader cannot run and by the tests. tools/assets/recolor.py is the reference for both.
class RecolorJob {
  const RecolorJob({
    required this.image,
    required this.region,
    required this.skinSrc,
    required this.skinDst,
    required this.hairSrc,
    required this.hairDst,
  });

  final ui.Image image;

  /// null: the whole layer is hair.
  final ui.Image? region;
  final ui.Image skinSrc, skinDst, hairSrc, hairDst;
}

abstract class Recolorer {
  String get kind;
  Future<ui.Image> recolor(RecolorJob job);
}

const _luma = (0.299, 0.587, 0.114);
const skinDetail = 1.0;
const hairDetail = 0.5;

/// GPU path: draws the layer once through the fragment shader into a new image.
class ShaderRecolorer implements Recolorer {
  ShaderRecolorer._(this._program, this._dummy);

  final ui.FragmentProgram _program;
  final ui.Image _dummy;

  @override
  String get kind => 'shader';

  static Future<ShaderRecolorer> load() async {
    final program = await ui.FragmentProgram.fromAsset('shaders/recolor.frag');
    final dummy = await _imageFromPixels(Uint8List.fromList([0, 255, 0, 255]), 1, 1);
    return ShaderRecolorer._(program, dummy);
  }

  @override
  Future<ui.Image> recolor(RecolorJob job) async {
    final w = job.image.width, h = job.image.height;
    final shader = _program.fragmentShader()
      ..setFloat(0, w.toDouble())
      ..setFloat(1, h.toDouble())
      ..setFloat(2, job.region == null ? 1 : 0)
      ..setImageSampler(0, job.image)
      ..setImageSampler(1, job.region ?? _dummy)
      ..setImageSampler(2, job.skinSrc, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(3, job.skinDst, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(4, job.hairSrc, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(5, job.hairDst, filterQuality: ui.FilterQuality.low);
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..shader = shader);
    final pic = rec.endRecording();
    final out = await pic.toImage(w, h);
    pic.dispose();
    shader.dispose();
    return out;
  }
}

/// CPU path: identical maths on straight-alpha RGBA bytes.
class CpuRecolorer implements Recolorer {
  @override
  String get kind => 'cpu';

  @override
  Future<ui.Image> recolor(RecolorJob job) async {
    final w = job.image.width, h = job.image.height;
    final px = await _bytes(job.image);
    final out = recolorPixels(
      px,
      job.region == null ? null : await _bytes(job.region!),
      skinSrc: await _bytes(job.skinSrc),
      skinDst: await _bytes(job.skinDst),
      hairSrc: await _bytes(job.hairSrc),
      hairDst: await _bytes(job.hairDst),
    );
    return _imageFromPixels(out, w, h);
  }
}

Future<Uint8List> _bytes(ui.Image im) async =>
    (await im.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();

Future<ui.Image> _imageFromPixels(Uint8List px, int w, int h) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}

/// Recolours straight-alpha RGBA [pixels] (returns a new buffer). [region]: RGBA region map of the same size
/// (R skin, G hair, B lashes), or null when everything is hair. Palettes: 256x1 RGBA.
Uint8List recolorPixels(
  Uint8List pixels,
  Uint8List? region, {
  required Uint8List skinSrc,
  required Uint8List skinDst,
  required Uint8List hairSrc,
  required Uint8List hairDst,
}) {
  final out = Uint8List.fromList(pixels);
  final n = pixels.length ~/ 4;
  final rgb = List<double>.filled(3, 0);
  final s = List<double>.filled(3, 0), d = List<double>.filled(3, 0);
  final o = List<double>.filled(3, 0);

  void lookup(Uint8List pal, double y, List<double> res) {
    final idx = (y.clamp(0.0, 1.0)) * 255;
    final i0 = idx.floor().clamp(0, 255);
    final i1 = (i0 + 1).clamp(0, 255);
    final f = idx - i0;
    for (var c = 0; c < 3; c++) {
      res[c] = (pal[i0 * 4 + c] * (1 - f) + pal[i1 * 4 + c] * f) / 255;
    }
  }

  for (var i = 0; i < n; i++) {
    final a = pixels[i * 4 + 3];
    if (a == 0) continue;
    final ws = region == null ? 0.0 : region[i * 4] / 255;
    final wh = region == null ? 1.0 : region[i * 4 + 1] / 255;
    final wl = region == null ? 0.0 : region[i * 4 + 2] / 255;
    if (ws == 0 && wh == 0 && wl == 0) continue;
    for (var c = 0; c < 3; c++) {
      rgb[c] = pixels[i * 4 + c] / 255;
      o[c] = rgb[c];
    }
    final y = rgb[0] * _luma.$1 + rgb[1] * _luma.$2 + rgb[2] * _luma.$3;
    lookup(skinSrc, y, s);
    lookup(skinDst, y, d);
    if (ws > 0) {
      for (var c = 0; c < 3; c++) {
        final v = (d[c] * (1 + skinDetail * (rgb[c] / (s[c] < 1 / 255 ? 1 / 255 : s[c]) - 1))).clamp(0.0, 1.0);
        o[c] += (v - o[c]) * ws;
      }
    }
    if (wl > 0) {
      final ls = s[0] * _luma.$1 + s[1] * _luma.$2 + s[2] * _luma.$3;
      final ld = d[0] * _luma.$1 + d[1] * _luma.$2 + d[2] * _luma.$3;
      final k = (ld / (ls < 1 / 255 ? 1 / 255 : ls)).clamp(0.0, 1.0);
      for (var c = 0; c < 3; c++) {
        o[c] += (rgb[c] * k - o[c]) * wl;
      }
    }
    if (wh > 0) {
      lookup(hairSrc, y, s);
      lookup(hairDst, y, d);
      for (var c = 0; c < 3; c++) {
        final v = (d[c] * (1 + hairDetail * (rgb[c] / (s[c] < 1 / 255 ? 1 / 255 : s[c]) - 1))).clamp(0.0, 1.0);
        o[c] += (v - o[c]) * wh;
      }
    }
    for (var c = 0; c < 3; c++) {
      out[i * 4 + c] = (o[c] * 255).round().clamp(0, 255);
    }
  }
  return out;
}

/// Picks the shader if it loads and renders, else the CPU path (logged once).
Future<Recolorer> loadRecolorer() async {
  try {
    final r = await ShaderRecolorer.load();
    // smoke test: a 1x1 hair pixel must come back
    final probe = await _imageFromPixels(Uint8List.fromList([120, 70, 50, 255]), 1, 1);
    final pal = await _imageFromPixels(
      Uint8List.fromList(List.generate(256 * 4, (i) => i % 4 == 3 ? 255 : i ~/ 4)),
      256,
      1,
    );
    await r.recolor(RecolorJob(image: probe, region: null, skinSrc: pal, skinDst: pal, hairSrc: pal, hairDst: pal));
    debugPrint('recolour: GPU shader');
    return r;
  } catch (e) {
    debugPrint('recolour: shader unavailable ($e), using CPU fallback');
    return CpuRecolorer();
  }
}
