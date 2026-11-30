/// Rutas de la app. Los deep links usan el esquema `finova://` (ver docs/API_CONTRACTS.md).
abstract final class Routes {
  static const splash = '/splash';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const forgotPassword = '/forgot-password';
  static const updatePassword = '/update-password';

  static const home = '/home';
  static const transactions = '/transactions';
  static const accounts = '/accounts';
  static const couple = '/couple';
  static const analytics = '/analytics';

  static const settings = '/settings';
  static const profile = '/settings/profile';

  static const publicRoutes = {signIn, signUp, forgotPassword};
}

/// Lógica de redirección pura (testeable sin Flutter).
/// [signedIn] null = la sesión aún se está restaurando.
String? resolveRedirect({required bool? signedIn, required bool passwordRecovery, required String location}) {
  if (signedIn == null) return location == Routes.splash ? null : Routes.splash;
  if (passwordRecovery) return location == Routes.updatePassword ? null : Routes.updatePassword;

  final isPublic = Routes.publicRoutes.contains(location);
  if (!signedIn) return isPublic ? null : Routes.signIn;
  if (isPublic || location == Routes.splash || location == Routes.updatePassword) return Routes.home;
  return null;
}
