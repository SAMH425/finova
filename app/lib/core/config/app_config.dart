/// Configuración inyectada en compilación con `--dart-define` o `--dart-define-from-file`.
/// Nunca contiene secretos de servidor: la publishable key de Supabase es pública por diseño
/// y la seguridad real la aplica RLS.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabasePublishableKey,
    required this.demoMode,
    required this.authRedirectUrl,
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
        supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
        supabasePublishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
        demoMode: bool.fromEnvironment('FINOVA_DEMO'),
        authRedirectUrl: String.fromEnvironment('AUTH_REDIRECT_URL', defaultValue: 'finova://auth-callback'),
      );

  final String supabaseUrl;
  final String supabasePublishableKey;
  final bool demoMode;
  final String authRedirectUrl;

  /// Lista de problemas de configuración. Vacía = configuración válida.
  List<String> get problems {
    final out = <String>[];
    if (supabaseUrl.isEmpty) {
      out.add('Falta SUPABASE_URL');
    } else {
      final uri = Uri.tryParse(supabaseUrl);
      if (uri == null || uri.scheme != 'https' && uri.host != 'localhost' && uri.host != '127.0.0.1' && uri.host != '10.0.2.2') {
        out.add('SUPABASE_URL debe usar HTTPS');
      }
    }
    if (supabasePublishableKey.isEmpty) out.add('Falta SUPABASE_PUBLISHABLE_KEY');
    if (supabasePublishableKey.startsWith('sb_secret_') || supabasePublishableKey.contains('service_role')) {
      out.add('Se detectó una clave secreta: nunca la incluyas en la app');
    }
    return out;
  }

  bool get isValid => problems.isEmpty;
}
