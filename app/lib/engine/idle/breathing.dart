import 'dart:math' as math;

/// Idle breathing (ARCHITECTURE.md section 5.1): whole avatar scaleY 1.000 <-> 1.006, anchored at the
/// feet, 3.4 s sine loop.
const breathPeriodSeconds = 3.4;
const breathAmplitude = 0.006;

/// Feet anchor in template space (ASSET_MANIFEST.md section 2, `feet_ground`).
const feetGround = (512.0, 1880.0);

double breathScaleY(double seconds) {
  final phase = 2 * math.pi * seconds / breathPeriodSeconds;
  return 1 + breathAmplitude * 0.5 * (1 - math.cos(phase));
}
