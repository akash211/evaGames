// Bundled voice clips: random engine among those with the clip, never 3x the same engine in a row when another
// exists, TTS fallback for names without clips; names match trimmed and case-insensitively.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:fashion_studio/engine/voice/clip_router.dart';
import 'package:fashion_studio/engine/voice/phrase_bank.dart';
import 'package:fashion_studio/engine/voice/voice_coach.dart';
import 'package:flutter_test/flutter_test.dart';

ClipIndex idx() => ClipIndex.fromJson(jsonEncode({
      'engines': {
        'elevenlabs': {'eva': ['equip_01', 'equip_02'], 'mishika': ['equip_01']},
        'parler': {'eva': ['equip_01', 'equip_03'], 'mishika': ['equip_01', 'equip_02']},
      }
    }));

class _FakeTts implements Speaker {
  final said = <String>[];
  @override
  bool get available => true;
  @override
  bool get speaking => false;
  @override
  Future<void> speak(String text) async => said.add(text);
  @override
  Future<void> stop() async {}
}

class _FakeClips implements ClipPlayer {
  final played = <String>[];
  bool fail = false;
  @override
  bool get playing => false;
  @override
  Future<void> play(String asset) async {
    if (fail) throw Exception('decode error');
    played.add(asset);
  }

  @override
  Future<void> stop() async {}
}

void main() {
  test('names match trimmed and case-insensitively', () {
    final i = idx();
    expect(i.enginesFor('  EVA ', 'equip_01'), ['elevenlabs', 'parler']);
    expect(i.enginesFor('Mishika', 'equip_02'), ['parler']);
    expect(i.enginesFor('Eva', 'equip_03'), ['parler']);
    expect(ClipIndex.path('parler', ' Eva', 'equip_01'), 'assets/audio/voice/parler/eva/equip_01.ogg');
  });

  test('no clip for the name or line: TTS', () {
    final r = ClipRouter(idx(), random: math.Random(1));
    expect(r.choose('Zoya', 'equip_01').isClip, isFalse);
    expect(r.choose('Eva', 'equip_09').isClip, isFalse);
  });

  test('both engines get used, never the same one three times in a row', () {
    for (var seed = 0; seed < 20; seed++) {
      final r = ClipRouter(idx(), random: math.Random(seed));
      final seq = [for (var k = 0; k < 300; k++) r.choose('Eva', 'equip_01').engine!];
      for (var k = 2; k < seq.length; k++) {
        expect(seq[k] == seq[k - 1] && seq[k] == seq[k - 2], isFalse, reason: 'seed $seed at $k');
      }
      expect(seq.toSet(), {'elevenlabs', 'parler'});
    }
  });

  test('a single engine with the clip is used every time', () {
    final r = ClipRouter(idx(), random: math.Random(3));
    expect({for (var k = 0; k < 10; k++) r.choose('mishika', 'equip_02').engine}, {'parler'});
  });

  test('coach plays the clip, falls back to TTS when the clip fails or is missing', () async {
    final tts = _FakeTts(), clips = _FakeClips();
    final events = <String>[];
    final coach = VoiceCoach(tts: tts, clips: clips, router: ClipRouter(idx(), random: math.Random(2)), onEvent: events.add);
    const line = PhraseLine('Fabulous look, Eva!', 'Fabulous look Eva!', id: 'equip_01');
    expect((await coach.say(line, 'Eva')).isClip, isTrue);
    expect(clips.played.single, startsWith('assets/audio/voice/'));
    expect(tts.said, isEmpty);
    clips.fail = true;
    expect((await coach.say(line, 'Eva')).isClip, isFalse);
    expect(tts.said, ['Fabulous look Eva!']);
    expect((await coach.say(const PhraseLine('Hi, Zoya!', 'Hi Zoya!', id: 'greeting_01'), 'Zoya')).isClip, isFalse);
    expect(tts.said.last, 'Hi Zoya!');
    expect(events.join('\n').toLowerCase(), isNot(contains('eva')), reason: 'never log the name');
    expect(events.join('\n').toLowerCase(), isNot(contains('zoya')));
  });

  test('line ids match the bundled clip files', () {
    final bank = PhraseBank.fromJson(File('assets/packs/core/phrases.json').readAsStringSync(), random: math.Random(1));
    final ids = {for (var k = 0; k < 400; k++) bank.pickLine('equip', 'Eva')!.id};
    expect(ids, contains('equip_01'));
    expect(ids.every((id) => RegExp(r'^equip_\d\d$').hasMatch(id)), isTrue);
    final f = File('assets/audio/voice/index.json');
    if (f.existsSync()) {
      final i = ClipIndex.fromJson(f.readAsStringSync());
      for (final e in i.engineNames) {
        for (final id in i.enginesFor('eva', 'equip_01').isEmpty ? <String>[] : ['equip_01']) {
          expect(File(ClipIndex.path(e, 'eva', id)).existsSync() || !i.enginesFor('eva', id).contains(e), isTrue);
        }
      }
    }
  });
}
