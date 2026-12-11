import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_state.dart';
import '../../data/looks_store.dart';

/// Photo-shoot pictures live next to the profile, in app-private storage (ARCHITECTURE 10).
final looksStoreProvider = Provider<LooksStore>((ref) => LooksStore(ref.read(bootProvider).store.dir));

/// The saved pictures, newest first. Invalidate after adding or removing one.
final looksListProvider = FutureProvider<List<File>>((ref) => ref.read(looksStoreProvider).list());
