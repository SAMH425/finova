import 'dart:async';
import 'package:http/http.dart' show ClientException;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'failure.dart';

/// Punto único de traducción de excepciones de infraestructura a [Failure].
Failure mapToFailure(Object error) {
  if (error is Failure) return error;
  if (error is ClientException || error is TimeoutException || error is AuthRetryableFetchException) {
    return const NetworkFailure();
  }
  if (error is AuthException) return _mapAuth(error);
  if (error is PostgrestException) return _mapPostgrest(error);
  return UnexpectedFailure('Ocurrió un error inesperado.', error);
}

Failure _mapAuth(AuthException e) {
  final code = e.code ?? '';
  switch (code) {
    case 'invalid_credentials':
      return const InvalidCredentialsFailure();
    case 'email_not_confirmed':
      return const ValidationFailure('Confirma tu correo antes de iniciar sesión.', field: 'email');
    case 'user_already_exists':
    case 'email_exists':
      return const ConflictFailure('Ya existe una cuenta con ese correo.');
    case 'weak_password':
      return const ValidationFailure('La contraseña es demasiado débil.', field: 'password');
    case 'over_request_rate_limit':
    case 'over_email_send_rate_limit':
      return const RateLimitFailure();
    case 'session_expired':
    case 'session_not_found':
    case 'refresh_token_not_found':
      return const UnauthorizedFailure();
  }
  if (e.statusCode == '429') return const RateLimitFailure();
  return UnexpectedFailure('No pudimos completar la autenticación.', e);
}

/// Códigos de Postgres y los propios de FINOVA (clase FN, ver docs/API_CONTRACTS.md).
Failure _mapPostgrest(PostgrestException e) {
  switch (e.code) {
    case '42501':
      return ForbiddenFailure(e.message.isNotEmpty && !e.message.contains('row-level security')
          ? e.message
          : const ForbiddenFailure().message);
    case 'PGRST301':
    case '28000':
      return const UnauthorizedFailure();
    case 'PGRST116':
      return const NotFoundFailure();
    case '23505':
      return const ConflictFailure('Ya existe un registro con esos datos.');
    case '23503':
    case '23514':
      return ValidationFailure(e.message);
  }
  if (e.code != null && e.code!.startsWith('FN')) {
    // Errores de negocio lanzados por funciones SQL: el mensaje ya está en español.
    return ValidationFailure(e.message);
  }
  return UnexpectedFailure('Ocurrió un error inesperado.', e);
}

/// Ejecuta [action] y convierte cualquier excepción en [Err].
Future<Result<T>> guard<T>(Future<T> Function() action) async {
  try {
    return Ok(await action());
  } catch (e) {
    return Err(mapToFailure(e));
  }
}
