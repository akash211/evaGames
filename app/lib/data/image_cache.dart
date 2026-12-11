import 'dart:ui' as ui;

import 'package:flutter/services.dart' show AssetBundle;

/// Decodes bundled layer images. Phase 0 is small enough to decode every layer up front; the LRU cache
/// from PLAN.md section 7 replaces this once the wardrobe grows.
Future<Map<String, ui.Image>> loadLayerImages(AssetBundle bundle, Iterable<String> files) async {
  final out = <String, ui.Image>{};
  for (final f in files.toSet()) {
    final data = await bundle.load('assets/$f');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    out[f] = (await codec.getNextFrame()).image;
    codec.dispose();
  }
  return out;
}
