/// Equippable slots (ASSET_MANIFEST.md section 4).
///
/// There is deliberately no innerwear slot: the modesty layer is part of the base body and can never be
/// unequipped (ARCHITECTURE.md section 4.5).
enum Slot {
  hair('hair'),
  dress('dress'),
  top('top'),
  bottom('bottom'),
  outer('outer'),
  waist('waist'),
  drape('drape'),
  legwear('legwear'),
  shoes('shoes'), // shown as "Footwear" (0.3)
  anklets('anklets'),
  necklace('necklace'),
  earrings('earrings'),
  eyewear('eyewear'),
  handheld('handheld'),
  hairAcc('hairAcc'),
  bangles('bangles'),
  makeupLid('makeupLid'),
  makeupBlush('makeupBlush'),
  makeupLip('makeupLip'),
  sticker('sticker');

  const Slot(this.id);
  final String id;

  static Slot fromId(String id) =>
      values.firstWhere((s) => s.id == id, orElse: () => throw ArgumentError('unknown slot "$id"'));
}
