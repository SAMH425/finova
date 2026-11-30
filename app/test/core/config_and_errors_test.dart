import 'package:finova/core/config/app_config.dart';
import 'package:finova/core/error/failure.dart';
import 'package:finova/core/error/failure_mapper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

AppConfig cfg(String url, String key) =>
    AppConfig(supabaseUrl: url, supabasePublishableKey: key, demoMode: false, authRedirectUrl: 'finova://auth-callback');

void main() {
  group('AppConfig', () {
    test('sin credenciales es inválida (no se simula backend)', () {
      expect(cfg('', '').problems, containsAll(['Falta SUPABASE_URL', 'Falta SUPABASE_PUBLISHABLE_KEY']));
    });

    test('exige HTTPS salvo localhost', () {
      expect(cfg('http://x.supabase.co', 'sb_publishable_x').isValid, isFalse);
      expect(cfg('https://x.supabase.co', 'sb_publishable_x').isValid, isTrue);
      expect(cfg('http://127.0.0.1:54321', 'sb_publishable_x').isValid, isTrue);
    });

    test('rechaza claves secretas en el cliente', () {
      expect(cfg('https://x.supabase.co', 'sb_secret_abc').isValid, isFalse);
    });
  });

  group('mapToFailure', () {
    test('credenciales inválidas', () {
      expect(mapToFailure(const AuthException('x', code: 'invalid_credentials')), isA<InvalidCredentialsFailure>());
    });

    test('RLS → Forbidden con mensaje genérico', () {
      final f = mapToFailure(const PostgrestException(message: 'new row violates row-level security policy', code: '42501'));
      expect(f, isA<ForbiddenFailure>());
      expect(f.message, const ForbiddenFailure().message);
    });

    test('errores de negocio FN* conservan el mensaje en español', () {
      final f = mapToFailure(const PostgrestException(message: 'Invitación caducada', code: 'FN003'));
      expect(f, isA<ValidationFailure>());
      expect(f.message, 'Invitación caducada');
    });

    test('excepciones desconocidas no se ocultan', () {
      final f = mapToFailure(StateError('boom'));
      expect(f, isA<UnexpectedFailure>());
      expect((f as UnexpectedFailure).cause, isA<StateError>());
    });

    test('guard envuelve en Result', () async {
      expect(await guard(() async => 1), isA<Ok<int>>());
      expect(await guard<int>(() async => throw const AuthException('x', code: 'over_request_rate_limit')),
          isA<Err<int>>().having((e) => e.failure, 'failure', isA<RateLimitFailure>()));
    });
  });
}
