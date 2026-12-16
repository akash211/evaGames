import 'body_warp.dart';
import '../../data/catalog.dart';
import 'slot.dart';
import 'slot_rules.dart';

/// One image to paint, in template space.
class Layer {
  const Layer({
    required this.part,
    required this.order,
    this.itemId,
    this.faceChannel,
    this.flip = false,
    this.overlay,
    this.bend,
  });

  /// 0.4: draw this part bent from one body onto another (ItemSpec.bend).
  final ({BodySpec from, BodySpec to})? bend;

  final PartSpec part;

  /// Tie-break for equal z: slot order (ASSET_MANIFEST.md section 3); the base is -1.
  final int order;

  /// null for the base body and the face sub-layers.
  final String? itemId;

  /// 'eyes' or 'mouth' for a face sub-layer: the painter picks the part for the current expression state
  /// (and draws nothing in the default state, which the base already shows).
  final String? faceChannel;

  /// Drawn mirrored around the template's vertical centre line (a mirrorable layer's flipped twin view).
  final bool flip;

  /// A procedural layer painted by the screen (e.g. 'makeup', 'stickers') at its z; [part] only carries the z.
  final String? overlay;

  bool get isBase => itemId == null && faceChannel == null && overlay == null;
  bool get isOverlay => overlay != null;
  bool get isFace => faceChannel != null;
}

/// The views the whole look can be shown in: the base and every equipped item have art for them.
Set<String> availableViews(Catalog catalog, Look look) {
  return {
    for (final v in kViews)
      if (catalog.baseFor(v) != null && look.equipped.values.every((id) => catalog.byId(id)?.partsFor(v) != null)) v,
  };
}

/// [wanted] if the look has art for it, else the nearest view that it has (ties go towards the front).
String resolveView(Catalog catalog, Look look, String wanted) {
  final have = availableViews(catalog, look);
  if (have.contains(wanted)) return wanted;
  final i = kViews.indexOf(wanted);
  if (i < 0) return 'f';
  for (var d = 1; d <= 4; d++) {
    final a = kViews[(i - d) % 8], b = kViews[(i + d) % 8];
    final candidates = [a, b]..sort((x, y) => _fromFront(x).compareTo(_fromFront(y)));
    for (final c in candidates) {
      if (have.contains(c)) return c;
    }
  }
  return 'f';
}

int _fromFront(String v) {
  final i = kViews.indexOf(v);
  return i <= 4 ? i : 8 - i;
}

/// Builds the sorted draw list for a look in [view] (default: the front, where dressing happens).
///
/// Non-front views have no face sub-layers. Call [resolveView] first: a layer without art for [view] is
/// left out.
///
/// [overlays] adds procedural layers to the front view: name -> z (makeup at 499 sits under the eye and mouth
/// sub-layers so blinks and smiles cover it; stickers at 562 sit over the face, under the front hair).
List<Layer> buildLayers(Catalog catalog, Look look, {String view = 'f', Map<String, int> overlays = const {}}) {
  if (view != 'f') return _buildViewLayers(catalog, look, view);
  return _buildFrontLayers(catalog, look, overlays);
}

/// The front view's procedural layers (0.3 makeup studio, free stickers).
const kFrontOverlays = {'makeup': 499, 'stickers': 562};

List<Layer> _buildViewLayers(Catalog catalog, Look look, String view) {
  final base = catalog.baseFor(view);
  if (base == null) return _buildFrontLayers(catalog, look);
  final layers = <Layer>[];
  for (final entry in look.equipped.entries) {
    final item = catalog.byId(entry.value);
    if (item == null || item.slot != entry.key) continue;
    final vp = item.partsFor(view);
    if (vp == null) continue;
    for (final p in vp.parts) {
      if (p.z >= 200 && p.z < 220) continue; // reserved for body + innerwear
      layers.add(Layer(part: p, order: Slot.values.indexOf(entry.key), itemId: item.id, bend: item.bend, flip: vp.flip));
    }
  }
  layers.sort((a, b) {
    final c = a.part.z.compareTo(b.part.z);
    return c != 0 ? c : a.order.compareTo(b.order);
  });
  return [
    ...layers.where((l) => l.part.z < 200),
    Layer(part: base.parts.single, order: -1, flip: base.flip),
    ...layers.where((l) => l.part.z >= 200),
  ];
}

/// Builds the sorted draw list for a look, front view.
///
/// The base body (skin + innerwear) is ALWAYS in the list, whatever the look contains, with only
/// behind-the-body parts (z < 200) before it: this is the modesty rule (PLAN.md N2, ARCHITECTURE.md section 4.5). Wardrobe parts can never sit in z 200-219.
List<Layer> _buildFrontLayers(Catalog catalog, Look look, [Map<String, int> overlays = const {}]) {
  final layers = <Layer>[];
  for (final entry in look.equipped.entries) {
    final item = catalog.byId(entry.value);
    if (item == null || item.slot != entry.key) continue;
    for (final p in item.parts) {
      if (p.z >= 200 && p.z < 220) continue; // reserved for body + innerwear
      layers.add(Layer(part: p, order: Slot.values.indexOf(entry.key), itemId: item.id, bend: item.bend));
    }
  }
  layers.sort((a, b) {
    final c = a.part.z.compareTo(b.part.z);
    return c != 0 ? c : a.order.compareTo(b.order);
  });
  // Parts below z 200 (long hair back, dupatta back) are drawn behind the body.
  final behind = layers.where((l) => l.part.z < 200).toList();
  final front = layers.where((l) => l.part.z >= 200).toList();
  // Face sub-layers (eyes z 500, mouth z 535) sit above all clothes and below hair front (600+).
  final face = catalog.face;
  for (final o in overlays.entries) {
    front.add(
      Layer(
        part: PartSpec(part: o.key, file: '', offset: (0, 0), size: (0, 0), z: o.value, group: 'head'),
        order: -1,
        overlay: o.key,
      ),
    );
  }
  if (face != null) {
    for (final channel in face.parts.keys) {
      final any = face.parts[channel]!.values.first;
      front.add(Layer(part: any, order: -1, faceChannel: channel));
    }
  }
  if (face != null || overlays.isNotEmpty) {
    front.sort((a, b) {
      final c = a.part.z.compareTo(b.part.z);
      return c != 0 ? c : a.order.compareTo(b.order);
    });
  }
  return [...behind, Layer(part: catalog.base, order: -1), ...front];
}
