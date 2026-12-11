import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:fashion_studio/engine/avatar/body_warp.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final bodies = {
    for (final b in BodySpec.listFromJson(
      jsonDecode(File('assets/packs/core/bodies.json').readAsStringSync()) as Map<String, dynamic>,
    ))
      b.id: b,
  };

  test('every body has all joint lines, top to bottom, and both hands', () {
    expect(bodies.keys, containsAll(['girl', 'girl6', 'girl11', 'boy7', 'woman20', 'dad', 'bunny']));
    for (final b in bodies.values) {
      final ys = [for (final k in kBodyLines) b.lines[k]!.y];
      for (var i = 0; i < ys.length - 1; i++) {
        expect(ys[i] < ys[i + 1], isTrue, reason: '${b.id}: ${kBodyLines[i]} above ${kBodyLines[i + 1]}');
      }
      expect(b.points.keys, containsAll(['leftHand', 'rightHand', 'eyes']), reason: b.id);
    }
  });

  test('families: the children bend onto each other, adults and the bunny stay apart', () {
    expect(bodies['girl6']!.canBendFrom(bodies['girl']!), isTrue);
    expect(bodies['boy7']!.canBendFrom(bodies['girl11']!), isTrue);
    expect(bodies['woman20']!.canBendFrom(bodies['girl']!), isFalse);
    expect(bodies['bunny']!.canBendFrom(bodies['girl']!), isFalse);
  });

  test('bending onto the same body changes nothing', () {
    final g = bodies['girl']!;
    for (final p in const [Offset(512, 900), Offset(300, 1300), Offset(700, 1950), Offset(10, 50)]) {
      final q = bendPoint(g, g, p);
      expect((q - p).distance, lessThan(1e-6));
    }
  });

  test('joint lines land on joint lines: waist edges go to the other body\'s waist edges', () {
    final g = bodies['girl']!, s = bodies['girl6']!;
    for (final k in ['shoulders', 'waist', 'knees']) {
      final a = g.lines[k]!, b = s.lines[k]!;
      expect((bendPoint(g, s, Offset(a.left, a.y)) - Offset(b.left, b.y)).distance, lessThan(1e-6), reason: k);
      expect((bendPoint(g, s, Offset(a.right, a.y)) - Offset(b.right, b.y)).distance, lessThan(1e-6), reason: k);
    }
  });

  test('bending keeps order: points further down stay further down', () {
    final g = bodies['girl']!, s = bodies['girl11']!;
    var last = double.negativeInfinity;
    for (var y = 0.0; y <= 2048; y += 16) {
      final q = bendPoint(g, s, Offset(512, y));
      expect(q.dy >= last, isTrue);
      last = q.dy;
    }
  });

  test('the mesh covers the item: two triangles per cell, texture corners on the item rect', () {
    final g = bodies['girl']!, s = bodies['girl6']!;
    const rect = Rect.fromLTWH(250, 760, 520, 900);
    final m = bendMesh(g, s, rect, cols: 8);
    expect(m.positions.length, m.texCoords.length);
    expect(m.indices.length % 3, 0);
    final rows = m.positions.length ~/ 9;
    expect(m.indices.length, (rows - 1) * 8 * 6);
    expect(m.texCoords.first, rect.topLeft);
    expect(m.texCoords.last, rect.bottomRight);
    expect(m.indices.every((i) => i >= 0 && i < m.positions.length), isTrue);
  });

  test('a bag at the hand moves to the other body\'s hand, scaled by the shoulders', () {
    final g = bodies['girl']!, w = bodies['woman20']!;
    final p = placeAt(g, w, 'rightHand');
    expect(g.points['rightHand']! + p.shift, w.points['rightHand']);
    expect(p.scale, closeTo(w.lines['shoulders']!.width / g.lines['shoulders']!.width, 1e-9));
  });
}
