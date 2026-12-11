import 'dart:math' as math;
import 'dart:ui' as ui;

/// Sparkle burst (ARCHITECTURE.md section 5.2): textured sparkles radiate from an item's centre with
/// ease-out, fade and slight gravity. Particles live in a pre-allocated pool, so no allocation per frame.
/// Coordinates are template space; the avatar painter draws them on top of the avatar.
class SparkleBurst {
  SparkleBurst({math.Random? random}) : _rng = random ?? math.Random();

  static const maxParticles = 128;
  static const lifeSeconds = 1.1;
  static const tints = [
    ui.Color(0xFFFFFFFF), // white
    ui.Color(0xFFFFE08A), // topaz light
    ui.Color(0xFFFFB3CF), // ruby light
    ui.Color(0xFFD9C2FF), // amethyst light
    ui.Color(0xFFB8F1F4), // aqua light
  ];

  final math.Random _rng;
  final _x = List<double>.filled(maxParticles, 0);
  final _y = List<double>.filled(maxParticles, 0);
  final _vx = List<double>.filled(maxParticles, 0);
  final _vy = List<double>.filled(maxParticles, 0);
  final _born = List<double>.filled(maxParticles, -1e9);
  final _size = List<double>.filled(maxParticles, 0);
  final _spin = List<double>.filled(maxParticles, 0);
  final _tint = List<int>.filled(maxParticles, 0);
  int _next = 0;

  /// Spawns [count] sparkles inside [area] (template space), radiating from its centre.
  void burst(ui.Rect area, double now, {int? count}) {
    final n = count ?? 18 + _rng.nextInt(13); // 18-30
    final centre = area.center;
    for (var k = 0; k < n; k++) {
      final i = _next;
      _next = (_next + 1) % maxParticles;
      final a = _rng.nextDouble() * 2 * math.pi;
      final speed = 380 + _rng.nextDouble() * 520; // template px / s
      _x[i] = centre.dx + (_rng.nextDouble() - 0.5) * area.width * 0.35;
      _y[i] = centre.dy + (_rng.nextDouble() - 0.5) * area.height * 0.35;
      _vx[i] = math.cos(a) * speed;
      _vy[i] = math.sin(a) * speed * 0.8 - 120;
      _born[i] = now + _rng.nextDouble() * 0.12;
      _size[i] = 80 + _rng.nextDouble() * 110;
      _spin[i] = (_rng.nextDouble() - 0.5) * 2.4;
      _tint[i] = _rng.nextInt(tints.length);
    }
  }

  bool isActive(double now) {
    for (var i = 0; i < maxParticles; i++) {
      final age = now - _born[i];
      if (age >= 0 && age < lifeSeconds) return true;
    }
    return false;
  }

  /// Number of particles currently alive (for tests).
  int liveCount(double now) {
    var n = 0;
    for (var i = 0; i < maxParticles; i++) {
      final age = now - _born[i];
      if (age >= 0 && age < lifeSeconds) n++;
    }
    return n;
  }

  final _transforms = <ui.RSTransform>[];
  final _rects = <ui.Rect>[];
  final _colors = <ui.Color>[];

  void paint(ui.Canvas canvas, ui.Image texture, double now) {
    _transforms.clear();
    _rects.clear();
    _colors.clear();
    final src = ui.Rect.fromLTWH(0, 0, texture.width.toDouble(), texture.height.toDouble());
    for (var i = 0; i < maxParticles; i++) {
      final age = now - _born[i];
      if (age < 0 || age >= lifeSeconds) continue;
      final t = age / lifeSeconds;
      final travel = 1 - math.pow(1 - t, 3).toDouble(); // ease-out cubic
      final x = _x[i] + _vx[i] * lifeSeconds * 0.45 * travel;
      final y = _y[i] + _vy[i] * lifeSeconds * 0.45 * travel + 260 * t * t; // slight gravity
      final pop = t < 0.15 ? t / 0.15 : 1.0;
      final fade = t < 0.55 ? 1.0 : 1 - (t - 0.55) / 0.45;
      final twinkle = 0.75 + 0.25 * math.sin(age * 18 + i);
      final scale = _size[i] / texture.width * pop * twinkle;
      _transforms.add(
        ui.RSTransform.fromComponents(
          rotation: _spin[i] * age,
          scale: scale,
          anchorX: texture.width / 2,
          anchorY: texture.height / 2,
          translateX: x,
          translateY: y,
        ),
      );
      _rects.add(src);
      _colors.add(tints[_tint[i]].withValues(alpha: fade.clamp(0.0, 1.0)));
    }
    if (_transforms.isEmpty) return;
    canvas.drawAtlas(
      texture,
      _transforms,
      _rects,
      _colors,
      ui.BlendMode.modulate,
      null,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  }
}
