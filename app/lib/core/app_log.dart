import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;

/// Local diagnostics log (no UI, no network). Akash fetches the files over USB after an issue:
/// Android/data/com.evagames.fashion_studio/files/logs/evagames-YYYY-MM-DD.log
///
/// - one file per day, ~2 MB cap with a single `.1` rollover; files older than 7 days are deleted at start
/// - writes are buffered in memory and appended every 2 s (and on pause/detach), never on the UI path
/// - privacy: never the child's name or anything typed. Secrets registered with [redact] (the name, set at
///   onboarding) are replaced by `<name>` in every line as a second safety net.
class AppLog {
  AppLog._(this.dir, this._now);

  final Directory dir;
  final DateTime Function() _now;
  final _buffer = <String>[];
  final _secrets = <String>{};
  Timer? _timer;
  Future<void> _writing = Future.value();

  static const maxBytes = 2 * 1024 * 1024;
  static const keepDays = 7;

  static AppLog? _instance;

  /// The app's log, or null before [init] (then [log] only prints in debug).
  static AppLog? get instance => _instance;

  static Future<AppLog> init(Directory dir, {DateTime Function()? now}) async {
    final l = AppLog._(dir, now ?? DateTime.now);
    await dir.create(recursive: true);
    await l.purge();
    l._timer = Timer.periodic(const Duration(seconds: 2), (_) => l.flush());
    return _instance = l;
  }

  /// Logs [message] under [tag]. Safe to call before init or from error handlers.
  static void log(String tag, String message) {
    final l = _instance;
    if (l == null) {
      debugPrint('[$tag] $message');
      return;
    }
    l.add(tag, message);
  }

  /// Text that must never reach the log file (the child's name).
  void redact(String secret) {
    final s = secret.trim();
    if (s.length >= 2) _secrets.add(s);
  }

  static void redactSecret(String secret) => _instance?.redact(secret);

  @visibleForTesting
  String clean(String line) {
    var out = line;
    for (final s in _secrets) {
      out = out.replaceAll(RegExp(RegExp.escape(s), caseSensitive: false), '<name>');
    }
    return out;
  }

  void add(String tag, String message) {
    final t = _now();
    _buffer.add(clean('${t.toIso8601String()} [$tag] $message'));
    if (_buffer.length > 2000) _buffer.removeRange(0, _buffer.length - 2000); // never grow without bound
  }

  String fileFor(DateTime day) =>
      '${dir.path}${Platform.pathSeparator}evagames-${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}.log';

  /// Appends the buffered lines to today's file (rolling it over at [maxBytes]).
  Future<void> flush() {
    if (_buffer.isEmpty) return _writing;
    final lines = List<String>.of(_buffer);
    _buffer.clear();
    return _writing = _writing.then((_) async {
      try {
        final f = File(fileFor(_now()));
        if (await f.exists() && await f.length() > maxBytes) {
          await f.rename('${f.path}.1');
        }
        await f.writeAsString('${lines.join('\n')}\n', mode: FileMode.append, flush: true);
      } catch (e) {
        debugPrint('log write failed: $e');
      }
    });
  }

  static final _dated = RegExp(r'^evagames-(\d{4})-(\d{2})-(\d{2})\.log(\.1)?$');

  /// Deletes log files dated more than [keepDays] days before today.
  Future<int> purge() async {
    final today = _now();
    final cutoff = DateTime(today.year, today.month, today.day).subtract(const Duration(days: keepDays));
    var n = 0;
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final m = _dated.firstMatch(e.uri.pathSegments.last);
      if (m == null) continue;
      final d = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
      if (d.isBefore(cutoff)) {
        try {
          await e.delete();
          n++;
        } catch (_) {}
      }
    }
    return n;
  }

  Future<void> close() async {
    _timer?.cancel();
    await flush();
  }
}

/// Counts frames slower than 32 ms and logs a summary every 60 s (only when there were some).
class SlowFrameMonitor {
  int _slow = 0, _total = 0;
  double _worstMs = 0;
  Timer? _timer;

  void start() {
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => report());
  }

  void onFrame(Duration total) {
    _total++;
    final ms = total.inMicroseconds / 1000;
    if (ms > 32) {
      _slow++;
      if (ms > _worstMs) _worstMs = ms;
    }
  }

  void report() {
    if (_slow > 0) {
      AppLog.log('perf', 'slow frames: $_slow of $_total over 32 ms in the last 60 s (worst ${_worstMs.round()} ms)');
    }
    _slow = 0;
    _total = 0;
    _worstMs = 0;
  }

  void stop() => _timer?.cancel();
}
