import 'dart:ui' show Rect;
import 'dart:io';

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/layer_stack.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:fashion_studio/engine/fx/sparkle_burst.dart';
import 'package:fashion_studio/engine/idle/breathing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const start = Look({Slot.hair: 'hair_bob_wavy'});

  test('a dress replaces the previous dress', () {
    var (look, r) = SlotRules.tap(start, 'we_dress_ballgown_rose', Slot.dress);
    expect(r, TapResult.equipped);
    (look, r) = SlotRules.tap(look, 'in_dress_lehenga_peacock', Slot.dress);
    expect(look.equipped[Slot.dress], 'in_dress_lehenga_peacock');
    expect(look.isWearing('we_dress_ballgown_rose'), isFalse);
  });

  test('tapping the worn dress takes it off', () {
    final (dressed, _) = SlotRules.tap(start, 'jp_dress_yukata_goldfish', Slot.dress);
    final (look, r) = SlotRules.tap(dressed, 'jp_dress_yukata_goldfish', Slot.dress);
    expect(r, TapResult.unequipped);
    expect(look.equipped.containsKey(Slot.dress), isFalse);
  });

  test('hair replaces hair, and the worn hair cannot be removed', () {
    var (look, r) = SlotRules.tap(start, 'hair_long_wavy', Slot.hair);
    expect(look.equipped[Slot.hair], 'hair_long_wavy');
    (look, r) = SlotRules.tap(look, 'hair_long_wavy', Slot.hair);
    expect(r, TapResult.unchanged);
    expect(look.equipped[Slot.hair], 'hair_long_wavy');
  });

  test('a dress removes top and bottom; a top removes the dress', () {
    const separates = Look({Slot.hair: 'h', Slot.top: 't', Slot.bottom: 'b'});
    final (withDress, _) = SlotRules.tap(separates, 'd', Slot.dress);
    expect(withDress.equipped.keys, unorderedEquals([Slot.hair, Slot.dress]));
    final (withTop, _) = SlotRules.tap(withDress, 't2', Slot.top);
    expect(withTop.equipped.keys, unorderedEquals([Slot.hair, Slot.top]));
  });

  test('layers are sorted by z: long hair back behind body, hair front over the dress', () {
    final catalog = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
    const look = Look({Slot.hair: 'hair_long_wavy', Slot.dress: 'we_dress_ballgown_rose'});
    final layers = buildLayers(catalog, look);
    final zs = layers.map((l) => l.part.z).toList();
    expect(zs, orderedEquals([...zs]..sort()));
    expect(layers.first.part.part, 'back');
    expect(layers.last.part.part, 'front');
  });

  test('breathing stays between 1.000 and 1.006 and loops every 3.4 s', () {
    for (var t = 0.0; t < 7; t += 0.05) {
      expect(breathScaleY(t), inInclusiveRange(1.0, 1.006));
    }
    expect(breathScaleY(0), closeTo(1.0, 1e-9));
    expect(breathScaleY(1.7), closeTo(1.006, 1e-9));
    expect(breathScaleY(3.4), closeTo(1.0, 1e-9));
  });

  test('sparkle burst spawns 18-30 particles that die after their lifetime', () {
    final fx = SparkleBurst();
    fx.burst(const Rect.fromLTWH(300, 600, 400, 1000), 0);
    expect(fx.liveCount(0.2), inInclusiveRange(18, 30));
    expect(fx.isActive(2), isFalse);
  });
}
