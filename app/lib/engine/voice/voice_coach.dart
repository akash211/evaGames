import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';

import 'clip_router.dart';
import 'phrase_bank.dart';
import 'voice_pacer.dart';

/// Something that can say a line out loud. Lets tests run without the platform TTS.
abstract class Speaker {
  bool get available;
  bool get speaking;
  Future<void> speak(String text);
  Future<void> stop();
}

/// Android TextToSpeech through flutter_tts, offline voices only (ARCHITECTURE 6): the app has no network
/// permission, so a network voice could not work anyway. If no offline English voice is installed,
/// [available] stays false and the app shows speech bubbles only.
class TtsSpeaker implements Speaker {
  TtsSpeaker({VoiceStyler? styler}) : _styler = styler ?? VoiceStyler();

  final _tts = FlutterTts();
  final VoiceStyler _styler;
  final _voices = <Map<String, String>>[];
  int _current = -1;
  bool _available = false;
  bool _speaking = false;

  /// Android's "normal" speech rate in flutter_tts.
  static const _normalRate = 0.5;

  @override
  bool get available => _available;

  @override
  bool get speaking => _speaking;

  /// Offline English voices, best first: all en-IN voices (Indian names sound right), else the single best
  /// of en-GB / other English.
  static List<Map<String, String>> chooseVoices(List<Map<String, String>> all) {
    final english = [
      for (final m in all)
        if (m['network_required'] == '0' && (m['locale'] ?? '').toLowerCase().startsWith('en')) m,
    ];
    String loc(Map<String, String> m) => m['locale']!.toLowerCase().replaceAll('_', '-');
    final indian = [
      for (final m in english)
        if (loc(m).startsWith('en-in')) m,
    ]..sort((a, b) => a['name']!.compareTo(b['name']!));
    if (indian.isNotEmpty) return indian;
    int rank(Map<String, String> m) => loc(m).startsWith('en-gb') ? 0 : 1;
    english.sort((a, b) => rank(a).compareTo(rank(b)));
    return english.take(1).toList();
  }

  Future<void> init() async {
    try {
      final raw = (await _tts.getVoices as List?) ?? const [];
      _voices.addAll(
        chooseVoices([
          for (final v in raw) Map<String, String>.from((v as Map).map((k, val) => MapEntry('$k', '$val'))),
        ]),
      );
      if (_voices.isEmpty) {
        debugPrint('voice: no offline English voice installed; speech bubbles only');
        return;
      }
      await _useVoice(0);
      await _tts.setSpeechRate(_normalRate);
      await _tts.setPitch(1.1);
      _tts.setStartHandler(() => _speaking = true);
      _tts.setCompletionHandler(() => _speaking = false);
      _tts.setCancelHandler(() => _speaking = false);
      _tts.setErrorHandler((_) => _speaking = false);
      _available = true;
      debugPrint('voice: ${_voices.map((v) => '${v['name']} (${v['locale']})').join(', ')}, offline');
    } catch (e) {
      debugPrint('voice: TTS unavailable ($e)');
    }
  }

  Future<void> _useVoice(int i) async {
    if (i == _current) return;
    _current = i;
    await _tts.setVoice({'name': _voices[i]['name']!, 'locale': _voices[i]['locale']!});
  }

  /// Says [text] as one utterance, with a fresh pitch, rate and (if several are installed) voice.
  @override
  Future<void> speak(String text) async {
    if (!_available) return;
    _speaking = true;
    final style = _styler.next(_voices.length);
    try {
      await _useVoice(style.voiceIndex);
      await _tts.setPitch(style.pitch);
      await _tts.setSpeechRate(_normalRate * style.rate);
    } catch (e) {
      debugPrint('voice: style not applied ($e)');
    }
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    _speaking = false;
    if (_available) await _tts.stop();
  }
}

/// A silent speaker (tests, or before TTS is ready).
class SilentSpeaker implements Speaker {
  @override
  bool get available => false;
  @override
  bool get speaking => false;
  @override
  Future<void> speak(String text) async {}
  @override
  Future<void> stop() async {}
}

/// Plays a bundled clip. Lets tests run without the platform audio player.
abstract class ClipPlayer {
  bool get playing;
  Future<void> play(String asset);
  Future<void> stop();
}

class JustAudioClipPlayer implements ClipPlayer {
  final _player = AudioPlayer();
  bool _playing = false;

  JustAudioClipPlayer() {
    _player.playerStateStream.listen((s) {
      _playing = s.playing && s.processingState != ProcessingState.completed;
    });
  }

  @override
  bool get playing => _playing;

  @override
  Future<void> play(String asset) async {
    _playing = true;
    try {
      await _player.setAsset(asset);
      unawaited(_player.play());
    } catch (_) {
      _playing = false;
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    _playing = false;
    await _player.stop();
  }
}

class SilentClipPlayer implements ClipPlayer {
  @override
  bool get playing => false;
  @override
  Future<void> play(String asset) async {}
  @override
  Future<void> stop() async {}
}

/// The coach's voice: a bundled clip of the line for the child's name when one exists (ElevenLabs or Indic
/// Parler, picked by [ClipRouter]), otherwise the on-device TTS with the randomised warm settings.
class VoiceCoach implements Speaker {
  VoiceCoach({required this.tts, required this.clips, required this.router, this.onEvent});

  final Speaker tts;
  final ClipPlayer clips;
  final ClipRouter router;

  /// Diagnostics hook (the file log): engine choices and failures. Never receives the child's name.
  final void Function(String event)? onEvent;

  @override
  bool get available => tts.available || router.index != ClipIndex.empty;

  @override
  bool get speaking => tts.speaking || clips.playing;

  /// Says [line] (picked for [name]) with a clip if there is one, else with the TTS.
  Future<VoiceChoice> say(PhraseLine line, String name) async {
    // one voice at a time: whatever is still playing (a clip or a TTS line) stops first, and a line that was
    // overtaken by a newer one while it waited is dropped
    final gen = ++_gen;
    await clips.stop();
    await tts.stop();
    final choice = router.choose(name, line.id);
    if (gen != _gen) return choice;
    if (choice.isClip) {
      try {
        await clips.play(choice.asset!);
        if (gen != _gen) await clips.stop();
        onEvent?.call('voice: ${line.id} clip ${choice.engine}');
        return choice;
      } catch (e) {
        onEvent?.call('voice: clip ${choice.engine} ${line.id} failed (${e.runtimeType}); using TTS');
      }
    }
    onEvent?.call('voice: ${line.id} tts${tts.available ? '' : ' (unavailable: bubble only)'}');
    if (gen != _gen) return const VoiceChoice.tts();
    await tts.speak(line.speech);
    return const VoiceChoice.tts();
  }

  @override
  Future<void> speak(String text) => tts.speak(text);

  int _gen = 0;

  @override
  Future<void> stop() async {
    _gen++; // a line still being prepared will not start
    await clips.stop();
    await tts.stop();
  }
}
