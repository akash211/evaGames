import 'dart:convert';
import 'dart:io';

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/data/local_store.dart';
import 'package:fashion_studio/engine/avatar/body_warp.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> jsonDecodeFile(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  final pack = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
  final models = ModelSpec.listFromJson(File('assets/packs/core/models.json').readAsStringSync());

  test('models.json: the original doll is ready, ids unique, the others wait for their art', () {
    expect({for (final m in models) m.id}.length, models.length);
    final girl = models.firstWhere((m) => m.id == kDefaultBody);
    expect(girl.ready, isTrue);
    for (final m in models.where((m) => m.ready && m.id != kDefaultBody)) {
      expect(m.base, isNotNull, reason: '${m.id} is ready but has no base layer');
      expect(File('assets/${m.base!.file}').existsSync(), isTrue);
    }
  });

  test('items are filtered by their bodies field', () {
    final girl = pack.forModel(models.firstWhere((m) => m.id == kDefaultBody));
    expect(girl.items.length, pack.items.where((i) => i.fitsBody(kDefaultBody)).length);
    expect(girl.base.file, pack.base.file);
    const boy = ModelSpec(id: 'boy7', name: 'Little Brother', ready: true);
    expect(pack.forModel(boy).items.every((i) => i.bodies.contains('boy7')), isTrue);
    final item = ItemSpec.fromJson({
      'id': 'x',
      'slot': 'top',
      'name': 'X',
      'thumb': 't.webp',
      'parts': [
        {'part': 'main', 'file': 'f.webp', 'offset': [0, 0], 'size': [1, 1], 'z': 300, 'group': 'body'},
      ],
      'bodies': ['girl', 'girl11'],
    });
    expect(item.fitsBody('girl11'), isTrue);
    expect(item.fitsBody('dad'), isFalse);
  });

  test('0.4: Eva\'s items are bent onto the sisters and Little Brother, never onto Dad or the bunny', () {
    final bodies = BodySpec.listFromJson(
      jsonDecodeFile('assets/packs/core/bodies.json'),
    );
    final c = pack.withBodies({for (final b in bodies) b.id: b});
    ModelSpec m(String id) => models.firstWhere((x) => x.id == id);
    final sister = c.forModel(m('girl6'));
    final bent = sister.items.where((i) => i.bend != null).toList();
    expect(bent, isNotEmpty);
    expect(bent.every((i) => i.bend!.from.id == kDefaultBody && i.bend!.to.id == 'girl6'), isTrue);
    expect(bent.any((i) => i.slot == Slot.hair), isFalse, reason: 'the sisters have their own hairstyles');
    expect(sister.items.any((i) => i.slot == Slot.dress), isTrue);
    final boy = c.forModel(m('boy7')).items.where((i) => i.bend != null);
    expect(boy.every((i) => {Slot.top, Slot.bottom, Slot.shoes, Slot.outer, Slot.handheld}.contains(i.slot)), isTrue);
    expect(boy.any((i) => i.id.contains('skirt')), isFalse);
    expect(c.forModel(m('dad')).items.any((i) => i.bend != null), isFalse);
    expect(c.forModel(m('bunny')).items.any((i) => i.bend != null), isFalse);
    // every model has hairstyles (or head pieces) and a default one that exists
    for (final x in models.where((x) => x.ready && x.id != 'bunny')) {
      final items = c.forModel(x).items;
      expect(items.any((i) => i.slot == Slot.hair), isTrue, reason: x.id);
      expect(items.any((i) => i.id == x.defaultHair), isTrue, reason: '${x.id} default hair');
    }
  });

  test('the chosen model is saved with the avatar style (old files default to the original doll)', () {
    const s = AvatarStyle(skin: 'a', hairColor: 'b', body: 'bunny');
    expect(AvatarStyle.fromJson(s.toJson()), s);
    expect(AvatarStyle.fromJson({'skin': 'a', 'hairColor': 'b'}).body, 'girl');
  });
}
