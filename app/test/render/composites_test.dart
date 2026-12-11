// Renders every outfit through the real AvatarPainter, off screen. Checks that the avatar is drawn (not blank)
// and, with --dart-define=WRITE_COMPOSITES=<path>, writes a contact sheet PNG for review.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/avatar_painter.dart';
import 'package:fashion_studio/engine/avatar/layer_stack.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const outPath = String.fromEnvironment('WRITE_COMPOSITES');

void main() {
  testWidgets('every outfit renders a non-blank avatar', (tester) async {
    await tester.runAsync(() async {
      final catalog = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
      final images = <String, ui.Image>{};
      for (final f in {catalog.base.file, for (final i in catalog.items) ...i.parts.map((p) => p.file)}) {
        final codec = await ui.instantiateImageCodec(File('assets/$f').readAsBytesSync());
        images[f] = (await codec.getNextFrame()).image;
      }
      final hairs = catalog.items.where((i) => i.slot == Slot.hair).toList();
      final dresses = catalog.items.where((i) => i.slot == Slot.dress).toList();
      final looks = <Look>[
        for (final h in hairs) Look({Slot.hair: h.id}),
        for (var k = 0; k < dresses.length; k++)
          Look({Slot.hair: hairs[k % hairs.length].id, Slot.dress: dresses[k].id}),
      ];

      const w = 300.0, h = 600.0;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(ui.Rect.fromLTWH(0, 0, w * looks.length, h), ui.Paint()..color = const ui.Color(0xFFFFF7F2));
      final clock = ValueNotifier<double>(0);
      for (var k = 0; k < looks.length; k++) {
        canvas.save();
        canvas.translate(w * k, 0);
        AvatarPainter(
          layers: buildLayers(catalog, looks[k]),
          images: images,
          clock: clock,
          view: const ui.Rect.fromLTWH(40, 40, 944, 1980),
        ).paint(canvas, const ui.Size(w, h));
        canvas.restore();
      }
      final sheet = await recorder.endRecording().toImage((w * looks.length).toInt(), h.toInt());
      final bytes = (await sheet.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      // each panel must contain plenty of non-background pixels
      for (var k = 0; k < looks.length; k++) {
        var drawn = 0;
        for (var y = 0; y < h; y += 4) {
          for (var x = (w * k).toInt(); x < w * (k + 1); x += 4) {
            final o = (y * sheet.width + x) * 4;
            if (bytes.getUint8(o) < 230 || bytes.getUint8(o + 2) < 220) drawn++;
          }
        }
        expect(drawn, greaterThan(1500), reason: 'look ${looks[k]} looks blank');
      }
      if (outPath.isNotEmpty) {
        final png = (await sheet.toByteData(format: ui.ImageByteFormat.png))!;
        File(outPath).writeAsBytesSync(png.buffer.asUint8List());
      }
    });
  });
}
