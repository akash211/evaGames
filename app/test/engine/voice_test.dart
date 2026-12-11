// Voice (ARCHITECTURE 6): ~45% of equips get a line, >= 8 s apart, never over another line; each line is one
// utterance with the name inside it and a fresh pitch/rate.
import 'dart:io';
import 'dart:math' as math;

import 'package:fashion_studio/engine/voice/phrase_bank.dart';
import 'package:fashion_studio/engine/voice/voice_coach.dart';
import 'package:fashion_studio/engine/voice/voice_pacer.dart';
import 'package:flutter_test/flutter_test.dart';

PhraseBank loadBank([int seed = 1]) =>
    PhraseBank.fromJson(File('assets/packs/core/phrases.json').readAsStringSync(), random: math.Random(seed));

void main() {
  group('pacer', () {
    test('the first equip of a session gets a line', () {
      expect(VoicePacer(random: math.Random(3)).onEquip(0.5), isTrue);
    });

    test('never two lines within 8 s, however many equips', () {
      final p = VoicePacer(random: math.Random(7));
      final spoken = <double>[];
      for (var t = 0.0; t < 300; t += 0.7) {
        if (p.onEquip(t)) spoken.add(t);
      }
      for (var i = 1; i < spoken.length; i++) {
        expect(spoken[i] - spoken[i - 1], greaterThanOrEqualTo(8));
      }
      expect(spoken.length, greaterThan(20));
    });

    test('about 45% of equips speak when the gap never blocks', () {
      final p = VoicePacer(random: math.Random(11));
      final said = [for (var k = 0; k < 2000; k++) p.onEquip(k * 10.0)];
      final share = said.where((s) => s).length / said.length;
      expect(share, inInclusiveRange(0.40, 0.50));
    });

    test('a greeting counts: equips right after it stay quiet', () {
      final p = VoicePacer(random: math.Random(1))..lineSpoken(0);
      expect([for (var k = 1; k <= 7; k++) p.onEquip(k * 1.0)], everyElement(isFalse));
    });

    test('never talks over another line', () {
      final p = VoicePacer(random: math.Random(2));
      expect(p.onEquip(0, busy: true), isFalse);
      expect(p.onEquip(1), isTrue);
    });
  });

  group('phrases', () {
    test('40+ happy lines, every one names the child, nothing unkind', () {
      final bank = loadBank();
      expect(bank.allLines.where((_) => true).length, greaterThanOrEqualTo(45));
      final equip = {for (var i = 0; i < 200; i++) bank.pick('equip', 'Eva')!};
      expect(equip.length, greaterThanOrEqualTo(40));
      const deny = ['ugly', 'bad', 'wrong', 'stupid', 'silly', 'fat', 'lose', 'loser', 'no!', 'hate', 'boring', 'weird'];
      for (final l in bank.allLines) {
        expect(l, contains('{name}'));
        for (final d in deny) {
          expect(l.toLowerCase(), isNot(contains(d)), reason: l);
        }
      }
      expect(bank.pick('nothing', 'Eva'), isNull);
    });

    test('the name comes first in some lines and last in others', () {
      final lines = loadBank().allLines.toList();
      expect(lines.where((l) => l.startsWith('{name}')).length, greaterThanOrEqualTo(10));
      expect(lines.where((l) => !l.startsWith('{name}')).length, greaterThanOrEqualTo(10));
    });

    test('spoken form has no comma pause next to the name; the bubble keeps punctuation', () {
      final bank = loadBank(5);
      for (var i = 0; i < 300; i++) {
        final l = bank.pickLine('equip', 'Mishika')!;
        expect(l.speech, contains('Mishika'));
        expect(l.speech, isNot(contains(', Mishika')));
        expect(l.speech, isNot(contains('Mishika,')));
        expect(l.speech.replaceAll(',', ''), l.text.replaceAll(',', ''));
      }
      expect(PhraseBank.speechTemplate('Fabulous look, {name}!'), 'Fabulous look {name}!');
      expect(PhraseBank.speechTemplate('{name}, that\'s gorgeous!'), '{name} that\'s gorgeous!');
    });

    test('no line repeats within the last third of the list', () {
      final bank = loadBank(9);
      final seq = [for (var i = 0; i < 300; i++) bank.pick('equip', 'Eva')!];
      const window = 46 ~/ 3;
      for (var i = window; i < seq.length; i++) {
        expect(seq.sublist(i - window, i), isNot(contains(seq[i])));
      }
    });
  });

  group('voice style', () {
    test('pitch 1.05-1.25 and rate 0.9-1.05 vary per line', () {
      final s = VoiceStyler(random: math.Random(4));
      final styles = [for (var i = 0; i < 200; i++) s.next(1)];
      for (final v in styles) {
        expect(v.pitch, inInclusiveRange(1.05, 1.25));
        expect(v.rate, inInclusiveRange(0.9, 1.05));
        expect(v.voiceIndex, 0);
      }
      expect(styles.map((v) => v.pitch.toStringAsFixed(2)).toSet().length, greaterThan(10));
    });

    test('voices rotate when more than one is installed', () {
      final s = VoiceStyler(random: math.Random(4));
      expect([for (var i = 0; i < 4; i++) s.next(2).voiceIndex], [0, 1, 0, 1]);
    });

    test('all offline en-IN voices are used; otherwise one best English voice', () {
      Map<String, String> v(String name, String locale, {bool net = false}) =>
          {'name': name, 'locale': locale, 'network_required': net ? '1' : '0'};
      final picked = TtsSpeaker.chooseVoices([
        v('en-us-x-a', 'en-US'),
        v('en-in-x-b', 'en-IN'),
        v('en-in-x-net', 'en-IN', net: true),
        v('en-in-x-a', 'en-IN'),
        v('hi-in-x-a', 'hi-IN'),
      ]);
      expect(picked.map((m) => m['name']), ['en-in-x-a', 'en-in-x-b']);
      final fallback = TtsSpeaker.chooseVoices([v('en-us-x-a', 'en-US'), v('en-gb-x-a', 'en-GB')]);
      expect(fallback.map((m) => m['name']), ['en-gb-x-a']);
      expect(TtsSpeaker.chooseVoices([v('hi', 'hi-IN')]), isEmpty);
    });
  });
}
