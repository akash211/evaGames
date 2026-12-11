import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Whether the studio should use the roomy layout (side panel, item grid): tablets and landscape.
bool isRoomy(Size screen) => screen.shortestSide >= 600 || screen.width > screen.height;

/// Every item in a category, all reachable.
///
/// Phones (portrait): one horizontal row with momentum scrolling. Tiles are sized so the last visible tile
/// is cut about in half, which tells a child "there is more this way", and the edges fade.
/// Tablets and landscape ([grid] true): a vertically scrolling grid that fills the panel.
class ItemCarousel extends StatelessWidget {
  const ItemCarousel({
    super.key,
    required this.count,
    required this.tileBuilder,
    required this.grid,
    this.tile = 92,
    this.gap = 12,
  });

  final int count;
  final Widget Function(BuildContext context, int index, double tile) tileBuilder;
  final bool grid;
  final double tile;
  final double gap;

  static const physics = BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  static const padding = 16.0;

  /// Tile size for a row of [width]: close to [tile], adjusted so the last visible tile peeks by ~45%.
  static double peekTile(double width, double tile, double gap, int count) {
    final avail = width - padding;
    final fits = (avail + gap) / (tile + gap);
    if (count <= fits.floor()) return tile; // everything fits: no peek needed
    final whole = math.max(1, (fits - 0.45).round());
    return ((avail + gap) / (whole + 0.45) - gap).clamp(tile * 0.85, tile * 1.2);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (grid) {
          final cols = math.max(1, ((box.maxWidth - padding * 2 + gap) / (tile + gap)).floor());
          final t = (box.maxWidth - padding * 2 - gap * (cols - 1)) / cols;
          return GridView.builder(
            key: const Key('carousel_grid'),
            physics: physics,
            padding: const EdgeInsets.all(padding),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: gap,
              crossAxisSpacing: gap,
            ),
            itemCount: count,
            itemBuilder: (context, i) => tileBuilder(context, i, t),
          );
        }
        final t = peekTile(box.maxWidth, tile, gap, count);
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
            stops: [0, 10 / r.width, 1 - 22 / r.width, 1],
          ).createShader(r),
          child: ListView.separated(
            key: const Key('carousel'),
            scrollDirection: Axis.horizontal,
            physics: physics,
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: math.max(0, (box.maxHeight - t) / 2)),
            itemCount: count,
            separatorBuilder: (_, _) => SizedBox(width: gap),
            itemBuilder: (context, i) => Center(child: tileBuilder(context, i, t)),
          ),
        );
      },
    );
  }
}
