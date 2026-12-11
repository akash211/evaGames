import 'dart:math' as math;

/// When the coach may talk (ARCHITECTURE 6): about [chance] of equips get a line, at least [minGapSeconds]
/// between lines, never over another line. The first equip of a session always speaks. Pure (the random
/// source is injectable), so the rules are unit-tested.
class VoicePacer {
  VoicePacer({this.chance = 0.45, this.minGapSeconds = 8, math.Random? random}) : _rng = random ?? math.Random();

  final double chance;
  final double minGapSeconds;
  final math.Random _rng;
  bool _first = true;
  double? _lastLineAt;

  /// Records that a line started at [now] (any line: greeting, equip, milestone).
  void lineSpoken(double now) {
    _lastLineAt = now;
    _first = false;
  }

  bool gapOk(double now) => _lastLineAt == null || now - _lastLineAt! >= minGapSeconds;

  /// An item was equipped at [now]. Returns true when a line should be said for it (and records it).
  bool onEquip(double now, {bool busy = false}) {
    if (busy || !gapOk(now)) return false;
    if (!_first && _rng.nextDouble() >= chance) return false;
    lineSpoken(now);
    return true;
  }
}

/// How one line is voiced: a little different every time so the coach sounds less robotic.
class VoiceStyle {
  const VoiceStyle(this.pitch, this.rate, this.voiceIndex);

  /// Android pitch (1.0 = normal).
  final double pitch;

  /// Speed relative to normal (1.0 = normal).
  final double rate;

  /// Which of the installed voices to use.
  final int voiceIndex;
}

class VoiceStyler {
  VoiceStyler({math.Random? random}) : _rng = random ?? math.Random();

  static const minPitch = 1.05, maxPitch = 1.25, minRate = 0.9, maxRate = 1.05;
  final math.Random _rng;
  int _turn = -1;

  /// Pitch and rate drawn per line; voices taken in turn when more than one is installed.
  VoiceStyle next(int voices) {
    _turn++;
    double between(double a, double b) => a + (b - a) * _rng.nextDouble();
    return VoiceStyle(between(minPitch, maxPitch), between(minRate, maxRate), voices <= 1 ? 0 : _turn % voices);
  }
}
