import '../../../core/error/failure.dart';

/// Usuario autenticado (solo identidad; el perfil vive en `features/profile`).
class AuthUser {
  const AuthUser({required this.id, required this.email});
  final String id;
  final String email;

  @override
  bool operator ==(Object other) => other is AuthUser && other.id == id && other.email == email;

  @override
  int get hashCode => Object.hash(id, email);
}

/// Estado de autenticación observado por la app.
class AuthSnapshot {
  const AuthSnapshot({this.user, this.passwordRecovery = false});
  const AuthSnapshot.signedOut() : this();

  final AuthUser? user;

  /// El usuario abrió un enlace de recuperación y debe definir una nueva contraseña.
  final bool passwordRecovery;

  bool get isSignedIn => user != null;
}

enum SignUpOutcome { signedIn, confirmationEmailSent }

/// Contrato de autenticación. La implementación concreta está en `data/`.
abstract interface class AuthRepository {
  AuthSnapshot get current;
  Stream<AuthSnapshot> changes();

  Future<Result<void>> signIn({required String email, required String password});
  Future<Result<SignUpOutcome>> signUp({
    required String email,
    required String password,
    required String displayName,
  });
  Future<Result<void>> sendPasswordReset(String email);
  Future<Result<void>> updatePassword(String newPassword);
  Future<Result<void>> signOut();
}
