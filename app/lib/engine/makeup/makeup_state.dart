import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show immutable, mapEquals;

/// The makeup subsections (0.3): each is one tint channel through a face mask or a procedural shape.
enum MakeupKind {
  lipstick('Lipstick'),
  gloss('Lip gloss'),
  blush('Blush'),
  liner('Kajal & liner'),
  lashes('Eyelashes'),
  eyeshadow('Eyeshadow'),
  highlight('Glow powder'),
  shimmer('Shimmer'),
  gems('Face gems');

  const MakeupKind(this.label);
  final String label;

  /// Style shapes offered for this kind (first = default). Empty: no style choice.
  List<String> get styles => switch (this) {
    liner => const ['thin', 'wing', 'cat', 'kajal'],
    lashes => const ['natural', 'flutter', 'doll'],
    eyeshadow => const ['soft', 'sparkle'],
    gems => const ['bindi', 'corners', 'cheek', 'crown'],
    _ => const [],
  };

  /// Twelve quick colours per kind (kid-friendly, all modest/playful).
  List<Color> get quickColors => switch (this) {
    lipstick => _lips,
    gloss => _gloss,
    blush => _blush,
    liner || lashes => _liner,
    eyeshadow => _shadow,
    highlight => _glow,
    shimmer => _sparkle,
    gems => _gems,
  };

  Color get defaultColor => quickColors.first;
}

const _lips = [
  Color(0xFFE8457A),
  Color(0xFFFF6F61),
  Color(0xFFD63A5A),
  Color(0xFFB5305E),
  Color(0xFFFF8FAB),
  Color(0xFFF4A3B5),
  Color(0xFFC0392B),
  Color(0xFFE76F51),
  Color(0xFF9B5DE5),
  Color(0xFFDA8A67),
  Color(0xFFFF5D8F),
  Color(0xFF8E3B5E),
];
const _gloss = [
  Color(0xFFFFFFFF),
  Color(0xFFFFC2D4),
  Color(0xFFFFD6A5),
  Color(0xFFE0BBFF),
  Color(0xFFFFADAD),
  Color(0xFFFDFFB6),
  Color(0xFFCAFFBF),
  Color(0xFF9BF6FF),
  Color(0xFFFFB5E8),
  Color(0xFFFFE5EC),
  Color(0xFFF9B934),
  Color(0xFFBDB2FF),
];
const _blush = [
  Color(0xFFFF8FA3),
  Color(0xFFFFA07A),
  Color(0xFFF07167),
  Color(0xFFE5989B),
  Color(0xFFFFB4A2),
  Color(0xFFD291BC),
  Color(0xFFFF7096),
  Color(0xFFF4978E),
  Color(0xFFE76F51),
  Color(0xFFC77DFF),
  Color(0xFFFFAFCC),
  Color(0xFFB56576),
];
const _liner = [
  Color(0xFF1E1420),
  Color(0xFF3D2350),
  Color(0xFF4A2C1D),
  Color(0xFF1D3557),
  Color(0xFF4361EE),
  Color(0xFF2BB673),
  Color(0xFF9B5DE5),
  Color(0xFFE8457A),
  Color(0xFF34C6CF),
  Color(0xFFF9B934),
  Color(0xFF6D597A),
  Color(0xFF7F5539),
];
const _shadow = [
  Color(0xFFFFB5E8),
  Color(0xFFC7A6F0),
  Color(0xFFF9D976),
  Color(0xFF9BF6FF),
  Color(0xFFB9FBC0),
  Color(0xFFFFC09F),
  Color(0xFFE8457A),
  Color(0xFF4361EE),
  Color(0xFF2BB673),
  Color(0xFFD4A373),
  Color(0xFF9B5DE5),
  Color(0xFFFF8FAB),
];
const _glow = [
  Color(0xFFFFF4E6),
  Color(0xFFFFE5EC),
  Color(0xFFFFF3B0),
  Color(0xFFE2ECE9),
  Color(0xFFF0E6FF),
  Color(0xFFFFDAC1),
  Color(0xFFFCF6BD),
  Color(0xFFD0F4DE),
  Color(0xFFE4C1F9),
  Color(0xFFFFD6E0),
  Color(0xFFF1C0E8),
  Color(0xFFFFFFFF),
];
const _sparkle = [
  Color(0xFFFFFFFF),
  Color(0xFFF9B934),
  Color(0xFFFFB5E8),
  Color(0xFF9BF6FF),
  Color(0xFFC7A6F0),
  Color(0xFFB9FBC0),
  Color(0xFFFF8FAB),
  Color(0xFFFDFFB6),
  Color(0xFFBDB2FF),
  Color(0xFFFFC09F),
  Color(0xFFA0C4FF),
  Color(0xFFFFD6A5),
];
const _gems = [
  Color(0xFFE63946),
  Color(0xFFE8457A),
  Color(0xFF9B5DE5),
  Color(0xFF4361EE),
  Color(0xFF34C6CF),
  Color(0xFF2BB673),
  Color(0xFFF9B934),
  Color(0xFFFFFFFF),
  Color(0xFFFF8FAB),
  Color(0xFFC0392B),
  Color(0xFF6A4C93),
  Color(0xFFFFB703),
];

/// One applied makeup channel: colour, size (0 small, 1 medium, 2 bold), intensity 0..1 and a style.
@immutable
class MakeupLayer {
  const MakeupLayer({required this.color, this.size = 1, this.intensity = 0.7, this.style = ''});

  final Color color;
  final int size;
  final double intensity;
  final String style;

  MakeupLayer copyWith({Color? color, int? size, double? intensity, String? style}) => MakeupLayer(
    color: color ?? this.color,
    size: size ?? this.size,
    intensity: intensity ?? this.intensity,
    style: style ?? this.style,
  );

  Map<String, dynamic> toJson() => {'color': color.toARGB32(), 'size': size, 'intensity': intensity, 'style': style};

  factory MakeupLayer.fromJson(Map<String, dynamic> j) => MakeupLayer(
    color: Color(j['color'] as int),
    size: ((j['size'] as int?) ?? 1).clamp(0, 2),
    intensity: ((j['intensity'] as num?) ?? 0.7).toDouble().clamp(0.0, 1.0),
    style: (j['style'] as String?) ?? '',
  );

  @override
  bool operator ==(Object other) =>
      other is MakeupLayer &&
      other.color == color &&
      other.size == size &&
      other.intensity == intensity &&
      other.style == style;

  @override
  int get hashCode => Object.hash(color, size, intensity, style);
}

/// All makeup on the doll. Missing kind = not applied.
@immutable
class MakeupState {
  const MakeupState([this.layers = const {}]);

  static const none = MakeupState();

  final Map<MakeupKind, MakeupLayer> layers;

  bool get isEmpty => layers.isEmpty;
  MakeupLayer? operator [](MakeupKind k) => layers[k];

  MakeupState put(MakeupKind k, MakeupLayer l) => MakeupState(Map.unmodifiable({...layers, k: l}));
  MakeupState remove(MakeupKind k) => MakeupState(Map.unmodifiable({...layers}..remove(k)));

  Map<String, dynamic> toJson() => {for (final e in layers.entries) e.key.name: e.value.toJson()};

  factory MakeupState.fromJson(Map<String, dynamic> j) => MakeupState(
    Map.unmodifiable({
      for (final k in MakeupKind.values)
        if (j[k.name] is Map<String, dynamic>) k: MakeupLayer.fromJson(j[k.name] as Map<String, dynamic>),
    }),
  );

  @override
  bool operator ==(Object other) => other is MakeupState && mapEquals(other.layers, layers);

  @override
  int get hashCode => Object.hashAllUnordered(layers.entries.map((e) => Object.hash(e.key, e.value)));
}
