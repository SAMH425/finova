import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../core/error/failure.dart';
import '../../../core/error/failure_mapper.dart';
import '../domain/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, {required this.redirectUrl});

  final sb.SupabaseClient _client;
  final String redirectUrl;

  sb.GoTrueClient get _auth => _client.auth;

  static AuthUser? _toUser(sb.User? u) => u == null ? null : AuthUser(id: u.id, email: u.email ?? '');

  @override
  AuthSnapshot get current => AuthSnapshot(user: _toUser(_auth.currentUser));

  @override
  Stream<AuthSnapshot> changes() => _auth.onAuthStateChange.map(
        (s) => AuthSnapshot(
          user: _toUser(s.session?.user),
          passwordRecovery: s.event == sb.AuthChangeEvent.passwordRecovery,
        ),
      );

  @override
  Future<Result<void>> signIn({required String email, required String password}) =>
      guard(() => _auth.signInWithPassword(email: email.trim(), password: password));

  @override
  Future<Result<SignUpOutcome>> signUp({
    required String email,
    required String password,
    required String displayName,
  }) =>
      guard(() async {
        final res = await _auth.signUp(
          email: email.trim(),
          password: password,
          data: {'display_name': displayName.trim()},
          emailRedirectTo: redirectUrl,
        );
        return res.session != null ? SignUpOutcome.signedIn : SignUpOutcome.confirmationEmailSent;
      });

  @override
  Future<Result<void>> sendPasswordReset(String email) =>
      guard(() => _auth.resetPasswordForEmail(email.trim(), redirectTo: redirectUrl));

  @override
  Future<Result<void>> updatePassword(String newPassword) =>
      guard(() => _auth.updateUser(sb.UserAttributes(password: newPassword)));

  @override
  Future<Result<void>> signOut() => guard(() => _auth.signOut());
}
