import 'dart:convert';
import 'dart:ui' show Color, Rect;

import 'package:flutter/services.dart' show AssetBundle;

import '../engine/avatar/body_warp.dart';
import '../engine/avatar/slot.dart';

/// Template space (ASSET_MANIFEST.md section 1).
const double kTemplateWidth = 1024;
const double kTemplateHeight = 2048;

/// The 8 turnaround views (ARCHITECTURE 4.8), clockwise from the front, every 45 degrees.
const kViews = ['f', 'fr', 'r', 'br', 'b', 'bl', 'l', 'fl'];

/// Views a mirrorable layer may draw as its horizontally flipped twin (ASSET_MANIFEST 5).
const kMirrorOf = {'fl': 'fr', 'l': 'r', 'bl': 'br', 'fr': 'fl', 'r': 'l', 'br': 'bl'};

/// Parts for one view of a layer, and whether to draw them flipped around the template's centre line.
typedef ViewParts = ({List<PartSpec> parts, bool flip});

/// Looks up [view] in [views] (front = [front]); a mirrorable layer falls back to its mirror twin, flipped.
/// Null when the layer has no art for that view.
ViewParts? partsForView(String view, List<PartSpec> front, Map<String, List<PartSpec>> views, bool mirrorable) {
  if (view == 'f') return (parts: front, flip: false);
  final own = views[view];
  if (own != null) return (parts: own, flip: false);
  final twin = kMirrorOf[view];
  if (mirrorable && twin != null && views[twin] != null) return (parts: views[twin]!, flip: true);
  return null;
}

Map<String, List<PartSpec>> _viewsFromJson(Object? j, PartSpec Function(Map<String, dynamic>) part) {
  if (j == null) return const {};
  return {
    for (final e in (j as Map<String, dynamic>).entries)
      e.key: [for (final p in e.value as List) part(p as Map<String, dynamic>)],
  };
}

/// One trimmed image placed in template space.
class PartSpec {
  const PartSpec({
    required this.part,
    required this.file,
    required this.offset,
    required this.size,
    required this.z,
    required this.group,
    this.region,
  });

  final String part;
  final String file;
  final (double, double) offset;
  final (double, double) size;
  final int z;
  final String group;

  /// Region map for recolouring (R skin, G hair, B lashes), same size as the image; null if not recoloured.
  final String? region;

  Rect get rect => Rect.fromLTWH(offset.$1, offset.$2, size.$1, size.$2);

  factory PartSpec.fromJson(Map<String, dynamic> j) {
    final o = (j['offset'] as List).cast<num>();
    final s = (j['size'] as List).cast<num>();
    return PartSpec(
      part: j['part'] as String,
      file: j['file'] as String,
      offset: (o[0].toDouble(), o[1].toDouble()),
      size: (s[0].toDouble(), s[1].toDouble()),
      z: j['z'] as int,
      group: (j['group'] as String?) ?? 'body',
      region: j['region'] as String?,
    );
  }
}

/// A 256x1 gradient map used to recolour skin or hair (ARCHITECTURE 4.4).
class PaletteSpec {
  const PaletteSpec({required this.id, required this.name, required this.file, required this.swatch});

  final String id;
  final String name;
  final String file;

  /// Shadow, mid, light colours for the picker tile (one colour for hair).
  final List<Color> swatch;

  factory PaletteSpec.fromJson(Map<String, dynamic> j) => PaletteSpec(
    id: j['id'] as String,
    name: j['name'] as String,
    file: j['file'] as String,
    swatch: [for (final h in j['swatch'] as List) _hex(h as String)],
  );

  static Color _hex(String h) => Color(0xFF000000 | int.parse(h.substring(1), radix: 16));
}

/// Skin + hair palettes. Source palettes give the painted colour per brightness; targets give the wanted one.
class RecolorSpec {
  const RecolorSpec({
    required this.skinSource,
    required this.hairSource,
    required this.defaultSkin,
    required this.defaultHair,
    required this.skin,
    required this.hair,
  });

  final String skinSource;

  /// Source palette of the base's slicked-down hair cap (and anything else in the base's hair region).
  final String hairSource;
  final String defaultSkin;
  final String defaultHair;
  final List<PaletteSpec> skin;
  final List<PaletteSpec> hair;

  PaletteSpec skinById(String id) =>
      skin.firstWhere((p) => p.id == id, orElse: () => skin.firstWhere((p) => p.id == defaultSkin));
  PaletteSpec hairById(String id) =>
      hair.firstWhere((p) => p.id == id, orElse: () => hair.firstWhere((p) => p.id == defaultHair));

  factory RecolorSpec.fromJson(Map<String, dynamic> j) => RecolorSpec(
    skinSource: j['skinSource'] as String,
    hairSource: j['hairSource'] as String,
    defaultSkin: j['defaultSkin'] as String,
    defaultHair: j['defaultHair'] as String,
    skin: [for (final p in j['skin'] as List) PaletteSpec.fromJson(p as Map<String, dynamic>)],
    hair: [for (final p in j['hair'] as List) PaletteSpec.fromJson(p as Map<String, dynamic>)],
  );
}

/// Face sub-layers (eyes, mouth) per expression state, drawn over the base's painted open-eyed smile.
class FaceSpec {
  FaceSpec({required this.id, required Map<String, Map<String, PartSpec>> parts}) : parts = Map.unmodifiable(parts);

  final String id;

  /// channel ('eyes' | 'mouth') -> state -> part
  final Map<String, Map<String, PartSpec>> parts;

  PartSpec? part(String channel, String state) => parts[channel]?[state];

  Iterable<PartSpec> get all => parts.values.expand((m) => m.values);

  factory FaceSpec.fromJson(Map<String, dynamic> j) {
    final parts = <String, Map<String, PartSpec>>{};
    for (final p in j['parts'] as List) {
      final m = p as Map<String, dynamic>;
      parts.putIfAbsent(m['channel'] as String, () => {})[m['state'] as String] = PartSpec.fromJson({
        ...m,
        'part': '${m['channel']}_${m['state']}',
      });
    }
    return FaceSpec(id: j['id'] as String, parts: parts);
  }
}

class ItemSpec {
  const ItemSpec({
    required this.id,
    required this.slot,
    required this.name,
    required this.parts,
    required this.thumb,
    this.recolorSource,
    this.views = const {},
    this.mirrorable = false,
    this.hideInViews = false,
    this.tags = const [],
    this.bodies = const [kDefaultBody],
    this.bend,
  });

  /// 0.4: drawn for another body of the same family (ARCHITECTURE 4.10): the item's art is for [bend].from and is
  /// drawn bent onto [bend].to with a joint-line mesh. Null: drawn as painted.
  final ({BodySpec from, BodySpec to})? bend;

  /// This item drawn on [to] (bent from [from]). Front only for now: bent turnaround views come with 0.4.0.
  ItemSpec bentFor(BodySpec from, BodySpec to) => ItemSpec(
    id: id,
    slot: slot,
    name: name,
    parts: parts,
    thumb: thumb,
    recolorSource: recolorSource,
    hideInViews: hideInViews,
    tags: tags,
    bodies: [to.id],
    bend: (from: from, to: to),
  );

  final String id;
  final Slot slot;
  final String name;
  final List<PartSpec> parts;
  final String thumb;

  /// Source palette for hair items (recoloured to the chosen hair colour); null if not recolourable.
  final String? recolorSource;

  /// Non-front turnaround views: view id -> parts (ASSET_MANIFEST 5).
  final Map<String, List<PartSpec>> views;

  /// Symmetric item: fl, l, bl may be drawn as flipped fr, r, br.
  final bool mirrorable;

  /// Small face/ear items (makeup, stickers, earrings) with front art only: in other views they are simply not
  /// drawn instead of keeping the doll from turning.
  final bool hideInViews;

  /// Style words from the pack ('princess', 'indian', 'party', ...): the Challenge's theme match.
  final List<String> tags;

  /// The models this item is drawn for (0.3 model picker): 'girl' (the original doll), 'girl_older', 'boy',
  /// 'dad', 'bunny'. Items without the field are for the original doll only.
  final List<String> bodies;

  bool fitsBody(String body) => bodies.contains(body);

  ViewParts? partsFor(String view) =>
      partsForView(view, parts, views, mirrorable) ?? (hideInViews ? (parts: const <PartSpec>[], flip: false) : null);

  /// Every image file of the item in every view.
  Iterable<String> get allFiles => [...parts, ...views.values.expand((v) => v)].map((p) => p.file);

  /// Union of the parts' rectangles (template space), e.g. the origin of an equip effect.
  Rect get bounds => parts.map((p) => p.rect).reduce((a, b) => a.expandToInclude(b));

  factory ItemSpec.fromJson(Map<String, dynamic> j) => ItemSpec(
    id: j['id'] as String,
    slot: Slot.fromId(j['slot'] as String),
    name: j['name'] as String,
    parts: [for (final p in j['parts'] as List) PartSpec.fromJson(p as Map<String, dynamic>)],
    thumb: j['thumb'] as String,
    recolorSource: (j['recolor'] as Map<String, dynamic>?)?['source'] as String?,
    views: _viewsFromJson(j['views'], PartSpec.fromJson),
    mirrorable: (j['mirrorable'] as bool?) ?? false,
    hideInViews: (j['hideInViews'] as bool?) ?? false,
    tags: [for (final t in (j['tags'] as List?) ?? const []) t as String],
    bodies: [
      for (final b in (j['bodies'] as List?) ?? const [kDefaultBody]) b as String,
    ],
  );
}

/// The original doll's body id (items without a 'bodies' field are drawn for her).
const kDefaultBody = 'girl';

/// Words in an item id that make it a girl's piece (Little Brother gets Eva's other tops, bottoms and shoes bent).
const _girlish = ['skirt', 'frock', 'lehenga', 'ghagra', 'maryjane', 'ballet', 'heel', 'tutu', 'blouse', 'crop',
  'leggings', 'jutti', 'sandals_strappy', 'pinafore', 'kurti', 'jeogori', 'choli', 'dupatta', 'saree', 'flower'];

/// Whether Eva's [item] is offered bent onto [body].
bool bendsOnto(ItemSpec item, String body) {
  if (item.slot == Slot.hair || item.slot == Slot.makeupLid || item.slot == Slot.makeupBlush ||
      item.slot == Slot.makeupLip || item.slot == Slot.sticker) {
    return false;
  }
  if (body == 'boy7') {
    const ok = {Slot.top, Slot.bottom, Slot.shoes, Slot.outer, Slot.handheld};
    return ok.contains(item.slot) && !_girlish.any(item.id.contains);
  }
  return true;
}

/// All bundled content. Phase 0 has one pack ("core").
class Catalog {
  Catalog({
    required this.base,
    required List<ItemSpec> items,
    this.face,
    this.recolor,
    this.baseViews = const {},
    this.baseMirrorable = false,
    this.bodies = const {},
  }) : items = List.unmodifiable(items),
       _byId = {for (final i in items) i.id: i};

  /// Skin + innerwear (modesty layer). Always drawn: see engine/avatar/layer_stack.dart.
  final PartSpec base;
  final List<ItemSpec> items;
  final Map<String, ItemSpec> _byId;
  final FaceSpec? face;
  final RecolorSpec? recolor;

  /// Non-front views of the base body (one part each, with its own region map).
  final Map<String, PartSpec> baseViews;
  final bool baseMirrorable;

  /// 0.4 body types by id (bodies.json): joint lines for bending items between bodies.
  final Map<String, BodySpec> bodies;

  ViewParts? baseFor(String view) => partsForView(
    view,
    [base],
    {
      for (final e in baseViews.entries) e.key: [e.value],
    },
    baseMirrorable,
  );

  ItemSpec? byId(String id) => _byId[id];

  static const packs = ['packs/core/pack.json'];

  /// The wardrobe and body for [model]: only items made for that body, and the model's own base layer.
  /// The original doll keeps the pack's base, face animation and turnaround views.
  Catalog forModel(ModelSpec model) {
    final fits = [
      for (final i in items)
        if (i.fitsBody(model.id)) i,
    ];
    // 0.4: Eva's items bent onto the other children (same family, same pose): everything for the sisters but
    // hairstyles and face looks (theirs are their own); for Little Brother the boyish slots only
    final from = bodies[kDefaultBody], to = bodies[model.id];
    if (model.id != kDefaultBody && from != null && to != null && to.canBendFrom(from)) {
      final own = {for (final i in fits) i.id};
      for (final i in items) {
        if (!i.fitsBody(kDefaultBody) || own.contains(i.id) || !bendsOnto(i, model.id)) continue;
        fits.add(i.bentFor(from, to));
      }
    }
    if (model.id == kDefaultBody || model.base == null) {
      return Catalog(
        base: base,
        items: fits,
        face: face,
        recolor: recolor,
        baseViews: baseViews,
        baseMirrorable: baseMirrorable,
        bodies: bodies,
      );
    }
    // no recolouring: the hair and skin masks are measured on Eva, not on the new models
    return Catalog(base: model.base!, items: fits, bodies: bodies);
  }

  factory Catalog.fromPackJson(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    final base = j['base'] as Map<String, dynamic>;
    return Catalog(
      base: PartSpec.fromJson(base),
      baseViews: {
        for (final e in ((base['views'] as Map<String, dynamic>?) ?? const {}).entries)
          e.key: PartSpec.fromJson({'part': 'base', 'z': 200, 'group': 'body', ...e.value as Map<String, dynamic>}),
      },
      baseMirrorable: (base['mirrorable'] as bool?) ?? false,
      items: [for (final i in j['items'] as List) ItemSpec.fromJson(i as Map<String, dynamic>)],
      face: j['face'] == null ? null : FaceSpec.fromJson(j['face'] as Map<String, dynamic>),
      recolor: j['recolor'] == null ? null : RecolorSpec.fromJson(j['recolor'] as Map<String, dynamic>),
    );
  }

  static Future<Catalog> load(AssetBundle bundle) async {
    final c = Catalog.fromPackJson(await bundle.loadString('assets/${packs.first}'));
    try {
      final b = BodySpec.listFromJson(jsonDecode(await bundle.loadString('assets/packs/core/bodies.json')));
      return c.withBodies({for (final x in b) x.id: x});
    } catch (_) {
      return c; // no bodies.json: no bending
    }
  }

  Catalog withBodies(Map<String, BodySpec> b) => Catalog(
    base: base,
    items: items,
    face: face,
    recolor: recolor,
    baseViews: baseViews,
    baseMirrorable: baseMirrorable,
    bodies: b,
  );
}

/// One model in the model picker (models.json). Models whose art is not made yet have ready: false and are
/// shown as "coming soon".
class ModelSpec {
  const ModelSpec({
    required this.id,
    required this.name,
    this.icon = 'face',
    this.ready = false,
    this.base,
    this.defaultHair,
    this.starter = const [],
  });

  final String id;
  final String name;
  final String icon;
  final bool ready;

  /// The model's base layer (body + modesty layer). Null for the original doll (the pack's base) and for
  /// models not exported yet.
  final PartSpec? base;

  /// Hair worn when the model is chosen (hair is a required slot).
  final String? defaultHair;

  /// Items put on when the model is first chosen.
  final List<String> starter;

  factory ModelSpec.fromJson(Map<String, dynamic> j) => ModelSpec(
    id: j['id'] as String,
    name: j['name'] as String,
    icon: (j['icon'] as String?) ?? 'face',
    ready: (j['ready'] as bool?) ?? false,
    base: j['base'] == null
        ? null
        : PartSpec.fromJson({'part': 'base', 'z': 200, 'group': 'body', ...j['base'] as Map<String, dynamic>}),
    defaultHair: j['defaultHair'] as String?,
    starter: [for (final s in (j['starter'] as List?) ?? const []) s as String],
  );

  static List<ModelSpec> listFromJson(String text) => [
    for (final m in (jsonDecode(text) as Map<String, dynamic>)['models'] as List)
      ModelSpec.fromJson(m as Map<String, dynamic>),
  ];
}
