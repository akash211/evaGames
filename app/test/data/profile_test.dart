// Name persistence (ARCHITECTURE 3, 10): the child's name is saved as JSON in app-private storage and survives
// a restart; skipping gives "Superstar"; renaming overwrites it.
import 'dart:io';

import 'package:fashion_studio/data/app_state.dart';
import 'package:fashion_studio/data/local_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('evagames_profile_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<ProviderContainer> boot() async {
    final store = LocalStore(dir);
    return ProviderContainer(overrides: [
      bootProvider.overrideWithValue(BootData(
        store: store,
        profile: await store.readProfile(),
        settings: await store.readSettings(),
        avatar: await store.readAvatar(),
      )),
    ]);
  }

  test('no profile on first launch (onboarding shows)', () async {
    final c = await boot();
    expect(c.read(profileProvider), isNull);
  });

  test('a typed name is saved and read back after a restart', () async {
    var c = await boot();
    await c.read(profileProvider.notifier).setName('  Eva  ');
    expect(c.read(profileProvider)!.name, 'Eva');
    c.dispose();

    final raw = File('${dir.path}/profile.json').readAsStringSync();
    expect(raw, contains('"name":"Eva"'));

    c = await boot();
    expect(c.read(profileProvider)!.name, 'Eva');
  });

  test('skipping (empty name) gives Superstar', () async {
    final c = await boot();
    await c.read(profileProvider.notifier).setName('');
    expect(c.read(profileProvider)!.name, Profile.defaultName);
    expect((await LocalStore(dir).readProfile())!.name, 'Superstar');
  });

  test('renaming keeps createdAt and persists the new name', () async {
    var c = await boot();
    await c.read(profileProvider.notifier).setName('Eva');
    final created = c.read(profileProvider)!.createdAt;
    await c.read(profileProvider.notifier).setName('Mira');
    c.dispose();
    c = await boot();
    expect(c.read(profileProvider)!.name, 'Mira');
    expect(c.read(profileProvider)!.createdAt, created);
  });

  test('long names are shortened, whitespace collapsed', () {
    expect(Profile.clean('Princess   Anastasia Marigold'), 'Princess Anastas');
    expect(Profile.clean('   '), 'Superstar');
  });

  test('a corrupt profile file is treated as no profile', () async {
    File('${dir.path}/profile.json').writeAsStringSync('{not json');
    expect(await LocalStore(dir).readProfile(), isNull);
  });

  test('sound setting and avatar colours persist', () async {
    var c = await boot();
    await c.read(settingsProvider.notifier).toggleSound();
    await c.read(avatarStyleProvider.notifier).setSkin('skin_09');
    await c.read(avatarStyleProvider.notifier).setHairColor('hair_rose');
    c.dispose();
    c = await boot();
    expect(c.read(settingsProvider).soundOn, isFalse);
    expect(c.read(avatarStyleProvider), const AvatarStyle(skin: 'skin_09', hairColor: 'hair_rose'));
  });
}
