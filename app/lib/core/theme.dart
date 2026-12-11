import 'package:material_ui/material_ui.dart';

/// UI palette, ART_DIRECTION.md section 4.1 (pastel + jewel).
abstract final class Palette {
  static const cloudCream = Color(0xFFFFF7F2);
  static const blushMist = Color(0xFFFCE4EC);
  static const lilacMilk = Color(0xFFF3E8FF);
  static const rubyPink = Color(0xFFE8457A);
  static const deepRuby = Color(0xFFC2275C);
  static const sapphire = Color(0xFF4361EE);
  static const topazGold = Color(0xFFF9B934);
  static const emerald = Color(0xFF2BB673);
  static const amethyst = Color(0xFF9B5DE5);
  static const aquaGem = Color(0xFF34C6CF);
  static const plumInk = Color(0xFF3D2350);
}

/// Sizes in logical pixels (dp).
abstract final class Sizes {
  /// Smallest tap target anywhere in the app (kids' fingers).
  static const minTap = 56.0;
  static const carouselTile = 92.0;
  static const radius = 24.0;
}

ThemeData buildTheme() {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Palette.rubyPink,
      primary: Palette.rubyPink,
      secondary: Palette.sapphire,
      surface: Palette.cloudCream,
    ),
    scaffoldBackgroundColor: Palette.cloudCream,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    textTheme: const TextTheme(
      titleLarge: TextStyle(color: Palette.plumInk, fontWeight: FontWeight.w800, fontSize: 24),
    ),
  );
}
