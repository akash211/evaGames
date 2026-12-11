import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/app_log.dart';
import 'data/app_state.dart';
import 'data/local_store.dart';

const _sys = MethodChannel('evagames/sys');

Future<void> main() async {
  runZonedGuarded(_start, (e, st) => AppLog.log('error', 'zone: $e\n$st'));
}

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initLog();
  // app-private storage (ARCHITECTURE 10); never external storage
  final store = LocalStore(await getApplicationDocumentsDirectory());
  final boot = BootData(
    store: store,
    profile: await store.readProfile(),
    settings: await store.readSettings(),
    avatar: await store.readAvatar(),
  );
  if (boot.profile != null) AppLog.redactSecret(boot.profile!.name);
  runApp(ProviderScope(overrides: [bootProvider.overrideWithValue(boot)], child: const FashionStudioApp()));
}

/// The diagnostics log (core/app_log.dart): app-specific external storage, so it can be copied over USB
/// (Android/data/com.evagames.fashion_studio/files/logs); app-private storage if that is missing.
Future<void> _initLog() async {
  try {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationSupportDirectory();
    await AppLog.init(Directory('${base.path}${Platform.pathSeparator}logs'));
  } catch (e) {
    debugPrint('log unavailable: $e');
    return;
  }
  FlutterError.onError = (d) {
    AppLog.log('error', 'flutter: ${d.exceptionAsString()}\n${d.stack}');
    FlutterError.presentError(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    AppLog.log('error', 'platform: $e\n$st');
    return true;
  };
  Isolate.current.addErrorListener(
    RawReceivePort((dynamic pair) {
      final l = pair as List;
      AppLog.log('error', 'isolate: ${l.first}\n${l.last}');
    }).sendPort,
  );
  final frames = SlowFrameMonitor()..start();
  SchedulerBinding.instance.addTimingsCallback((ts) {
    for (final t in ts) {
      frames.onFrame(t.totalSpan);
    }
  });
  AppLifecycleListener(
    onStateChange: (s) {
      AppLog.log('app', 'lifecycle ${s.name}');
      if (s == AppLifecycleState.paused || s == AppLifecycleState.detached || s == AppLifecycleState.hidden) {
        frames.report();
        AppLog.instance?.flush();
      }
    },
  );
  var info = 'unknown device';
  try {
    final m = await _sys.invokeMapMethod<String, Object?>('info');
    if (m != null) {
      info = 'version ${m['version']} (${m['build']}), ${m['model']}, Android ${m['android']} (SDK ${m['sdk']})';
    }
  } catch (_) {}
  AppLog.log('app', 'start: $info');
}
