import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/finance/presentation/account_form_screen.dart';
import '../../features/finance/presentation/budgets_screen.dart';
import '../../features/finance/presentation/categories_screen.dart';
import '../../features/finance/presentation/accounts_screen.dart';
import '../../features/finance/presentation/home_screen.dart';
import '../../features/finance/presentation/transactions_screen.dart';
import '../../features/analytics/analytics_screen.dart';
import '../../features/importing/presentation/import_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../features/wealth/presentation/investments_screen.dart';
import '../../features/planning/presentation/calendar_screen.dart';
import '../../features/planning/presentation/debts_screen.dart';
import '../../features/planning/presentation/goals_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/shell/presentation/app_shell.dart';
import '../providers.dart';
import 'routes.dart';

/// Navegador raíz: lo usan diálogos globales (actualizaciones).
final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  // Solo cambia la ruta cuando cambia el estado de configuración inicial, no en cada edición del perfil.
  ref.listen(profileProvider.select((p) => p.value?.onboarded), (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) =>
        resolveRedirect(onboarded: ref.read(profileProvider).value?.onboarded, location: state.matchedLocation),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen()),
      GoRoute(path: Routes.categories, builder: (_, _) => const CategoriesScreen()),
      GoRoute(path: Routes.budgets, builder: (_, _) => const BudgetsScreen()),
      GoRoute(path: Routes.calendar, builder: (_, _) => const CalendarScreen()),
      GoRoute(path: Routes.subscriptions, builder: (_, _) => const SubscriptionsScreen()),
      GoRoute(path: Routes.debts, builder: (_, _) => const DebtsScreen()),
      GoRoute(path: Routes.simulator, builder: (_, _) => const SimulatorScreen()),
      GoRoute(
        path: '/debts/:id',
        builder: (_, s) => DebtDetailScreen(debtId: s.pathParameters['id']!),
      ),
      GoRoute(path: Routes.goals, builder: (_, _) => const GoalsScreen()),
      GoRoute(path: Routes.investments, builder: (_, _) => const InvestmentsScreen()),
      GoRoute(path: Routes.reports, builder: (_, _) => const ReportsScreen()),
      GoRoute(path: Routes.importCsv, builder: (_, _) => const ImportScreen()),
      GoRoute(path: Routes.accountNew, builder: (_, _) => const AccountFormScreen()),
      GoRoute(
        path: '/accounts/:id',
        builder: (_, s) => AccountFormScreen(accountId: s.pathParameters['id']),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.transactions, builder: (_, _) => const TransactionsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.accounts, builder: (_, _) => const AccountsScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.couple,
                builder: (_, _) => const PendingSectionScreen(
                  title: 'Pareja',
                  icon: Icons.favorite_outline_rounded,
                  message:
                      'Compartir finanzas entre dos celulares requiere sincronización. Llegará en una fase posterior.',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.analytics, builder: (_, _) => const AnalyticsScreen())],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
