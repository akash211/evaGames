import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/painting.dart' show HSVColor;

import '../../data/catalog.dart';
import '../avatar/slot.dart';
import '../avatar/slot_rules.dart';
import '../makeup/makeup_state.dart';

/// Challenge mode (ARCHITECTURE 8): themes, the rival's AI stylist and the style scorer. Pure Dart, so the
/// whole flow is testable without widgets.

class ChallengeTheme {
  const ChallengeTheme({
    required this.id,
    required this.name,
    required this.icon,
    required this.backdrop,
    required this.tags,
    required this.colours,
  });

  final String id;
  final String name;

  /// Material icon name (see challenge_screen.dart's icon map).
  final String icon;

  /// Photo Shoot scene used for the runway reveal.
  final String backdrop;

  /// Tag -> weight (1..3).
  final Map<String, int> tags;
  final List<Color> colours;

  factory ChallengeTheme.fromJson(Map<String, dynamic> j) => ChallengeTheme(
    id: j['id'] as String,
    name: j['name'] as String,
    icon: j['icon'] as String,
    backdrop: j['backdrop'] as String,
    tags: {for (final e in (j['tags'] as Map<String, dynamic>).entries) e.key: (e.value as num).toInt()},
    colours: [for (final c in j['colours'] as List) parseHex(c as String)],
  );
}

class ThemeBook {
  const ThemeBook(this.themes, {this.rival = 'Mimi'});
  final List<ChallengeTheme> themes;

  /// The AI stylist's name (she has her own model on the runway).
  final String rival;

  factory ThemeBook.fromJson(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    return ThemeBook([
      for (final t in j['themes'] as List) ChallengeTheme.fromJson(t as Map<String, dynamic>),
    ], rival: (j['rival'] as String?) ?? 'Mimi');
  }
}

/// Main colours per item (tools/assets/item_colours.py), most covering first.
class ItemColours {
  const ItemColours(this.byItem);
  final Map<String, List<Color>> byItem;

  static const empty = ItemColours({});

  factory ItemColours.fromJson(String text) {
    final j = (jsonDecode(text) as Map<String, dynamic>)['items'] as Map<String, dynamic>;
    return ItemColours({
      for (final e in j.entries) e.key: [for (final c in e.value as List) parseHex(c as String)],
    });
  }

  List<Color> of(String id) => byItem[id] ?? const [];
}

Color parseHex(String s) => Color(0xFF000000 | int.parse(s.replaceFirst('#', ''), radix: 16));

// ---- scoring --------------------------------------------------------------------------------------------------

enum ScoreCategory {
  outfit('Outfit Style'),
  makeup('Makeup Glow'),
  theme('Theme Match');

  const ScoreCategory(this.label);
  final String label;
}

/// One model's result: 0..1 per category and the stars shown (1..5).
class StyleScore {
  const StyleScore(this.values, this.stars);
  final Map<ScoreCategory, double> values;
  final Map<ScoreCategory, int> stars;

  int get totalStars => stars.values.fold(0, (a, b) => a + b);
  double get total => values.values.fold(0.0, (a, b) => a + b);
}

/// Slots that count as accessories (each adds to the outfit's completeness, up to two).
const accessorySlots = {
  Slot.hairAcc,
  Slot.earrings,
  Slot.necklace,
  Slot.bangles,
  Slot.anklets,
  Slot.handheld,
  Slot.eyewear,
  Slot.drape,
  Slot.outer,
  Slot.waist,
};

class StyleScorer {
  const StyleScorer(this.catalog, this.colours);
  final Catalog catalog;
  final ItemColours colours;

  /// Scores [look] + [makeup] for [theme]. [child]: stars never go below 3 (ARCHITECTURE 8).
  StyleScore score(Look look, MakeupState makeup, ChallengeTheme theme, {required bool child}) {
    final items = [for (final id in look.equipped.values) ?catalog.byId(id)];
    final clothes = items.where((i) => i.slot != Slot.hair && i.slot != Slot.sticker).toList();
    final outfitColours = [for (final i in clothes) ...colours.of(i.id).take(1)];

    // Outfit Style: complete outfit + colours that go together
    final slots = {for (final i in items) i.slot};
    final main = slots.contains(Slot.dress) || (slots.contains(Slot.top) && slots.contains(Slot.bottom))
        ? 1.0
        : (slots.contains(Slot.top) || slots.contains(Slot.bottom) ? 0.5 : 0.0);
    final shoes = slots.contains(Slot.shoes) ? 1.0 : 0.0;
    final acc = math.min(2, slots.where(accessorySlots.contains).length) / 2;
    final complete = 0.5 * main + 0.2 * shoes + 0.3 * acc;
    final outfit = 0.6 * complete + 0.4 * (outfitColours.length < 2 ? 0.6 : harmony(outfitColours));

    // Makeup Glow: channels used (3+ is a full look) + colours that suit the outfit
    final used = makeup.layers.length;
    final mkColours = [for (final l in makeup.layers.values) l.color];
    final makeupScore = used == 0
        ? 0.0
        : 0.65 * math.min(1.0, used / 3) + 0.35 * (outfitColours.isEmpty ? 0.7 : matchTo(mkColours, outfitColours));

    // Theme Match: style tags + the theme's colours
    final tagMatch = clothes.isEmpty
        ? 0.0
        : clothes.map((i) => tagScore(i, theme)).reduce((a, b) => a + b) / clothes.length;
    final best = clothes.isEmpty ? 0.0 : clothes.map((i) => tagScore(i, theme)).reduce(math.max);
    final themeScore = clothes.isEmpty
        ? 0.0
        : 0.4 * best + 0.3 * tagMatch + 0.3 * (outfitColours.isEmpty ? 0.5 : matchTo(outfitColours, theme.colours));

    final values = {ScoreCategory.outfit: outfit, ScoreCategory.makeup: makeupScore, ScoreCategory.theme: themeScore};
    return StyleScore(values, {for (final e in values.entries) e.key: starsFor(e.value, child: child)});
  }

  /// 0..1: how well [item]'s tags fit [theme] (two strong tags = a perfect fit).
  static double tagScore(ItemSpec item, ChallengeTheme theme) =>
      math.min(1.0, item.tags.fold<int>(0, (a, t) => a + (theme.tags[t] ?? 0)) / 5);

  static int starsFor(double v, {required bool child}) {
    final s = (1 + v.clamp(0.0, 1.0) * 4).round();
    return child ? math.max(3, s) : math.max(2, s);
  }

  /// 0..1: how well a set of colours goes together (same family, complementary, or neutrals).
  static double harmony(List<Color> cs) {
    if (cs.length < 2) return 1;
    var sum = 0.0;
    var n = 0;
    for (var i = 0; i < cs.length; i++) {
      for (var j = i + 1; j < cs.length; j++) {
        sum += pairHarmony(cs[i], cs[j]);
        n++;
      }
    }
    return sum / n;
  }

  /// Average over [a] of each colour's best fit with [b].
  static double matchTo(List<Color> a, List<Color> b) {
    if (a.isEmpty || b.isEmpty) return 0.5;
    return a.map((x) => b.map((y) => pairHarmony(x, y)).reduce(math.max)).reduce((p, q) => p + q) / a.length;
  }

  static double pairHarmony(Color a, Color b) {
    final ha = HSVColor.fromColor(a), hb = HSVColor.fromColor(b);
    if (ha.saturation < 0.18 || hb.saturation < 0.18) return 0.9; // whites, greys, black go with anything
    var d = (ha.hue - hb.hue).abs();
    if (d > 180) d = 360 - d;
    if (d <= 35) return 1; // same family
    if (d >= 150) return 0.9; // complementary
    if (d >= 105 && d <= 135) return 0.7; // triad
    return 0.45;
  }
}

// ---- the rival's AI stylist -----------------------------------------------------------------------------------

/// One thing the rival puts on: an item, or a makeup channel.
class AiStep {
  const AiStep.item(this.itemId, this.label) : makeupKind = null, makeup = null;
  const AiStep.makeup(MakeupKind this.makeupKind, MakeupLayer this.makeup, this.label) : itemId = null;

  final String? itemId;
  final MakeupKind? makeupKind;
  final MakeupLayer? makeup;

  /// For the bubble: "Mimi picked the Rose Ballgown!"
  final String label;
}

/// Builds the rival's look for a theme (ARCHITECTURE 8): per slot, items weighted by tag fit and colour harmony
/// with what she already chose, plus randomness. Tuned to land a little below an engaged child: she usually
/// skips one accessory and uses fewer makeup channels.
class AiStylist {
  AiStylist(this.catalog, this.colours, {math.Random? random, this.body = kDefaultBody})
    : _rng = random ?? math.Random();

  final Catalog catalog;
  final ItemColours colours;
  final String body;
  final math.Random _rng;

  /// Lower = pickier. 0.35 picks well-fitting items most of the time but not always the best.
  static const temperature = 0.35;

  List<AiStep> plan(ChallengeTheme theme, {String hairId = 'hair_bob_wavy'}) {
    final steps = <AiStep>[];
    final chosen = <Color>[];
    final pool = [
      for (final i in catalog.items)
        if (i.fitsBody(body)) i,
    ];

    ItemSpec? pick(Iterable<ItemSpec> options) {
      final list = options.toList();
      if (list.isEmpty) return null;
      final w = [
        for (final i in list)
          math.exp(
            (0.7 * StyleScorer.tagScore(i, theme) +
                    0.3 *
                        (chosen.isEmpty
                            ? StyleScorer.matchTo(colours.of(i.id).take(1).toList(), theme.colours)
                            : StyleScorer.matchTo(colours.of(i.id).take(1).toList(), chosen))) /
                temperature,
          ),
      ];
      var r = _rng.nextDouble() * w.fold(0.0, (a, b) => a + b);
      for (var k = 0; k < list.length; k++) {
        r -= w[k];
        if (r <= 0) return list[k];
      }
      return list.last;
    }

    void add(ItemSpec? i) {
      if (i == null) return;
      steps.add(AiStep.item(i.id, i.name));
      chosen.addAll(colours.of(i.id).take(1));
    }

    Iterable<ItemSpec> slot(Slot s) => pool.where((i) => i.slot == s);

    // a hairstyle that suits the theme (sometimes she keeps her own)
    if (_rng.nextDouble() < 0.6) add(pick(slot(Slot.hair).where((i) => i.id != hairId)));
    final useDress = slot(Slot.dress).isNotEmpty && (slot(Slot.top).isEmpty || _rng.nextDouble() < 0.7);
    if (useDress) {
      add(pick(slot(Slot.dress)));
    } else {
      add(pick(slot(Slot.top)));
      add(pick(slot(Slot.bottom)));
    }
    if (_rng.nextDouble() < 0.75) add(pick(slot(Slot.shoes)));
    final accSlots = [
      for (final s in accessorySlots)
        if (slot(s).isNotEmpty) s,
    ]..shuffle(_rng);
    final nAcc = _rng.nextDouble() < 0.5 ? 1 : 2;
    for (final s in accSlots.take(nAcc)) {
      add(pick(slot(s)));
    }

    // makeup: 1-3 channels, colours from the theme
    final kinds = [MakeupKind.lipstick, MakeupKind.blush, MakeupKind.eyeshadow, MakeupKind.gems, MakeupKind.lashes]
      ..shuffle(_rng);
    final nMakeup = 1 + _rng.nextInt(3);
    for (final k in kinds.take(nMakeup)) {
      final c = _closest(k.quickColors, theme.colours[_rng.nextInt(theme.colours.length)]);
      steps.add(AiStep.makeup(k, MakeupLayer(color: c, style: k.styles.isEmpty ? '' : k.styles.first), k.label));
    }
    return steps;
  }

  static Color _closest(List<Color> options, Color target) {
    double d(Color a) {
      final dr = a.r - target.r, dg = a.g - target.g, db = a.b - target.b;
      return dr * dr + dg * dg + db * db;
    }

    return options.reduce((a, b) => d(a) <= d(b) ? a : b);
  }

  /// Applies [steps] (with the slot rules) to a starting look.
  static (Look, MakeupState) apply(
    Catalog c,
    List<AiStep> steps, {
    Look start = const Look({Slot.hair: 'hair_bob_wavy'}),
  }) {
    var look = start;
    var makeup = MakeupState.none;
    for (final s in steps) {
      if (s.itemId != null) {
        final i = c.byId(s.itemId!);
        // tapping a worn item would take it off; the AI never means that
        if (i != null && !look.isWearing(i.id)) look = SlotRules.tap(look, i.id, i.slot).$1;
      } else {
        makeup = makeup.put(s.makeupKind!, s.makeup!);
      }
    }
    return (look, makeup);
  }
}
