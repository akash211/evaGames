// Every item in a category must be reachable: built by the lazy list and scrolled into view (phones),
// or reachable in the grid (tablets, landscape).
import 'package:fashion_studio/features/studio/item_carousel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget host(Size size, {required bool grid, int count = 15, List<int>? tapped}) => MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: ItemCarousel(
                grid: grid,
                count: count,
                tileBuilder: (context, i, t) => GestureDetector(
                  key: Key('tile_$i'),
                  onTap: () => tapped?.add(i),
                  child: Container(width: t, height: t, color: Colors.pink),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('phone row: every item can be scrolled to and tapped', (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(host(const Size(411, 120), grid: false, tapped: tapped));
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 15; i++) {
      await tester.scrollUntilVisible(find.byKey(Key('tile_$i')), 80, scrollable: list);
      await tester.ensureVisible(find.byKey(Key('tile_$i')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('tile_$i')));
    }
    expect(tapped, List.generate(15, (i) => i));
  });

  testWidgets('phone row: a fling scrolls with momentum to the far end', (tester) async {
    await tester.pumpWidget(host(const Size(411, 120), grid: false));
    expect(find.byKey(const Key('tile_14')), findsNothing);
    for (var i = 0; i < 4; i++) {
      await tester.fling(find.byKey(const Key('carousel')), const Offset(-400, 0), 2500);
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('tile_14')).hitTestable(), findsOneWidget);
  });

  testWidgets('phone row: the last visible tile peeks, so children can see there is more', (tester) async {
    await tester.pumpWidget(host(const Size(411, 120), grid: false));
    final rowRight = tester.getRect(find.byType(ItemCarousel)).right;
    final cut = [
      for (var i = 0; i < 15; i++)
        if (find.byKey(Key('tile_$i')).evaluate().isNotEmpty) tester.getRect(find.byKey(Key('tile_$i'))),
    ].where((r) => r.left < rowRight && r.right > rowRight);
    expect(cut, hasLength(1));
    final visible = (rowRight - cut.single.left) / cut.single.width;
    expect(visible, inInclusiveRange(0.25, 0.75));
  });

  testWidgets('tablet grid: every item is reachable', (tester) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final tapped = <int>[];
    await tester.pumpWidget(host(const Size(800, 228), grid: true, count: 30, tapped: tapped));
    expect(find.byKey(const Key('carousel_grid')), findsOneWidget);
    final grid = find.byType(Scrollable).first;
    for (var i = 0; i < 30; i++) {
      await tester.scrollUntilVisible(find.byKey(Key('tile_$i')), 60, scrollable: grid);
      await tester.ensureVisible(find.byKey(Key('tile_$i')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('tile_$i')));
    }
    expect(tapped, List.generate(30, (i) => i));
  });

  test('roomy layout on tablets and landscape only', () {
    expect(isRoomy(const Size(411, 914)), isFalse);
    expect(isRoomy(const Size(914, 411)), isTrue);
    expect(isRoomy(const Size(800, 1280)), isTrue);
  });
}
