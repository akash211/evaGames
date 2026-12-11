import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:fashion_studio/data/catalog.dart';
import 'package:fashion_studio/engine/avatar/slot.dart';
import 'package:fashion_studio/engine/avatar/slot_rules.dart';
import 'package:fashion_studio/engine/compete/challenge.dart';
import 'package:fashion_studio/engine/makeup/makeup_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final catalog = Catalog.fromPackJson(File('assets/packs/core/pack.json').readAsStringSync());
  final colours = ItemColours.fromJson(File('assets/packs/core/item_colours.json').readAsStringSync());
  final book = ThemeBook.fromJson(File('assets/packs/core/themes.json').readAsStringSync());
  final scorer = StyleScorer(catalog, colours);

  test('themes load, each has tags, colours and a known scene', () {
    expect(book.themes.length, greaterThanOrEqualTo(8));
    for (final t in book.themes) {
      expect(t.tags, isNotEmpty);
      expect(t.colours, isNotEmpty);
      expect(['studio', 'garden', 'beach', 'night', 'castle', 'candy', 'snow', 'runway'], contains(t.backdrop));
    }
    expect(colours.byItem.length, catalog.items.length, reason: 're-run tools/assets/item_colours.py');
  });

  test('child stars never below 3; empty look scores low', () {
    final s = scorer.score(const Look({Slot.hair: 'hair_bob_wavy'}), MakeupState.none, book.themes.first, child: true);
    expect(s.stars.values, everyElement(3));
    expect(s.total, lessThan(0.6));
  });

  test('colour harmony: same family and neutrals beat clashing hues', () {
    expect(StyleScorer.pairHarmony(const Color(0xFFE8457A), const Color(0xFFFF6F91)), 1);
    expect(StyleScorer.pairHarmony(const Color(0xFFE8457A), const Color(0xFFFFFFFF)), greaterThan(0.8));
    expect(StyleScorer.pairHarmony(const Color(0xFFE8457A), const Color(0xFF9ACD32)), lessThan(0.8));
  });

  /// An engaged child: the best-fitting dress, shoes, two accessories and three makeup channels.
  (Look, MakeupState) engaged(ChallengeTheme t) {
    ItemSpec best(Slot s) => catalog.items
        .where((i) => i.slot == s)
        .reduce((a, b) => StyleScorer.tagScore(a, t) >= StyleScorer.tagScore(b, t) ? a : b);
    var look = const Look({Slot.hair: 'hair_bob_wavy'});
    for (final s in [Slot.dress, Slot.shoes, Slot.necklace, Slot.hairAcc]) {
      final i = best(s);
      look = SlotRules.tap(look, i.id, i.slot).$1;
    }
    final mk = MakeupState({
      MakeupKind.lipstick: MakeupLayer(color: t.colours.first),
      MakeupKind.blush: const MakeupLayer(color: Color(0xFFFF8FA3)),
      MakeupKind.eyeshadow: MakeupLayer(color: t.colours.last),
    });
    return (look, mk);
  }

  test('the AI dresses for the theme but lands a little below an engaged child', () {
    var aiSum = 0.0, childSum = 0.0, aiWins = 0, n = 0;
    for (final t in book.themes) {
      final (cl, cm) = engaged(t);
      final child = scorer.score(cl, cm, t, child: true);
      for (var seed = 0; seed < 25; seed++) {
        final ai = AiStylist(catalog, colours, random: math.Random(seed));
        final steps = ai.plan(t);
        expect(steps, isNotEmpty);
        final (look, makeup) = AiStylist.apply(catalog, steps);
        expect(look.equipped.containsKey(Slot.dress) || look.equipped.containsKey(Slot.top), isTrue);
        final s = scorer.score(look, makeup, t, child: false);
        aiSum += s.total;
        childSum += child.total;
        if (s.totalStars > child.totalStars) aiWins++;
        n++;
      }
    }
    final ai = aiSum / n, kid = childSum / n;
    // ignore: avoid_print
    print(
      'mean total: AI ${ai.toStringAsFixed(2)}, engaged child ${kid.toStringAsFixed(2)}, AI wins ${aiWins * 100 ~/ n}%',
    );
    expect(ai, lessThan(kid));
    expect(ai, greaterThan(kid * 0.7), reason: 'the rival should still look good');
    expect(aiWins / n, lessThan(0.3));
  });
}
