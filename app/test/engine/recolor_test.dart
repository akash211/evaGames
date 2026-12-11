// Skin and hair recolouring (ARCHITECTURE 4.4) on the real bundled assets, through the CPU path, which is the
// same maths as shaders/recolor.frag. The innerwear (modesty layer) must come out byte-identical for every
// skin tone and hair colour; the skin must actually change.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/recolor.dart';
import 'package:flutter_test/flutter_test.dart';

Future<(Uint8List, int, int)> rgba(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final im = (await codec.getNextFrame()).image;
  final b = (await im.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
  return (b, im.width, im.height);
}

void main() {
  testWidgets('innerwear pixels never change; skin and hair do', (tester) async {
    await tester.runAsync(() async {
      final c = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
      final rc = c.recolor!;
      final (base, w, h) = await rgba('assets/${c.base.file}');
      final (region, rw, rh) = await rgba('assets/${c.base.region}');
      expect((rw, rh), (w, h));
      final (mask, mw, mh) = await rgba('test/fixtures/innerwear_mask.png');
      expect((mw, mh), (w, h), reason: 'fixture made by tools/assets/make_palettes.py for this base');
      final inner = [for (var i = 0; i < w * h; i++) if (mask[i * 4] > 127) i];
      expect(inner.length, greaterThan(50000), reason: 'camisole + shorts');
      // region map must give the innerwear no weight at all
      for (final i in inner) {
        expect(region[i * 4] + region[i * 4 + 1] + region[i * 4 + 2], 0, reason: 'region weight on innerwear px $i');
      }
      final skinSrc = (await rgba('assets/${rc.skinSource}')).$1;
      final hairSrc = (await rgba('assets/${rc.hairSource}')).$1;
      for (final skin in [rc.skin.first, rc.skin.last]) {
        for (final hair in [rc.hair.first, rc.hair.last]) {
          final out = recolorPixels(base, region,
              skinSrc: skinSrc,
              skinDst: (await rgba('assets/${skin.file}')).$1,
              hairSrc: hairSrc,
              hairDst: (await rgba('assets/${hair.file}')).$1);
          for (final i in inner) {
            for (var ch = 0; ch < 4; ch++) {
              expect(out[i * 4 + ch], base[i * 4 + ch], reason: '${skin.id}/${hair.id} changed innerwear px $i');
            }
          }
          var skinChanged = 0, skinPx = 0;
          for (var i = 0; i < w * h; i++) {
            if (region[i * 4] > 250) {
              skinPx++;
              final d = (out[i * 4] - base[i * 4]).abs() + (out[i * 4 + 1] - base[i * 4 + 1]).abs();
              if (d > 20) skinChanged++;
            }
          }
          expect(skinChanged / skinPx, greaterThan(0.9), reason: '${skin.id} should visibly change the skin');
        }
      }
    });
  });

  testWidgets('deep skin keeps warm shadows (no grey or green)', (tester) async {
    await tester.runAsync(() async {
      final c = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
      for (final p in [c.recolor!.skin.first, c.recolor!.skin.last]) {
        final (pal, _, _) = await rgba('assets/${p.file}');
        // shadows to light mids (indices = painted brightness; the base's skin mid sits near 154)
        for (var k = 60; k < 190; k += 10) {
          final r = pal[k * 4], g = pal[k * 4 + 1], b = pal[k * 4 + 2];
          expect(r, greaterThan(g), reason: '${p.id}[$k] red must lead');
          expect(g, greaterThanOrEqualTo(b), reason: '${p.id}[$k] no blue/green cast');
          expect(r - b, greaterThan(r * 0.15), reason: '${p.id}[$k] not grey');
          // not a clipped pure red either
          expect(g, greaterThan(r * 0.25), reason: '${p.id}[$k] too red');
        }
      }
    });
  });

  testWidgets('a hairstyle (all hair) changes colour everywhere it is opaque', (tester) async {
    await tester.runAsync(() async {
      final c = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
      final hair = c.items.firstWhere((i) => i.recolorSource != null);
      final (px, w, h) = await rgba('assets/${hair.parts.first.file}');
      final src = (await rgba('assets/${hair.recolorSource}')).$1;
      final skin = (await rgba('assets/${c.recolor!.skinSource}')).$1;
      final rose = c.recolor!.hair.firstWhere((p) => p.id == 'hair_rose');
      final out = recolorPixels(px, null,
          skinSrc: skin, skinDst: skin, hairSrc: src, hairDst: (await rgba('assets/${rose.file}')).$1);
      var opaque = 0, pinker = 0;
      for (var i = 0; i < w * h; i++) {
        if (px[i * 4 + 3] < 250) continue;
        opaque++;
        if (out[i * 4 + 2] > px[i * 4 + 2] + 10) pinker++; // rose has much more blue than brown
      }
      expect(pinker / opaque, greaterThan(0.8));
    });
  });
}
