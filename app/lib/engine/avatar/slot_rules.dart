import 'package:flutter/foundation.dart' show immutable, mapEquals;

import 'slot.dart';

/// What the avatar is wearing: one item id per slot.
@immutable
class Look {
  const Look(this.equipped);

  static const empty = Look({});

  final Map<Slot, String> equipped;

  bool isWearing(String itemId) => equipped.containsValue(itemId);

  @override
  bool operator ==(Object other) => other is Look && mapEquals(other.equipped, equipped);

  @override
  int get hashCode => Object.hashAllUnordered(equipped.entries.map((e) => Object.hash(e.key, e.value)));

  @override
  String toString() => 'Look($equipped)';
}

/// Result of a tap on an item.
enum TapResult { equipped, unequipped, unchanged }

/// Conflict rules when equipping (ARCHITECTURE.md section 4.6).
abstract final class SlotRules {
  /// Slots that must always hold an item: tapping the worn one does nothing.
  static const required = {Slot.hair};

  /// Slots removed when an item goes into the key slot.
  static const removes = {
    Slot.dress: {Slot.top, Slot.bottom},
    Slot.top: {Slot.dress},
    Slot.bottom: {Slot.dress},
  };

  /// Tap on an item: equip it (replacing whatever is in its slot), or take it off if it is already worn.
  static (Look, TapResult) tap(Look look, String itemId, Slot slot) {
    final next = Map<Slot, String>.of(look.equipped);
    if (next[slot] == itemId) {
      if (required.contains(slot)) return (look, TapResult.unchanged);
      next.remove(slot);
      return (Look(Map.unmodifiable(next)), TapResult.unequipped);
    }
    for (final s in removes[slot] ?? const <Slot>{}) {
      next.remove(s);
    }
    next[slot] = itemId;
    return (Look(Map.unmodifiable(next)), TapResult.equipped);
  }
}
