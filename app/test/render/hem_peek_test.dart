// Footwear peek (0.3): lifting a long dress's hem shows the shoes under it, then it settles back.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/avatar_painter.dart';
import 'package:fashion_studio/engine/avatar/layer_stack.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const outPath = String.fromEnvironment('WRITE_HEM');

void main() {
  test('hem lift curve: up, hold, settle', () {
    const h = HemLift('d', 10, 100);
    expect(h.at(9), 0);
    expect(h.at(10.4), 100);
    expect(h.at(10 + HemLift.fall), 0);
    expect(h.at(10.75), inExclusiveRange(0, 100));
  });

  testWidgets('a lifted ballgown shows the shoes', (tester) async {
    await tester.runAsync(() async {
      final catalog = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
      const dress = 'we_dress_ballgown_lavender', shoes = 'we_shoes_sneakers_pink';
      final look = Look({Slot.hair: 'hair_bob_wavy', Slot.dress: dress, Slot.shoes: shoes});
      final images = <String, ui.Image>{};
      for (final f in {catalog.base.file, for (final id in look.equipped.values) ...catalog.byId(id)!.parts.map((p) => p.file)}) {
        final codec = await ui.instantiateImageCodec(File('assets/$f').readAsBytesSync());
        images[f] = (await codec.getNextFrame()).image;
      }
      const w = 300.0, h = 600.0;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, w * 2, h), ui.Paint()..color = const ui.Color(0xFFFFF7F2));
      final clock = ValueNotifier<double>(1.4);
      final b = catalog.byId(dress)!.bounds;
      for (final (k, hem) in [(0, null), (1, HemLift(dress, 1.0, b.height * 0.08))]) {
        canvas.save();
        canvas.translate(w * k, 0);
        AvatarPainter(
          layers: buildLayers(catalog, look),
          images: images,
          clock: clock,
          view: const ui.Rect.fromLTWH(40, 40, 944, 1980),
          hem: hem,
        ).paint(canvas, const ui.Size(w, h));
        canvas.restore();
      }
      final sheet = await recorder.endRecording().toImage((w * 2).toInt(), h.toInt());
      final bytes = (await sheet.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      var changed = 0;
      for (var y = 520; y < 600; y += 2) {
        for (var x = 0; x < w; x += 2) {
          final a = (y * sheet.width + x) * 4, c = (y * sheet.width + w.toInt() + x) * 4;
          if ((bytes.getUint8(a) - bytes.getUint8(c)).abs() + (bytes.getUint8(a + 1) - bytes.getUint8(c + 1)).abs() > 30) changed++;
        }
      }
      expect(changed, greaterThan(100), reason: 'the hem lift should change the feet area');
      if (outPath.isNotEmpty) {
        File(outPath).writeAsBytesSync((await sheet.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
    });
  });
}
