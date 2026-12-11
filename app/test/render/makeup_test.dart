// Renders makeup looks on the face through the real AvatarPainter + makeup painter, off screen. Checks that each
// makeup kind changes pixels in its region and, with --dart-define=WRITE_MAKEUP=<path>, writes a sheet PNG.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/avatar_painter.dart';
import 'package:fashion_studio/engine/avatar/layer_stack.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:fashion_studio/engine/makeup/face_geometry.dart';
import 'package:fashion_studio/engine/makeup/makeup_painter.dart';
import 'package:fashion_studio/engine/makeup/makeup_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const outPath = String.fromEnvironment('WRITE_MAKEUP');

Future<ui.Image> _load(String f) async {
  final codec = await ui.instantiateImageCodec(File('assets/$f').readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

void main() {
  test('makeup state round-trips through JSON', () {
    final s = MakeupState.none
        .put(MakeupKind.lipstick, const MakeupLayer(color: ui.Color(0xFFE8457A), size: 2))
        .put(MakeupKind.liner, const MakeupLayer(color: ui.Color(0xFF1E1420), style: 'wing'));
    expect(MakeupState.fromJson(s.toJson()), s);
    expect(s.remove(MakeupKind.lipstick)[MakeupKind.lipstick], isNull);
  });

  testWidgets('every makeup kind tints its region', (tester) async {
    await tester.runAsync(() async {
      final catalog = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
      final geo = FaceGeometry.fromJson(File('assets/makeup/face_geometry.json').readAsStringSync());
      final images = <String, ui.Image>{};
      final hair = catalog.items.firstWhere((i) => i.slot == Slot.hair && i.id == 'hair_bob_wavy');
      for (final f in {catalog.base.file, ...hair.parts.map((p) => p.file)}) {
        images[f] = await _load(f);
      }
      final masks = {for (final f in geo.maskFiles) f: await _load(f)};
      final look = Look({Slot.hair: hair.id});
      final full = MakeupState({
        MakeupKind.highlight: const MakeupLayer(color: ui.Color(0xFFFFF4E6), size: 2),
        MakeupKind.blush: const MakeupLayer(color: ui.Color(0xFFFF8FA3)),
        MakeupKind.eyeshadow: const MakeupLayer(color: ui.Color(0xFFC7A6F0), size: 1, style: 'sparkle'),
        MakeupKind.liner: const MakeupLayer(color: ui.Color(0xFF1E1420), style: 'wing'),
        MakeupKind.lashes: const MakeupLayer(color: ui.Color(0xFF1E1420), style: 'flutter'),
        MakeupKind.lipstick: const MakeupLayer(color: ui.Color(0xFFE8457A)),
        MakeupKind.gloss: const MakeupLayer(color: ui.Color(0xFFFFFFFF)),
        MakeupKind.shimmer: const MakeupLayer(color: ui.Color(0xFFF9B934)),
        MakeupKind.gems: const MakeupLayer(color: ui.Color(0xFFE63946), style: 'bindi'),
      });
      final states = <MakeupState>[
        MakeupState.none,
        for (final k in MakeupKind.values) MakeupState({k: full[k]!}),
        full,
        MakeupState({
          MakeupKind.liner: const MakeupLayer(color: ui.Color(0xFF3D2350), style: 'kajal', size: 2),
          MakeupKind.lashes: const MakeupLayer(color: ui.Color(0xFF1E1420), style: 'doll', size: 2),
          MakeupKind.eyeshadow: const MakeupLayer(color: ui.Color(0xFF9BF6FF), size: 2),
          MakeupKind.lipstick: const MakeupLayer(color: ui.Color(0xFFB5305E), size: 2),
          MakeupKind.gems: const MakeupLayer(color: ui.Color(0xFF9B5DE5), style: 'corners'),
        }),
      ];
      const w = 300.0, h = 300.0;
      final view = ui.Rect.fromCenter(center: geo.faceBox.center.translate(0, 30), width: geo.faceBox.width * 1.3, height: geo.faceBox.width * 1.3);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final clock = ValueNotifier<double>(1);
      for (var k = 0; k < states.length; k++) {
        canvas.save();
        canvas.translate(w * k, 0);
        canvas.clipRect(const ui.Rect.fromLTWH(0, 0, w, h));
        canvas.drawRect(const ui.Rect.fromLTWH(0, 0, w, h), ui.Paint()..color = const ui.Color(0xFFFFF7F2));
        AvatarPainter(
          layers: buildLayers(catalog, look, overlays: kFrontOverlays),
          images: images,
          clock: clock,
          view: view,
          overlayPainter: (c, o, frame, t) {
            if (o == 'makeup') paintMakeup(c, geo, states[k], masks, t: t);
          },
        ).paint(canvas, const ui.Size(w, h));
        canvas.restore();
      }
      final sheet = await recorder.endRecording().toImage((w * states.length).toInt(), h.toInt());
      final bytes = (await sheet.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int diff(int k) {
        var n = 0;
        for (var y = 0; y < h; y += 2) {
          for (var x = 0; x < w; x += 2) {
            final a = (y * sheet.width + x) * 4, b = (y * sheet.width + (w * k).toInt() + x) * 4;
            var d = 0;
            for (var ch = 0; ch < 3; ch++) {
              d += (bytes.getUint8(a + ch) - bytes.getUint8(b + ch)).abs();
            }
            if (d > 24) n++;
          }
        }
        return n;
      }

      for (var k = 1; k < states.length; k++) {
        expect(diff(k), greaterThan(6), reason: 'makeup ${states[k].layers.keys} changed nothing');
      }
      if (outPath.isNotEmpty) {
        final png = (await sheet.toByteData(format: ui.ImageByteFormat.png))!;
        File(outPath).writeAsBytesSync(png.buffer.asUint8List());
      }
    });
  });
}
