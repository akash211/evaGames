// Category rail (studio): every item is listed in exactly one live category, and hairstyles are never
// listed under clothes.
import 'dart:io';

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/features/studio/categories.dart';
import 'package:fashion_studio/features/studio/studio_screen.dart' show itemsFor;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final catalog = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
  final itemCats = studioCategories.where((c) => c.kind == CategoryKind.items).toList();

  // 0.3: makeup is a section of tints (the 0.2 painted makeup items are not listed), and sticker items are offered
  // by the free-placement sticker section, not as item tiles.
  const notListed = {Slot.makeupLid, Slot.makeupBlush, Slot.makeupLip, Slot.sticker};

  test('every item is in exactly one category', () {
    for (final item in catalog.items.where((i) => !notListed.contains(i.slot))) {
      final homes = [for (final c in itemCats) if (itemsFor(catalog, c).contains(item)) c.id];
      expect(homes, hasLength(1), reason: '${item.id} is listed in $homes');
    }
  });

  test('hairstyles have their own category and never sit with clothes', () {
    final hair = studioCategories.singleWhere((c) => c.id == 'hairstyles');
    expect(hair.slots, {Slot.hair});
    for (final c in itemCats.where((c) => c.id != 'hairstyles')) {
      expect(c.slots, isNot(contains(Slot.hair)), reason: c.id);
    }
    expect(itemsFor(catalog, hair).every((i) => i.slot == Slot.hair), isTrue);
    expect(itemsFor(catalog, hair), hasLength(catalog.items.where((i) => i.slot == Slot.hair).length));
  });

  test('every category has a painted icon; item categories go live once they have items', () {
    expect([for (final c in studioCategories) c.id],
        ['dresses', 'hairstyles', 'haircolour', 'skintone', 'tops', 'bottoms', 'shoes', 'jewellery', 'hairacc', 'bags',
         'makeup', 'stickers']);
    for (final c in studioCategories) {
      expect(File(c.icon).existsSync(), isTrue, reason: '${c.icon} is missing');
      if (c.kind == CategoryKind.items) {
        expect(c.isLive(catalog), itemsFor(catalog, c).isNotEmpty, reason: c.id);
        expect(c.isLive(null), isFalse);
      }
    }
    expect(studioCategories.where((c) => c.isLive(catalog)).map((c) => c.id), containsAll(['dresses', 'hairstyles']));
  });
}
