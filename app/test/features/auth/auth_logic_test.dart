import 'package:finova/app/router/routes.dart';
import 'package:finova/features/auth/domain/auth_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthValidators', () {
    test('email', () {
      expect(AuthValidators.email(''), isNotNull);
      expect(AuthValidators.email('ana@'), isNotNull);
      expect(AuthValidators.email(' ana@finova.co '), isNull);
    });

    test('contraseña nueva: longitud y mezcla', () {
      expect(AuthValidators.newPassword('corta1'), 'Mínimo 10 caracteres');
      expect(AuthValidators.newPassword('soloLetrasAqui'), 'Combina letras y números');
      expect(AuthValidators.newPassword('segura12345'), isNull);
    });

    test('confirmación', () {
      final v = AuthValidators.confirmPassword(() => 'abc');
      expect(v('abd'), isNotNull);
      expect(v('abc'), isNull);
    });
  });

  group('resolveRedirect', () {
    String? r(bool? signedIn, String loc, {bool recovery = false}) =>
        resolveRedirect(signedIn: signedIn, passwordRecovery: recovery, location: loc);

    test('mientras se restaura la sesión va a splash', () {
      expect(r(null, Routes.home), Routes.splash);
      expect(r(null, Routes.splash), isNull);
    });

    test('sin sesión: rutas privadas → sign-in; públicas permitidas', () {
      expect(r(false, Routes.home), Routes.signIn);
      expect(r(false, Routes.profile), Routes.signIn);
      expect(r(false, Routes.splash), Routes.signIn);
      expect(r(false, Routes.signUp), isNull);
    });

    test('con sesión: auth y splash → home; privadas permitidas', () {
      expect(r(true, Routes.signIn), Routes.home);
      expect(r(true, Routes.splash), Routes.home);
      expect(r(true, Routes.accounts), isNull);
    });

    test('recuperación de contraseña fuerza la pantalla de nueva contraseña', () {
      expect(r(true, Routes.home, recovery: true), Routes.updatePassword);
      expect(r(true, Routes.updatePassword, recovery: true), isNull);
      expect(r(true, Routes.updatePassword), Routes.home);
    });
  });
}
