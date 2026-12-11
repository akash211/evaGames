import 'dart:math' as math;

import 'package:fashion_studio/engine/idle/face_animator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('blink frames: open -> half -> closed -> half -> open over 160 ms', () {
    final seq = [for (var ms = -10; ms <= 170; ms += 10) FaceAnimator.blinkEyes(ms / 1000)];
    expect(seq.first, EyeState.open);
    expect(seq.last, EyeState.open);
    final changes = <EyeState>[seq.first];
    for (final s in seq) {
      if (s != changes.last) changes.add(s);
    }
    expect(changes, [EyeState.open, EyeState.half, EyeState.closed, EyeState.half, EyeState.open]);
  });

  test('blinks come every 2.5-6 s (double blinks aside)', () {
    final f = FaceAnimator(random: math.Random(7));
    final starts = <double>[];
    var wasOpen = true;
    for (var t = 0.0; t < 300; t += 0.01) {
      final open = f.frameAt(t).eyes == EyeState.open;
      if (wasOpen && !open) starts.add(t);
      wasOpen = open;
    }
    final gaps = [for (var i = 1; i < starts.length; i++) starts[i] - starts[i - 1]];
    final normal = gaps.where((g) => g > 1).toList();
    expect(normal, everyElement(inInclusiveRange(2.49, 6.02)));
    expect(gaps.where((g) => g <= 1), everyElement(lessThan(0.4))); // the second blink of a double
    expect(starts.length, inInclusiveRange(50, 130));
  });

  test('equip smiles for 1.2 s; the third item in a row giggles', () {
    final f = FaceAnimator(random: math.Random(1), startAt: 1000); // no blinks in this window
    expect(f.onEquip(1), Reaction.smile);
    expect(f.frameAt(1.5).mouth, MouthState.bigsmile);
    expect(f.frameAt(2.3).mouth, MouthState.smile);
    expect(f.onEquip(3), Reaction.smile);
    expect(f.onEquip(5), Reaction.giggle);
    expect(f.frameAt(5.6), const FaceFrame(EyeState.giggle, MouthState.giggle));
    expect(f.bounceAt(5.15), greaterThan(1));
    expect(f.frameAt(6.3), FaceFrame.rest);
    // a long pause breaks the row
    expect(f.onEquip(20), Reaction.smile);
  });
}
