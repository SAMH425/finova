import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../data/supabase_auth_repository.dart';
import '../domain/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  return SupabaseAuthRepository(ref.watch(supabaseClientProvider), redirectUrl: config.authRedirectUrl);
});

/// Estado de sesión. Emite el estado actual de inmediato (sesión restaurada) y luego los cambios.
final authStateProvider = StreamProvider<AuthSnapshot>((ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  yield repo.current;
  yield* repo.changes();
});

/// Usuario actual o null.
final currentUserProvider = Provider<AuthUser?>((ref) => ref.watch(authStateProvider).value?.user);
