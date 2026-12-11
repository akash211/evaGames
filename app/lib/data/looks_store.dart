import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;

/// My Looks (0.3): photo-shoot pictures kept in app-private storage (documents/looks/), newest first.
/// Nothing here leaves the device; the gallery copy is made only when the child taps Save.
class LooksStore {
  LooksStore(Directory documents) : dir = Directory('${documents.path}${Platform.pathSeparator}looks');

  final Directory dir;

  /// At most this many looks are kept; the oldest go first (a phone's storage is shared with everything else).
  static const maxLooks = 60;

  Future<List<File>> list() async {
    if (!await dir.exists()) return const [];
    final files = [
      for (final e in await dir.list().toList())
        if (e is File && e.path.endsWith('.png')) e,
    ]..sort((a, b) => b.path.compareTo(a.path)); // names are timestamps
    return files;
  }

  /// Saves [png] as `look_<millis>.png` and trims to [maxLooks]. Returns the new file.
  Future<File> add(Uint8List png, {DateTime? now}) async {
    await dir.create(recursive: true);
    final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch.toString().padLeft(14, '0');
    final f = File('${dir.path}${Platform.pathSeparator}look_$stamp.png');
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(png, flush: true);
    await tmp.rename(f.path);
    final all = await list();
    for (final old in all.skip(maxLooks)) {
      await old.delete();
    }
    return f;
  }

  Future<void> remove(File f) async {
    if (await f.exists()) await f.delete();
  }
}

/// Saves a picture to the phone's gallery (Pictures/EvaGames) through MediaStore. No network, no extra
/// permission on Android 10+; Android 7-9 need WRITE_EXTERNAL_STORAGE (manifest, maxSdkVersion 28).
class GallerySaver {
  const GallerySaver([this._channel = const MethodChannel('evagames/gallery')]);

  final MethodChannel _channel;

  /// True when the picture is in the gallery.
  Future<bool> save(Uint8List png, String name) async {
    try {
      return await _channel.invokeMethod<bool>('saveImage', {'bytes': png, 'name': name}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
