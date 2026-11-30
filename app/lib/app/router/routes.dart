/// Rutas de la app. Los widgets nativos usarán deep links `finova://<ruta>` (Fase 7).
abstract final class Routes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';

  static const home = '/home';
  static const transactions = '/transactions';
  static const accounts = '/accounts';
  static const couple = '/couple';
  static const analytics = '/analytics';

  static const accountNew = '/accounts/new';
  static String accountEdit(String id) => '/accounts/$id';

  static const settings = '/settings';
  static const categories = '/settings/categories';
  static const budgets = '/budgets';
  static const calendar = '/calendar';
  static const subscriptions = '/subscriptions';
  static const debts = '/debts';
  static String debt(String id) => '/debts/$id';
  static const simulator = '/simulator';
  static const goals = '/goals';
  static const investments = '/investments';
  static const reports = '/reports';
  static const importCsv = '/import';
}

/// Redirección pura (testeable). [onboarded] null = el perfil aún se está cargando.
String? resolveRedirect({required bool? onboarded, required String location}) {
  if (onboarded == null) return location == Routes.splash ? null : Routes.splash;
  if (!onboarded) return location == Routes.onboarding ? null : Routes.onboarding;
  if (location == Routes.splash || location == Routes.onboarding) return Routes.home;
  return null;
}
