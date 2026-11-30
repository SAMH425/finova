import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/failure.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/supabase_profile_repository.dart';
import '../domain/profile.dart';

final profileRepositoryProvider =
    Provider<ProfileRepository>((ref) => SupabaseProfileRepository(ref.watch(supabaseClientProvider)));

/// Perfil del usuario actual. Se recarga al cambiar de sesión.
class ProfileController extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    final user = ref.watch(currentUserProvider);
    if (user == null) return null;
    final result = await ref.read(profileRepositoryProvider).fetchProfile(user.id);
    return result.fold((p) => p, (f) => throw f);
  }

  Future<Result<Profile>> rename(String name) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return const Err(UnauthorizedFailure());
    final result = await ref.read(profileRepositoryProvider).updateDisplayName(user.id, name);
    if (result case Ok(:final value)) state = AsyncData(value);
    return result;
  }
}

final profileControllerProvider = AsyncNotifierProvider<ProfileController, Profile?>(ProfileController.new);

/// Ajustes del usuario actual (tema, moneda, zona horaria).
class SettingsController extends AsyncNotifier<UserSettings?> {
  @override
  Future<UserSettings?> build() async {
    final user = ref.watch(currentUserProvider);
    if (user == null) return null;
    final result = await ref.read(profileRepositoryProvider).fetchSettings(user.id);
    return result.fold((s) => s, (f) => throw f);
  }

  /// Aplica el tema de inmediato (optimista) y revierte si el servidor falla.
  Future<Result<UserSettings>> setTheme(ThemePreference theme) async {
    final user = ref.read(currentUserProvider);
    final previous = state.value;
    if (user == null || previous == null) return const Err(UnauthorizedFailure());
    state = AsyncData(previous.copyWith(theme: theme));
    final result = await ref.read(profileRepositoryProvider).updateTheme(user.id, theme);
    state = AsyncData(result.fold((s) => s, (_) => previous));
    return result;
  }
}

final settingsControllerProvider = AsyncNotifierProvider<SettingsController, UserSettings?>(SettingsController.new);

final themePreferenceProvider = Provider<ThemePreference>(
  (ref) => ref.watch(settingsControllerProvider).value?.theme ?? ThemePreference.system,
);
