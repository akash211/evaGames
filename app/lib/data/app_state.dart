import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_log.dart';
import 'local_store.dart';

/// What main() loads before the first frame, so the router knows whether to show onboarding.
class BootData {
  const BootData({required this.store, this.profile, this.settings = const AppSettings(), this.avatar});

  final LocalStore store;
  final Profile? profile;
  final AppSettings settings;
  final AvatarStyle? avatar;
}

/// Overridden in main() (and in tests).
final bootProvider = Provider<BootData>((ref) => throw UnimplementedError('bootProvider must be overridden'));

class ProfileNotifier extends Notifier<Profile?> {
  @override
  Profile? build() => ref.read(bootProvider).profile;

  /// Creates or renames the profile and saves it. Empty or blank names become "Superstar".
  Future<void> setName(String raw) async {
    final p = state?.withName(raw) ?? Profile(name: Profile.clean(raw), createdAt: DateTime.now());
    state = p;
    AppLog.redactSecret(p.name);
    AppLog.log('profile', 'name set'); // never the name itself
    await ref.read(bootProvider).store.writeProfile(p);
  }
}

final profileProvider = NotifierProvider<ProfileNotifier, Profile?>(ProfileNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(bootProvider).settings;

  Future<void> toggleSound() async {
    state = state.copyWith(soundOn: !state.soundOn);
    await ref.read(bootProvider).store.writeSettings(state);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// Chosen skin tone + hair colour (palette ids; empty = the pack's defaults).
class AvatarStyleNotifier extends Notifier<AvatarStyle> {
  @override
  AvatarStyle build() => ref.read(bootProvider).avatar ?? const AvatarStyle(skin: '', hairColor: '');

  Future<void> setSkin(String id) => _save(state.copyWith(skin: id));
  Future<void> setHairColor(String id) => _save(state.copyWith(hairColor: id));
  Future<void> setBody(String id) => _save(state.copyWith(body: id));

  Future<void> _save(AvatarStyle s) async {
    state = s;
    await ref.read(bootProvider).store.writeAvatar(s);
  }
}

final avatarStyleProvider = NotifierProvider<AvatarStyleNotifier, AvatarStyle>(AvatarStyleNotifier.new);
