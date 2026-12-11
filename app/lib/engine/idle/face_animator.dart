import 'dart:math' as math;

/// Eye and mouth states of the living face (ARCHITECTURE 5.1, ART_DIRECTION 6). The base body shows the
/// default (open eyes, gentle smile); other states are face sub-layers.
enum EyeState { open, half, closed, giggle }

enum MouthState { smile, bigsmile, giggle }

class FaceFrame {
  const FaceFrame(this.eyes, this.mouth);
  final EyeState eyes;
  final MouthState mouth;

  static const rest = FaceFrame(EyeState.open, MouthState.smile);

  @override
  bool operator ==(Object other) => other is FaceFrame && other.eyes == eyes && other.mouth == mouth;

  @override
  int get hashCode => Object.hash(eyes, mouth);

  @override
  String toString() => 'FaceFrame($eyes, $mouth)';
}

enum Reaction { smile, giggle }

/// Blinks at random intervals and plays short reactions. Pure: feed it a monotonic clock (seconds).
///
/// Blink: every 2.5-6 s (sometimes a double blink), frames open -> half -> closed -> half -> open over 160 ms
/// (40 ms half, 80 ms closed, 40 ms half; ART_DIRECTION 8). Reactions last 1.2 s: smile = big smile (eyes keep
/// blinking); giggle = closed happy eyes + big open smile + a small bounce.
class FaceAnimator {
  FaceAnimator({math.Random? random, double startAt = 0}) : _rng = random ?? math.Random() {
    _nextBlink = startAt + _interval();
  }

  static const blinkSeconds = 0.16;
  static const minInterval = 2.5;
  static const maxInterval = 6.0;
  static const reactionSeconds = 1.2;
  static const doubleBlinkChance = 0.15;

  /// Equips closer together than this count as "in a row" for the giggle.
  static const rowGapSeconds = 6.0;
  static const giggleEvery = 3;

  final math.Random _rng;
  late double _nextBlink;
  double _blinkStart = -1e9;
  double _reactStart = -1e9;
  Reaction _reaction = Reaction.smile;
  double _lastEquip = -1e9;
  int _row = 0;

  double _interval() => minInterval + _rng.nextDouble() * (maxInterval - minInterval);

  /// Starts [r] now (interrupts a running reaction).
  void react(Reaction r, double now) {
    _reaction = r;
    _reactStart = now;
  }

  /// An item was equipped: smile, or giggle on every third item in a row. Returns the reaction played.
  Reaction onEquip(double now) {
    _row = now - _lastEquip <= rowGapSeconds ? _row + 1 : 1;
    _lastEquip = now;
    final r = _row % giggleEvery == 0 ? Reaction.giggle : Reaction.smile;
    react(r, now);
    return r;
  }

  bool _reacting(double now) => now - _reactStart >= 0 && now - _reactStart < reactionSeconds;

  /// Eye state [t] seconds into a blink.
  static EyeState blinkEyes(double t) {
    if (t < 0 || t >= blinkSeconds) return EyeState.open;
    if (t < 0.04) return EyeState.half;
    if (t < 0.12) return EyeState.closed;
    return EyeState.half;
  }

  /// The face to draw at [now]. Advances the blink schedule; call with a non-decreasing clock.
  FaceFrame frameAt(double now) {
    if (now >= _nextBlink) {
      _blinkStart = _nextBlink;
      final dbl = _rng.nextDouble() < doubleBlinkChance;
      _nextBlink = _blinkStart + (dbl ? blinkSeconds + 0.12 : _interval());
      if (now - _blinkStart >= blinkSeconds) {
        // the app was paused; don't replay stale blinks
        _blinkStart = -1e9;
        if (now >= _nextBlink) _nextBlink = now + _interval();
      }
    }
    if (_reacting(now) && _reaction == Reaction.giggle) {
      return const FaceFrame(EyeState.giggle, MouthState.giggle);
    }
    final eyes = blinkEyes(now - _blinkStart);
    final mouth = _reacting(now) ? MouthState.bigsmile : MouthState.smile;
    return FaceFrame(eyes, mouth);
  }

  /// Extra whole-avatar scale for the giggle bounce (1.0 when still): two quick soft hops.
  double bounceAt(double now) {
    if (!_reacting(now) || _reaction != Reaction.giggle) return 1;
    final t = (now - _reactStart) / reactionSeconds;
    return 1 + 0.012 * math.sin(t * 4 * math.pi).abs() * (1 - t);
  }
}
