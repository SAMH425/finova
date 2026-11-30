/// Validaciones de formularios de autenticación. Funciones puras, sin Flutter.
abstract final class AuthValidators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Escribe tu correo';
    if (!_email.hasMatch(v)) return 'Correo no válido';
    return null;
  }

  /// Mínimo 10 caracteres, con letras y números. Debe coincidir con la política de Supabase Auth.
  static String? newPassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Escribe una contraseña';
    if (v.length < 10) return 'Mínimo 10 caracteres';
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
      return 'Combina letras y números';
    }
    return null;
  }

  static String? existingPassword(String? value) =>
      (value == null || value.isEmpty) ? 'Escribe tu contraseña' : null;

  static String? Function(String?) confirmPassword(String Function() original) =>
      (value) => value != original() ? 'Las contraseñas no coinciden' : null;

  static String? displayName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Escribe tu nombre';
    if (v.length > 80) return 'Máximo 80 caracteres';
    return null;
  }
}
