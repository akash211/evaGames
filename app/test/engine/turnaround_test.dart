// 360 turnaround (ARCHITECTURE 4.8): view lookup, mirroring and snapping to the nearest view with art.
import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/layer_stack.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:flutter_test/flutter_test.dart';

PartSpec part(String file, {int z = 322, String name = 'main'}) =>
    PartSpec(part: name, file: file, offset: (0, 0), size: (10, 10), z: z, group: 'body');

void main() {
  final base = part('base_f', z: 200, name: 'base');
  Catalog catalog({Map<String, List<PartSpec>> dressViews = const {}, bool mirror = true}) => Catalog(
        base: base,
        baseViews: {for (final v in ['fr', 'r', 'br', 'b']) v: part('base_$v', z: 200, name: 'base')},
        baseMirrorable: true,
        items: [
          ItemSpec(id: 'dress', slot: Slot.dress, name: 'D', parts: [part('dress_f')], thumb: 't', views: dressViews, mirrorable: mirror),
          ItemSpec(id: 'hair', slot: Slot.hair, name: 'H', parts: [part('hair_f', z: 602)], thumb: 't'),
        ],
      );

  test('the base mirrors fl, l, bl from fr, r, br', () {
    final c = catalog();
    expect(c.baseFor('fl'), isNotNull);
    expect(c.baseFor('fl')!.flip, isTrue);
    expect(c.baseFor('fl')!.parts.single.file, 'base_fr');
    expect(c.baseFor('b')!.flip, isFalse);
    expect(availableViews(c, Look.empty), kViews.toSet());
  });

  test('an item without art for a view limits the look to the views it has', () {
    final c = catalog(dressViews: {'r': [part('dress_r')]});
    const look = Look({Slot.dress: 'dress'});
    expect(availableViews(c, look), {'f', 'r', 'l'});
    // a missing view snaps to the nearest one with art
    expect(resolveView(c, look, 'br'), 'r');
    expect(resolveView(c, look, 'bl'), 'l');
    expect(resolveView(c, look, 'b'), anyOf('r', 'l'));
    expect(resolveView(c, look, 'fr'), 'f'); // f and r are equally near: ties go towards the front
  });

  test('a non-mirrorable item is not flipped', () {
    final c = catalog(dressViews: {'fr': [part('dress_fr')]}, mirror: false);
    expect(c.byId('dress')!.partsFor('fl'), isNull);
    expect(availableViews(c, const Look({Slot.dress: 'dress'})), {'f', 'fr'});
  });

  test('view layers: base once, flipped with its twin, no face layers, items in z order', () {
    final c = catalog(dressViews: {'fr': [part('dress_fr')]});
    final layers = buildLayers(c, const Look({Slot.dress: 'dress'}), view: 'fl');
    expect(layers.map((l) => l.part.file), ['base_fr', 'dress_fr']);
    expect(layers.every((l) => l.flip), isTrue);
    expect(layers.where((l) => l.isFace), isEmpty);
  });

  test('the front view is unchanged', () {
    final c = catalog();
    final layers = buildLayers(c, const Look({Slot.dress: 'dress', Slot.hair: 'hair'}));
    expect(layers.map((l) => l.part.file), ['base_f', 'dress_f', 'hair_f']);
    expect(layers.any((l) => l.flip), isFalse);
  });
}
