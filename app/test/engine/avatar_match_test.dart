import 'dart:io';
import 'dart:ui';

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/makeme/avatar_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rc = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync()).recolor!;

  test('each palette colour matches itself', () {
    for (final p in rc.skin) {
      final mid = p.swatch[p.swatch.length ~/ 2];
      expect(matchTraits(PhotoTraits(skin: mid), rc).skin, p.id);
    }
    for (final p in rc.hair) {
      final c = p.swatch[p.swatch.length ~/ 2];
      expect(matchTraits(PhotoTraits(skin: const Color(0xFFC68E6A), hair: c), rc).hairColor, p.id);
    }
  });

  test('traits come from a plain map (colours only)', () {
    final t = PhotoTraits.fromMap({'skin': 0xFFC68E6A, 'hair': null});
    expect(t.hair, isNull);
    expect(matchTraits(t, rc).hairColor, rc.hair.first.id);
  });
}
