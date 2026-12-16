import '../../data/catalog.dart';
import '../../engine/avatar/slot.dart';

/// What a category's panel shows.
enum CategoryKind { items, skin, hairColor, makeup, stickers, soon }

/// One tile of the studio's category rail. Icons are painted art (assets/ui/icons), not Material glyphs.
class StudioCategory {
  const StudioCategory(this.id, this.label, this.kind, {this.slots = const {}});

  final String id;
  final String label;
  final CategoryKind kind;

  /// For [CategoryKind.items]: the slots whose items this category lists.
  final Set<Slot> slots;

  bool get live => kind != CategoryKind.soon;

  /// Live in this build: an item category counts only once the catalog has items for it.
  bool isLive(Catalog? catalog) => switch (kind) {
    _ when !live => false,
    CategoryKind.items => catalog?.items.any((i) => slots.contains(i.slot)) ?? false,
    // makeup masks and the sticker safe zone are measured on Eva's face: other models (no face layers yet)
    // show these as "coming soon" until they are measured for them
    // 0.4: models without Eva's face masks get painted face looks (makeup or face paint) as items instead
    CategoryKind.makeup => catalog == null || catalog.face != null || catalog.items.any((i) => kFaceLookSlots.contains(i.slot)),
    CategoryKind.stickers => catalog == null || catalog.face != null,
    CategoryKind.hairColor || CategoryKind.skin => catalog == null || catalog.recolor != null,
    _ => true,
  };
  String get icon => 'assets/ui/icons/cat_$id.webp';
}

/// The painted face-look slots (0.4 makeup and face paint for the models without Eva's face masks).
const kFaceLookSlots = {Slot.makeupLid, Slot.makeupBlush, Slot.makeupLip};

/// The rail, in order. A category with no items in the catalog is shown as "coming soon". Hairstyles are their own
/// category: never listed under clothes.
const studioCategories = <StudioCategory>[
  StudioCategory('dresses', 'Dresses', CategoryKind.items, slots: {Slot.dress}),
  StudioCategory('hairstyles', 'Hairstyles', CategoryKind.items, slots: {Slot.hair}),
  StudioCategory('haircolour', 'Hair colour', CategoryKind.hairColor),
  StudioCategory('skintone', 'Skin tone', CategoryKind.skin),
  StudioCategory('tops', 'Tops', CategoryKind.items, slots: {Slot.top}),
  StudioCategory('bottoms', 'Bottoms', CategoryKind.items, slots: {Slot.bottom}),
  StudioCategory('shoes', 'Footwear', CategoryKind.items, slots: {Slot.shoes}),
  StudioCategory(
    'jewellery',
    'Jewellery',
    CategoryKind.items,
    slots: {Slot.necklace, Slot.earrings, Slot.bangles, Slot.anklets, Slot.eyewear},
  ),
  StudioCategory('hairacc', 'Hair bits', CategoryKind.items, slots: {Slot.hairAcc}),
  StudioCategory('bags', 'Bags', CategoryKind.items, slots: {Slot.handheld}),
  // 0.3: makeup is its own section of tints (makeup_panel.dart); the 0.2 painted makeup items are no longer listed
  StudioCategory('makeup', 'Makeup', CategoryKind.makeup),
  StudioCategory('stickers', 'Stickers', CategoryKind.stickers), // 0.3: free placement anywhere on the doll
];
