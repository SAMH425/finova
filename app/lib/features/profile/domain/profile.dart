import '../../../core/error/failure.dart';

enum ThemePreference { system, light, dark }

/// Perfil y ajustes del usuario en este dispositivo.
class UserProfile {
  const UserProfile({
    required this.displayName,
    required this.currency,
    required this.timezone,
    required this.theme,
    required this.onboarded,
    this.hasPin = false,
    this.biometricsEnabled = false,
    this.autoUpdate = true,
  });

  final String displayName;
  final String currency;
  final String timezone;
  final ThemePreference theme;
  final bool onboarded;
  final bool hasPin;
  final bool biometricsEnabled;
  final bool autoUpdate;
}

abstract interface class ProfileRepository {
  Stream<UserProfile> watch();
  Future<Result<void>> completeOnboarding({
    required String displayName,
    required String currency,
    required String timezone,
  });
  Future<Result<void>> rename(String displayName);
  Future<Result<void>> setTheme(ThemePreference theme);
  Future<Result<void>> setAutoUpdate(bool enabled);

  /// Bloqueo: el PIN se guarda solo como hash con sal.
  Future<Result<void>> setPin(String pin);
  Future<bool> verifyPin(String pin);
  Future<Result<void>> removePin(String currentPin);
  Future<Result<void>> setBiometrics(bool enabled);

  /// Borra todos los datos del dispositivo y vuelve a la configuración inicial.
  Future<Result<void>> eraseAll();
}

const supportedCurrencies = {'COP': 'Peso colombiano', 'USD': 'Dólar estadounidense', 'EUR': 'Euro'};
const supportedTimezones = [
  'America/Bogota',
  'America/Mexico_City',
  'America/Lima',
  'America/New_York',
  'America/Santiago',
  'Europe/Madrid',
];
