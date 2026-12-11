import 'dart:convert';
import 'dart:math' as math;

/// Pre-recorded voice clips bundled with the app (assets/audio/voice/index.json), rendered at build time by
/// tools/voice/*: `<engine>/<name>/<line_id>.ogg`. Names are stored lower-case.
class ClipIndex {
  ClipIndex(this._engines);

  /// engine -> name -> line ids
  final Map<String, Map<String, Set<String>>> _engines;

  static final empty = ClipIndex(const {});

  factory ClipIndex.fromJson(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    final engines = (j['engines'] as Map<String, dynamic>? ?? const {});
    return ClipIndex({
      for (final e in engines.entries)
        e.key: {
          for (final n in (e.value as Map<String, dynamic>).entries)
            n.key: {for (final l in n.value as List) l as String},
        },
    });
  }

  /// How a typed name is matched to clip folders: trimmed, lower-case.
  static String key(String name) => name.trim().toLowerCase();

  /// Engines that have a clip of [lineId] for [name], in a stable order.
  List<String> enginesFor(String name, String lineId) {
    final k = key(name);
    return [
      for (final e in (_engines.keys.toList()..sort()))
        if (_engines[e]![k]?.contains(lineId) ?? false) e,
    ];
  }

  Iterable<String> get engineNames => _engines.keys;

  bool hasName(String name) => _engines.values.any((m) => m.containsKey(key(name)));

  static String path(String engine, String name, String lineId) =>
      'assets/audio/voice/$engine/${key(name)}/$lineId.ogg';
}

/// What to say a line with: a bundled clip, or the on-device TTS (no clip for this name and line).
class VoiceChoice {
  const VoiceChoice.clip(String this.engine, String this.asset);
  const VoiceChoice.tts() : engine = null, asset = null;

  final String? engine;
  final String? asset;
  bool get isClip => asset != null;

  @override
  String toString() => isClip ? 'clip($engine)' : 'tts';
}

/// Picks an engine at random among those that have the clip, never the same engine three times in a row
/// when another one is available. Pure; the random source is injectable for tests.
class ClipRouter {
  ClipRouter(this.index, {math.Random? random}) : _rng = random ?? math.Random();

  final ClipIndex index;
  final math.Random _rng;
  final _recent = <String>[];

  VoiceChoice choose(String name, String lineId) {
    final engines = index.enginesFor(name, lineId);
    if (engines.isEmpty) return const VoiceChoice.tts();
    var options = engines;
    if (_recent.length >= 2 && _recent[_recent.length - 1] == _recent[_recent.length - 2]) {
      final others = engines.where((e) => e != _recent.last).toList();
      if (others.isNotEmpty) options = others;
    }
    final e = options[_rng.nextInt(options.length)];
    _recent.add(e);
    if (_recent.length > 2) _recent.removeAt(0);
    return VoiceChoice.clip(e, ClipIndex.path(e, name, lineId));
  }
}
