import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/error/failure.dart';
import '../../../core/error/failure_mapper.dart';
import '../domain/profile.dart';

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);
  final SupabaseClient _client;

  static Profile _profile(Map<String, dynamic> r) => Profile(
        id: r['id'] as String,
        displayName: r['display_name'] as String? ?? '',
        avatarPath: r['avatar_path'] as String?,
      );

  static UserSettings _settings(Map<String, dynamic> r) => UserSettings(
        currency: (r['default_currency'] as String).trim(),
        locale: r['locale'] as String,
        timezone: r['timezone'] as String,
        theme: ThemePreference.values.byName(r['theme'] as String),
      );

  @override
  Future<Result<Profile>> fetchProfile(String userId) => guard(() async {
        final r = await _client.from('profiles').select('id, display_name, avatar_path').eq('id', userId).single();
        return _profile(r);
      });

  @override
  Future<Result<Profile>> updateDisplayName(String userId, String displayName) => guard(() async {
        final r = await _client
            .from('profiles')
            .update({'display_name': displayName.trim()})
            .eq('id', userId)
            .select('id, display_name, avatar_path')
            .single();
        return _profile(r);
      });

  @override
  Future<Result<UserSettings>> fetchSettings(String userId) => guard(() async {
        final r = await _client
            .from('user_settings')
            .select('default_currency, locale, timezone, theme')
            .eq('user_id', userId)
            .single();
        return _settings(r);
      });

  @override
  Future<Result<UserSettings>> updateTheme(String userId, ThemePreference theme) => guard(() async {
        final r = await _client
            .from('user_settings')
            .update({'theme': theme.name})
            .eq('user_id', userId)
            .select('default_currency, locale, timezone, theme')
            .single();
        return _settings(r);
      });
}
