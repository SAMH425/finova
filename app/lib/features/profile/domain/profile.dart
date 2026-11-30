import '../../../core/error/failure.dart';

enum ThemePreference { system, light, dark }

class Profile {
  const Profile({required this.id, required this.displayName, this.avatarPath});
  final String id;
  final String displayName;
  final String? avatarPath;

  Profile copyWith({String? displayName}) =>
      Profile(id: id, displayName: displayName ?? this.displayName, avatarPath: avatarPath);
}

class UserSettings {
  const UserSettings({
    required this.currency,
    required this.locale,
    required this.timezone,
    required this.theme,
  });

  final String currency;
  final String locale;
  final String timezone;
  final ThemePreference theme;

  UserSettings copyWith({ThemePreference? theme}) =>
      UserSettings(currency: currency, locale: locale, timezone: timezone, theme: theme ?? this.theme);
}

abstract interface class ProfileRepository {
  Future<Result<Profile>> fetchProfile(String userId);
  Future<Result<Profile>> updateDisplayName(String userId, String displayName);
  Future<Result<UserSettings>> fetchSettings(String userId);
  Future<Result<UserSettings>> updateTheme(String userId, ThemePreference theme);
}
