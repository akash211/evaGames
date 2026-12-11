import 'dart:io';

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/data/local_store.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('the chosen model is saved with the avatar style (old files default to the original doll)', () {
    const s = AvatarStyle(skin: 'a', hairColor: 'b', body: 'bunny');
    expect(AvatarStyle.fromJson(s.toJson()), s);
    expect(AvatarStyle.fromJson({'skin': 'a', 'hairColor': 'b'}).body, 'girl');
  });
}
