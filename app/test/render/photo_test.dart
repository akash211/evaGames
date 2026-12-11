// Photo Shoot (0.3): every scene and frame paints, the capture is a clean PNG of the requested size with the
// doll on it, and with --dart-define=WRITE_PHOTO=<path> a contact sheet of all scenes x frames is written.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/avatar_painter.dart';
import 'package:fashion_studio/engine/avatar/layer_stack.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:fashion_studio/engine/photo/backdrops.dart';
import 'package:fashion_studio/features/photo/photo_shoot_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show CustomPainter;
import 'package:flutter_test/flutter_test.dart';

const outPath = String.fromEnvironment('WRITE_PHOTO');

Future<ui.Image> _load(String f) async {
  final codec = await ui.instantiateImageCodec(File('assets/$f').readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

Future<ui.Image> _decode(Uint8List png) async => (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;

Future<ui.Color> _pixel(ui.Image img, int x, int y) async {
  final d = (await img.toByteData())!;
  final i = (y * img.width + x) * 4;
  return ui.Color.fromARGB(d.getUint8(i + 3), d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2));
}

void main() {
  test('8 scenes and 6 frames (+ none), ids unique', () {
    expect(backdrops.length, 8);
    expect(photoFrames.where((f) => f.id != 'none').length, 6);
    expect({for (final b in backdrops) b.id}.length, backdrops.length);
    expect({for (final f in photoFrames) f.id}.length, photoFrames.length);
  });

  testWidgets('capture is a clean PNG of the doll on each scene', (tester) async {
    await tester.runAsync(() async {
      final catalog = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
      final hair = catalog.items.firstWhere((i) => i.slot == Slot.hair && i.id == 'hair_bob_wavy');
      final images = <String, ui.Image>{};
      for (final f in {catalog.base.file, ...hair.parts.map((p) => p.file)}) {
        images[f] = await _load(f);
      }
      final clock = ValueNotifier<double>(1);
      AvatarPainter doll({bool closeUp = false}) => AvatarPainter(
        layers: buildLayers(catalog, Look({Slot.hair: hair.id})),
        images: images,
        clock: clock,
        view: closeUp ? const ui.Rect.fromLTWH(300, 120, 420, 700) : const ui.Rect.fromLTWH(100, 40, 824, 1990),
      );
      const size = ui.Size(270, 480);
      final tops = <int>{};
      for (final b in backdrops) {
        final png = await capturePhoto(PhotoSpec(backdrop: b.id), doll(), size: size);
        final img = await _decode(png);
        expect((img.width, img.height), (270, 480));
        tops.add((await _pixel(img, 5, 5)).toARGB32());
        img.dispose();
      }
      expect(tops.length, greaterThanOrEqualTo(7), reason: 'scenes look different');

      // the doll covers the middle of the stage: blank-scene vs doll differ there
      final withDoll = await _decode(await capturePhoto(const PhotoSpec(), doll(), size: size));
      final empty = await _decode(await capturePhoto(const PhotoSpec(), _Nothing(), size: size));
      expect(await _pixel(withDoll, 135, 200), isNot(await _pixel(empty, 135, 200)));

      if (outPath.isNotEmpty) {
        const cw = 180.0, ch = 320.0;
        final frames = photoFrames;
        final rec = ui.PictureRecorder();
        final canvas = ui.Canvas(rec);
        for (var r = 0; r < backdrops.length; r++) {
          for (var c = 0; c < frames.length + 1; c++) {
            canvas.save();
            canvas.translate(c * cw, r * ch);
            canvas.clipRect(const ui.Rect.fromLTWH(0, 0, cw, ch));
            final spec = c < frames.length
                ? PhotoSpec(backdrop: backdrops[r].id, frame: frames[c].id)
                : PhotoSpec(backdrop: backdrops[r].id, closeUp: true);
            paintPhoto(canvas, const ui.Size(cw, ch), spec, doll(closeUp: spec.closeUp));
            canvas.restore();
          }
        }
        final sheet = await rec.endRecording().toImage(
          (cw * (frames.length + 1)).round(),
          (ch * backdrops.length).round(),
        );
        File(outPath).writeAsBytesSync((await sheet.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
    });
  });
}

class _Nothing extends CustomPainter {
  @override
  void paint(ui.Canvas canvas, ui.Size size) {}
  @override
  bool shouldRepaint(_Nothing old) => false;
}
