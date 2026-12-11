import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show immutable;

/// JSON files in app-private storage (ARCHITECTURE 10). Nothing here ever leaves the device: the app has no
/// network permission and Android backup is off.
class LocalStore {
  LocalStore(this.dir);

  final Directory dir;

  static const profileFile = 'profile.json';
  static const settingsFile = 'settings.json';
  static const avatarFile = 'avatar.json';

  File _file(String name) => File('${dir.path}${Platform.pathSeparator}$name');

  /// The decoded object, or null if missing or unreadable (a broken file is treated as absent).
  Future<Map<String, dynamic>?> read(String name) async {
    final f = _file(name);
    if (!await f.exists()) return null;
    try {
      final v = jsonDecode(await f.readAsString());
      return v is Map<String, dynamic> ? v : null;
    } on FormatException {
      return null;
    }
  }

  /// Writes atomically (temp file + rename), so a crash never leaves half a file.
  Future<void> write(String name, Map<String, dynamic> value) async {
    await dir.create(recursive: true);
    final tmp = _file('$name.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(_file(name).path);
  }

  Future<Profile?> readProfile() async {
    final j = await read(profileFile);
    return j == null ? null : Profile.fromJson(j);
  }

  Future<void> writeProfile(Profile p) => write(profileFile, p.toJson());

  Future<AppSettings> readSettings() async {
    final j = await read(settingsFile);
    return j == null ? const AppSettings() : AppSettings.fromJson(j);
  }

  Future<void> writeSettings(AppSettings s) => write(settingsFile, s.toJson());

  Future<AvatarStyle?> readAvatar() async {
    final j = await read(avatarFile);
    return j == null ? null : AvatarStyle.fromJson(j);
  }

  Future<void> writeAvatar(AvatarStyle a) => write(avatarFile, a.toJson());
}

@immutable
class Profile {
  const Profile({required this.name, required this.createdAt});

  /// Used when the child skips the name question.
  static const defaultName = 'Superstar';
  static const maxLength = 16;
  static const version = 1;

  final String name;
  final DateTime createdAt;

  /// Trims and shortens a typed name; empty means [defaultName].
  static String clean(String? raw) {
    final s = (raw ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) return defaultName;
    return s.length > maxLength ? s.substring(0, maxLength).trim() : s;
  }

  Profile withName(String name) => Profile(name: clean(name), createdAt: createdAt);

  Map<String, dynamic> toJson() => {'version': version, 'name': name, 'createdAt': createdAt.toIso8601String()};

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    name: clean(j['name'] as String?),
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
  );

  @override
  bool operator ==(Object other) => other is Profile && other.name == name && other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(name, createdAt);
}

@immutable
class AppSettings {
  const AppSettings({this.soundOn = true});

  /// The big speaker toggle: voice (and later sound effects) on or off.
  final bool soundOn;

  AppSettings copyWith({bool? soundOn}) => AppSettings(soundOn: soundOn ?? this.soundOn);

  Map<String, dynamic> toJson() => {'version': 1, 'soundOn': soundOn};

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(soundOn: j['soundOn'] as bool? ?? true);
}

/// Avatar colouring chosen in the studio: palette ids from the pack's recolor section.
@immutable
class AvatarStyle {
  const AvatarStyle({required this.skin, required this.hairColor, this.body = 'girl'});

  final String skin;
  final String hairColor;

  /// The chosen model (0.3 model picker): 'girl', 'girl_older', 'boy', 'dad', 'bunny'.
  final String body;

  AvatarStyle copyWith({String? skin, String? hairColor, String? body}) =>
      AvatarStyle(skin: skin ?? this.skin, hairColor: hairColor ?? this.hairColor, body: body ?? this.body);

  Map<String, dynamic> toJson() => {'version': 1, 'skin': skin, 'hairColor': hairColor, 'body': body};

  factory AvatarStyle.fromJson(Map<String, dynamic> j) => AvatarStyle(
    skin: j['skin'] as String? ?? '',
    hairColor: j['hairColor'] as String? ?? '',
    body: j['body'] as String? ?? 'girl',
  );

  @override
  bool operator ==(Object other) =>
      other is AvatarStyle && other.skin == skin && other.hairColor == hairColor && other.body == body;

  @override
  int get hashCode => Object.hash(skin, hairColor, body);
}
