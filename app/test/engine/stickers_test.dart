// Sticker placement rules (0.3): at most 10, never on the innerwear area, dropped off the doll = removed.
import 'dart:io';

import 'package:fashion_studio/engine/makeup/face_geometry.dart';
import 'package:fashion_studio/engine/stickers/stickers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final geo = FaceGeometry.fromJson(File('assets/makeup/face_geometry.json').readAsStringSync());

  test('the geometry has a no-sticker area over the innerwear', () {
    expect(geo.noStickers, isNotEmpty);
  });

  test('a sticker dropped on the innerwear is pushed out of it', () {
    final r = geo.noStickers.first;
    final out = StickerRules.settle(geo, r.center, 46);
    expect(out, isNotNull);
    expect(StickerRules.allowed(geo, out!, 46), isTrue);
    expect(r.inflate(23).contains(out), isFalse);
  });

  test('a sticker dropped off the doll falls off', () {
    expect(StickerRules.settle(geo, const Offset(2, 2), 46), isNull);
  });

  test('a face sticker stays where it was put', () {
    final p = geo.cheekbones.first;
    expect(StickerRules.settle(geo, p, 46), p);
  });

  test('no more than 10 stickers', () {
    var set = StickerSet.empty;
    for (var i = 0; i < 14; i++) {
      set = set.add(StickerPlacement(id: set.nextId, sticker: 'gem_round_blue', pos: Offset(500, 500.0 + i)));
    }
    expect(set.items, hasLength(StickerRules.max));
    expect(set.hit(const Offset(500, 505))?.id, isNotNull);
    expect(set.remove(set.items.first.id).items, hasLength(StickerRules.max - 1));
  });
}
