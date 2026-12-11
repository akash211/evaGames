// File log: 7-day retention and redaction of the child's name.
import 'dart:io';

import 'package:fashion_studio/core/app_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('evalog'));
  tearDown(() async {
    await AppLog.instance?.close();
    await dir.delete(recursive: true);
  });

  test('files older than 7 days are deleted at start; recent ones and other files stay', () async {
    for (final n in [
      'evagames-2026-11-20.log', 'evagames-2026-11-30.log', 'evagames-2026-11-30.log.1', // > 7 days old
      'evagames-2026-12-01.log', 'evagames-2026-12-07.log', 'evagames-2026-12-08.log', 'notes.txt',
    ]) {
      await File('${dir.path}/$n').writeAsString('x');
    }
    await AppLog.init(dir, now: () => DateTime(2026, 12, 8, 9));
    final left = dir.listSync().map((e) => e.uri.pathSegments.last).toSet();
    expect(left, {'evagames-2026-12-01.log', 'evagames-2026-12-07.log', 'evagames-2026-12-08.log', 'notes.txt'});
  });

  test('the child\'s name never reaches the file, in any case', () async {
    final log = await AppLog.init(dir, now: () => DateTime(2026, 12, 8, 9));
    log.redact('Mishika');
    AppLog.log('profile', 'name set');
    AppLog.log('error', 'Exception: bad state for Mishika / MISHIKA / mishika');
    await log.flush();
    final text = File(log.fileFor(DateTime(2026, 12, 8))).readAsStringSync();
    expect(text.toLowerCase(), isNot(contains('mishika')));
    expect(text, contains('name set'));
    expect(text, contains('<name>'));
  });

  test('one file per day, rolled over to .1 past 2 MB', () async {
    final log = await AppLog.init(dir, now: () => DateTime(2026, 12, 8, 9));
    final f = File(log.fileFor(DateTime(2026, 12, 8)));
    await f.writeAsString('y' * (AppLog.maxBytes + 10));
    AppLog.log('t', 'after rollover');
    await log.flush();
    expect(File('${f.path}.1').existsSync(), isTrue);
    expect(f.readAsStringSync(), contains('after rollover'));
    expect(f.lengthSync(), lessThan(1000));
  });
}
