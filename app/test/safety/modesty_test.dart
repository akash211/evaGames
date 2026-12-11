// Modesty rule (PLAN.md N2, ARCHITECTURE.md section 4.5): the base body with innerwear is drawn in every
// code path. This test loads the real bundled pack and checks every reachable look.
import 'dart:io';

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/layer_stack.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:flutter_test/flutter_test.dart';

Catalog loadPack() => Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());

void main() {
  final catalog = loadPack();

  void expectBaseDrawnIn(Look look, String view) {
    final layers = buildLayers(catalog, look, view: view);
    final bases = layers.where((l) => l.isBase).toList();
    expect(bases, hasLength(1), reason: 'base body must be drawn exactly once for $look');
    expect(bases.single.part.z, 200);
    if (view != 'f') {
      expect(layers.where((l) => l.isFace), isEmpty, reason: 'face sub-layers belong to the front view');
    }
    // nothing but behind-the-body parts may come before the base
    final idx = layers.indexOf(bases.single);
    expect(layers.take(idx).every((l) => l.part.z < 200), isTrue);
    // no wardrobe part may sit between skin and innerwear
    expect(layers.where((l) => !l.isBase && l.part.z >= 200 && l.part.z < 220), isEmpty);
    // face sub-layers (blink, smile, giggle) are drawn over the base, never instead of it
    for (final f in layers.where((l) => l.isFace)) {
      expect(layers.indexOf(f), greaterThan(idx));
      expect(f.part.z, greaterThanOrEqualTo(500));
    }
  }

  void expectBaseDrawn(Look look) {
    expectBaseDrawnIn(look, 'f');
    // ...and in every turnaround view the look can be turned to (ARCHITECTURE 4.8)
    for (final v in availableViews(catalog, look)) {
      expectBaseDrawnIn(look, v);
    }
  }

  test('there is no innerwear slot, so innerwear cannot be unequipped', () {
    expect(Slot.values.map((s) => s.id), isNot(contains('innerwear')));
  });

  test('the pack defines a base body that includes innerwear', () {
    expect(catalog.base.z, 200);
    expect(catalog.base.file, 'avatar/core_body_template__base.webp');
  });

  test('base is drawn for the empty look', () => expectBaseDrawn(Look.empty));

  test('base is drawn with every single item', () {
    for (final item in catalog.items) {
      expectBaseDrawn(Look({item.slot: item.id}));
    }
  });

  test('base is drawn for every look reachable by tapping items (two taps deep)', () {
    var looks = {const Look({Slot.hair: 'hair_bob_wavy'})};
    for (var depth = 0; depth < 2; depth++) {
      final next = <Look>{};
      for (final look in looks) {
        for (final item in catalog.items) {
          next.add(SlotRules.tap(look, item.id, item.slot).$1);
        }
      }
      looks = {...looks, ...next};
    }
    for (final look in looks) {
      expectBaseDrawn(look);
    }
  });

  test('every view of the base is a base body with innerwear', () {
    for (final v in kViews) {
      final b = catalog.baseFor(v);
      if (b == null) continue;
      expect(b.parts.single.part, 'base', reason: 'view $v');
      expect(b.parts.single.z, 200, reason: 'view $v');
    }
  });

  test('a corrupt look (wrong slot, unknown id) still draws the base', () {
    expectBaseDrawn(const Look({Slot.dress: 'hair_long_wavy', Slot.top: 'no_such_item'}));
  });

  test('the face sub-layers are small and only cover the face, never the innerwear', () {
    final face = catalog.face!;
    for (final p in face.all) {
      expect(p.rect.bottom, lessThan(800), reason: '${p.file} must stay above the camisole');
      expect(p.size.$1 * p.size.$2, lessThan(120000), reason: '${p.file} is a small sub-layer');
    }
    final layers = buildLayers(catalog, Look.empty);
    expect(layers.where((l) => l.isFace).map((l) => l.faceChannel), unorderedEquals(['eyes', 'mouth']));
  });
}
