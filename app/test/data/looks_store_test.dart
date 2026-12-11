import 'dart:io';
import 'dart:typed_data';

import 'package:fashion_studio/data/looks_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('looks_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('adds newest first and trims to the limit', () async {
    final store = LooksStore(tmp);
    expect(await store.list(), isEmpty);
    final t0 = DateTime(2026, 12, 8, 10);
    for (var i = 0; i < LooksStore.maxLooks + 3; i++) {
      await store.add(Uint8List.fromList([i]), now: t0.add(Duration(seconds: i)));
    }
    final all = await store.list();
    expect(all.length, LooksStore.maxLooks);
    expect(all.first.readAsBytesSync(), [LooksStore.maxLooks + 2], reason: 'newest first');
    expect(all.last.readAsBytesSync(), [3], reason: 'the 3 oldest were dropped');
    expect(tmp.listSync(recursive: true).where((e) => e.path.endsWith('.tmp')), isEmpty);
    await store.remove(all.first);
    expect((await store.list()).length, LooksStore.maxLooks - 1);
  });
}
