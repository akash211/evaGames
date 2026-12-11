import 'dart:ui' as ui;

import 'package:flutter/services.dart' show AssetBundle;

import '../../data/catalog.dart';
import '../../data/image_cache.dart';
import '../../data/local_store.dart' show AvatarStyle;
import '../../engine/avatar/recolor.dart';
import '../../engine/avatar/slot_rules.dart';

/// One file to decode for a turnaround view, with what it needs for recolouring.
class ViewFile {
  const ViewFile(this.file, {this.region, this.hairSource});
  final String file;

  /// Region map (base views): skin + hair-cap recolour.
  final String? region;

  /// Source palette (hair items): the whole layer is hair.
  final String? hairSource;
}

/// The files that [view] of [look] needs. In the front view the base and face are loaded up front with the
/// studio assets, so only the worn items' layers are listed (item layers are decoded lazily: with 100+ items,
/// decoding the whole wardrobe up front would take hundreds of MB).
List<ViewFile> viewFiles(Catalog c, Look look, String view) {
  final out = <ViewFile>[];
  final base = view == 'f' ? null : c.baseFor(view);
  if (base != null) {
    final p = base.parts.single;
    out.add(ViewFile(p.file, region: p.region));
  }
  for (final id in look.equipped.values) {
    final item = c.byId(id);
    final vp = item?.partsFor(view);
    if (item == null || vp == null) continue;
    for (final p in vp.parts) {
      out.add(ViewFile(p.file, hairSource: item.recolorSource));
    }
  }
  return out;
}

/// Lazily decoded (and recoloured) layers of the worn items in every view, and the turnaround base views.
///
/// Only the views of the look being worn are kept: the front view is what the child dresses in, the other
/// seven are for admiring, so they are decoded when she first turns the doll (or prefetched just after an
/// equip) and dropped when the outfit or colours change. That keeps memory close to the front view's.
class ViewImageCache {
  ViewImageCache(this.bundle);

  final AssetBundle bundle;
  final Map<String, ui.Image> _images = {};
  final Map<String, Future<void>> _pending = {};

  /// Images in the previous colours, still drawn until their recoloured replacement is ready (no flicker
  /// when the child taps a hair colour).
  final Map<String, ui.Image> _stale = {};
  String _styleKey = '';

  Map<String, ui.Image> get images => _stale.isEmpty ? _images : {..._stale, ..._images};

  bool has(Catalog c, Look look, String view) => viewFiles(c, look, view).every((f) => _images.containsKey(f.file));

  /// Decodes and recolours what [view] of [look] needs. [palettes] holds the decoded palette images
  /// (front assets).
  Future<void> ensure(
    Catalog c,
    Look look,
    String view,
    AvatarStyle style,
    Map<String, ui.Image> palettes,
    Recolorer recolorer,
  ) async {
    final key = '${style.skin}|${style.hairColor}';
    if (key != _styleKey) {
      _dropStale();
      _stale.addAll(_images);
      _images.clear();
      _styleKey = key;
    }
    for (final f in viewFiles(c, look, view)) {
      if (_images.containsKey(f.file)) continue;
      await (_pending[f.file] ??= _load(c, f, style, palettes, recolorer, key));
    }
    if (view == 'f' && key == _styleKey) _dropStale();
  }

  void _dropStale() {
    for (final i in _stale.values) {
      i.dispose();
    }
    _stale.clear();
  }

  Future<void> _load(
    Catalog c,
    ViewFile f,
    AvatarStyle style,
    Map<String, ui.Image> palettes,
    Recolorer recolorer,
    String key,
  ) async {
    try {
      final decoded = await loadLayerImages(bundle, [f.file, if (f.region != null) f.region!]);
      final rc = c.recolor;
      var img = decoded[f.file]!;
      if (rc != null && (f.region != null || f.hairSource != null)) {
        var hairSrc = palettes[rc.hairSource];
        if (f.hairSource != null) hairSrc = palettes[f.hairSource!];
        final out = await recolorer.recolor(
          RecolorJob(
            image: img,
            region: f.region == null ? null : decoded[f.region!],
            skinSrc: palettes[rc.skinSource]!,
            skinDst: palettes[rc.skinById(style.skin).file]!,
            hairSrc: hairSrc!,
            hairDst: palettes[rc.hairById(style.hairColor).file]!,
          ),
        );
        img.dispose();
        img = out;
      }
      for (final e in decoded.entries) {
        if (e.key != f.file) e.value.dispose();
      }
      if (key == _styleKey) {
        _images[f.file] = img;
      } else {
        img.dispose(); // colours changed while decoding
      }
    } finally {
      _pending.remove(f.file);
    }
  }

  /// Drops everything not needed by any view of [look].
  void keepOnly(Catalog c, Look look) {
    final keep = {for (final v in kViews) ...viewFiles(c, look, v).map((f) => f.file)};
    _images.removeWhere((file, img) {
      if (keep.contains(file)) return false;
      img.dispose();
      return true;
    });
  }

  void clear() {
    _dropStale();
    for (final i in _images.values) {
      i.dispose();
    }
    _images.clear();
  }
}
