import 'dart:async';

import 'package:finova/core/error/failure.dart';
import 'package:finova/features/auth/domain/auth_repository.dart';
import 'package:finova/features/profile/domain/profile.dart';

/// Repositorio de auth en memoria para pruebas. No toca la red.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? initialUser}) : _current = AuthSnapshot(user: initialUser);

  final _controller = StreamController<AuthSnapshot>.broadcast();
  AuthSnapshot _current;
  final calls = <String>[];
  Failure? nextFailure;
  SignUpOutcome signUpOutcome = SignUpOutcome.confirmationEmailSent;

  static const userA = AuthUser(id: 'aaaaaaaa-0000-0000-0000-000000000001', email: 'a@test.finova');

  void emit(AuthSnapshot s) {
    _current = s;
    _controller.add(s);
  }

  Result<T> _respond<T>(T value) {
    final f = nextFailure;
    nextFailure = null;
    return f != null ? Err(f) : Ok(value);
  }

  @override
  AuthSnapshot get current => _current;

  @override
  Stream<AuthSnapshot> changes() => _controller.stream;

  @override
  Future<Result<void>> signIn({required String email, required String password}) async {
    calls.add('signIn:$email');
    final r = _respond<void>(null);
    if (r is Ok) emit(AuthSnapshot(user: AuthUser(id: userA.id, email: email)));
    return r;
  }

  @override
  Future<Result<SignUpOutcome>> signUp({required String email, required String password, required String displayName}) async {
    calls.add('signUp:$email:$displayName');
    return _respond(signUpOutcome);
  }

  @override
  Future<Result<void>> sendPasswordReset(String email) async {
    calls.add('reset:$email');
    return _respond<void>(null);
  }

  @override
  Future<Result<void>> updatePassword(String newPassword) async {
    calls.add('updatePassword');
    final r = _respond<void>(null);
    if (r is Ok) emit(AuthSnapshot(user: _current.user));
    return r;
  }

  @override
  Future<Result<void>> signOut() async {
    calls.add('signOut');
    emit(const AuthSnapshot.signedOut());
    return const Ok(null);
  }

  Future<void> dispose() => _controller.close();
}

class FakeProfileRepository implements ProfileRepository {
  Profile profile = const Profile(id: 'aaaaaaaa-0000-0000-0000-000000000001', displayName: 'Ana');
  UserSettings settings =
      const UserSettings(currency: 'COP', locale: 'es-CO', timezone: 'America/Bogota', theme: ThemePreference.system);
  Failure? failThemeUpdate;

  @override
  Future<Result<Profile>> fetchProfile(String userId) async => Ok(profile);

  @override
  Future<Result<Profile>> updateDisplayName(String userId, String displayName) async {
    profile = profile.copyWith(displayName: displayName);
    return Ok(profile);
  }

  @override
  Future<Result<UserSettings>> fetchSettings(String userId) async => Ok(settings);

  @override
  Future<Result<UserSettings>> updateTheme(String userId, ThemePreference theme) async {
    if (failThemeUpdate != null) return Err(failThemeUpdate!);
    settings = settings.copyWith(theme: theme);
    return Ok(settings);
  }
}
