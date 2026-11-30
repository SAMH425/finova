/// Errores de dominio. La UI solo conoce estos tipos, nunca excepciones de librerías.
sealed class Failure implements Exception {
  const Failure(this.message);

  /// Mensaje en español apto para mostrar al usuario.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'Sin conexión. Revisa tu internet e inténtalo de nuevo.']);
}

final class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure([super.message = 'Tu sesión expiró. Inicia sesión de nuevo.']);
}

final class InvalidCredentialsFailure extends Failure {
  const InvalidCredentialsFailure([super.message = 'Correo o contraseña incorrectos.']);
}

final class ForbiddenFailure extends Failure {
  const ForbiddenFailure([super.message = 'No tienes permiso para realizar esta acción.']);
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message, {this.field});
  final String? field;
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message = 'No encontramos lo que buscabas.']);
}

final class ConflictFailure extends Failure {
  const ConflictFailure(super.message);
}

final class RateLimitFailure extends Failure {
  const RateLimitFailure([super.message = 'Demasiados intentos. Espera un momento.']);
}

final class UnexpectedFailure extends Failure {
  const UnexpectedFailure([super.message = 'Ocurrió un error inesperado.', this.cause]);
  final Object? cause;
}

/// Resultado explícito de operaciones que pueden fallar.
sealed class Result<T> {
  const Result();

  R fold<R>(R Function(T value) ok, R Function(Failure failure) err) => switch (this) {
        Ok<T>(:final value) => ok(value),
        Err<T>(:final failure) => err(failure),
      };
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

final class Err<T> extends Result<T> {
  const Err(this.failure);
  final Failure failure;
}
