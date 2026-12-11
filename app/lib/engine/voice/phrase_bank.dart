import 'dart:convert';
import 'dart:math' as math;

/// One chosen line: [text] for the speech bubble (normal punctuation) and [speech] for the voice.
class PhraseLine {
  const PhraseLine(this.text, this.speech, {this.id = ''});
  final String text;
  final String speech;

  /// `<event>_<nn>` (nn = 1-based position in the event's list): the key of the bundled voice clips.
  final String id;
}

/// Lines per event, each with a {name} placeholder (assets/packs/core/phrases.json).
class PhraseBank {
  PhraseBank(Map<String, List<String>> lines, {math.Random? random}) : _lines = lines, _rng = random ?? math.Random();

  final Map<String, List<String>> _lines;
  final math.Random _rng;
  final _recent = <String, List<int>>{};

  factory PhraseBank.fromJson(String text, {math.Random? random}) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    return PhraseBank({
      for (final e in j.entries)
        if (e.value is List) e.key: [for (final s in e.value as List) s as String],
    }, random: random);
  }

  Iterable<String> get allLines => _lines.values.expand((l) => l);

  /// The spoken form of a template: commas right next to the name are dropped, so the TTS says
  /// "Fabulous Eva!" in one breath instead of "Fabulous … Eva".
  static String speechTemplate(String t) =>
      t.replaceAll(RegExp(r',\s*\{name\}'), ' {name}').replaceAll(RegExp(r'\{name\},\s*'), '{name} ');

  /// A line for [event] with [name] filled in. Avoids the last few lines of that event (up to a third of the list).
  PhraseLine? pickLine(String event, String name) {
    final list = _lines[event];
    if (list == null || list.isEmpty) return null;
    final recent = _recent.putIfAbsent(event, () => []);
    final memory = list.length ~/ 3;
    var i = _rng.nextInt(list.length);
    for (var tries = 0; tries < list.length && recent.contains(i); tries++) {
      i = (i + 1) % list.length;
    }
    recent.add(i);
    while (recent.length > memory) {
      recent.removeAt(0);
    }
    final t = list[i];
    return PhraseLine(
      t.replaceAll('{name}', name),
      speechTemplate(t).replaceAll('{name}', name),
      id: '${event}_${(i + 1).toString().padLeft(2, '0')}',
    );
  }

  /// The bubble text of [pickLine].
  String? pick(String event, String name) => pickLine(event, name)?.text;
}
