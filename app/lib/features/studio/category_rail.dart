import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/catalog.dart';
import 'categories.dart';
import 'item_carousel.dart';

/// The studio's category rail: one painted-icon tile per category. "Coming soon" tiles are greyed with a
/// golden sparkle badge (no lock: nothing is ever locked or paid).
class CategoryRail extends StatelessWidget {
  const CategoryRail({
    super.key,
    required this.selected,
    this.catalog,
    required this.onTap,
    this.axis = Axis.horizontal,
  });

  final String selected;

  /// Decides which item categories are live (have items); null while loading.
  final Catalog? catalog;
  final ValueChanged<StudioCategory> onTap;
  final Axis axis;

  static const tileW = 84.0;
  static const tileH = 100.0;

  @override
  Widget build(BuildContext context) {
    // 0.4 preview: the models other than Eva show only the sections that work for them (no "coming soon" tiles)
    final c0 = catalog;
    final cats = c0 != null && c0.face == null
        ? [for (final c in studioCategories) if (c.isLive(c0)) c]
        : studioCategories;
    Widget tile(StudioCategory c) => _CategoryTile(
      key: Key('cat_${c.id}'),
      category: c,
      selected: c.id == selected,
      live: c.isLive(catalog),
      onTap: () => onTap(c),
    );
    if (axis == Axis.vertical) {
      // Side panel (tablets, landscape): one scrolling column of tiles beside the item grid.
      return ListView.separated(
        key: const Key('category_rail'),
        physics: ItemCarousel.physics,
        padding: const EdgeInsets.symmetric(vertical: 10),
        itemCount: cats.length,
        separatorBuilder: (_, _) => const SizedBox(height: 2),
        itemBuilder: (_, i) => Center(child: tile(cats[i])),
      );
    }
    return SizedBox(
      height: tileH + 8,
      child: ListView.separated(
        key: const Key('category_rail'),
        scrollDirection: Axis.horizontal,
        physics: ItemCarousel.physics,
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
        itemCount: cats.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (_, i) => tile(cats[i]),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    super.key,
    required this.category,
    required this.selected,
    required this.live,
    required this.onTap,
  });

  final StudioCategory category;
  final bool selected;
  final bool live;
  final VoidCallback onTap;

  static const _grey = ColorFilter.matrix(<double>[
    0.33, 0.45, 0.12, 0, 30, //
    0.30, 0.48, 0.12, 0, 30,
    0.33, 0.43, 0.14, 0, 40,
    0, 0, 0, 0.6, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    Widget icon = Image.asset(
      category.icon,
      width: 58,
      height: 58,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => const SizedBox(width: 58, height: 58),
    );
    if (!live) icon = ColorFiltered(colorFilter: _grey, child: icon);
    return Semantics(
      button: true,
      selected: selected,
      label: live ? category.label : '${category.label}, coming soon',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: CategoryRail.tileW,
          height: CategoryRail.tileH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                children: [
                  AnimatedScale(
                    scale: selected ? 1.06 : 1,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutBack,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 70,
                      height: 70,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: selected
                              ? const [Color(0xFFFFD6E5), Color(0xFFFF9EC0)]
                              : live
                              ? const [Colors.white, Palette.cloudCream]
                              : const [Color(0xFFF4F1F6), Color(0xFFE9E4EE)],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: selected ? Palette.rubyPink : Colors.white, width: selected ? 4 : 2),
                        boxShadow: [
                          BoxShadow(
                            color: Palette.amethyst.withValues(alpha: live ? 0.22 : 0.1),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: icon,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    category.label,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: selected ? Palette.deepRuby : (live ? Palette.plumInk : const Color(0xFF9C90A6)),
                    ),
                  ),
                ],
              ),
              if (!live)
                const Positioned(
                  right: 2,
                  top: -4,
                  child: SizedBox(width: 26, height: 26, child: CustomPaint(painter: SparkleBadgePainter())),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small golden four-point sparkle with a tiny twin: the "coming soon" badge.
class SparkleBadgePainter extends CustomPainter {
  const SparkleBadgePainter();

  Path _star(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final rr = i.isEven ? r : r * 0.32;
      final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = Offset(size.width * 0.55, size.height * 0.5);
    final big = _star(c, r * 0.95);
    canvas.drawPath(big.shift(const Offset(0, 1.5)), Paint()..color = const Color(0x55A0522D));
    canvas.drawPath(
      big,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFFFF6C8), Color(0xFFFFD34D), Color(0xFFF2A516)],
          stops: [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawPath(
      big,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFD9861A),
    );
    canvas.drawPath(
      _star(Offset(size.width * 0.12, size.height * 0.18), r * 0.38),
      Paint()..color = const Color(0xFFFFC93C),
    );
  }

  @override
  bool shouldRepaint(SparkleBadgePainter oldDelegate) => false;
}
