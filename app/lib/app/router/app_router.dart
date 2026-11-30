import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/auth_providers.dart';
import '../../features/auth/presentation/password_screens.dart';
import '../../features/auth/presentation/sign_in_screen.dart';
import '../../features/auth/presentation/sign_up_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/shell/presentation/app_shell.dart';
import '../../features/shell/presentation/section_screens.dart';
import 'routes.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // El router se crea una sola vez; los cambios de sesión solo disparan `refresh`.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final snapshot = auth.value;
      return resolveRedirect(
        // Si restaurar la sesión falla, se trata como sesión cerrada (nunca se inventa un usuario).
        signedIn: auth.hasError ? false : snapshot?.isSignedIn,
        passwordRecovery: snapshot?.passwordRecovery ?? false,
        location: state.matchedLocation,
      );
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInScreen()),
      GoRoute(path: Routes.signUp, builder: (_, _) => const SignUpScreen()),
      GoRoute(path: Routes.forgotPassword, builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: Routes.updatePassword, builder: (_, _) => const UpdatePasswordScreen()),
      GoRoute(
        path: Routes.settings,
        builder: (_, _) => const SettingsScreen(),
        routes: [GoRoute(path: 'profile', builder: (_, _) => const ProfileScreen())],
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen())]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.transactions,
              builder: (_, _) => const PendingSectionScreen(
                title: 'Movimientos',
                icon: Icons.swap_vert_rounded,
                description: 'Registro de ingresos, gastos y transferencias. Se habilita en la Fase 2.',
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.accounts,
              builder: (_, _) => const PendingSectionScreen(
                title: 'Cuentas',
                icon: Icons.account_balance_wallet_outlined,
                description: 'Cuentas bancarias, efectivo y tarjetas de crédito. Se habilita en la Fase 2.',
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.couple,
              builder: (_, _) => const PendingSectionScreen(
                title: 'Pareja',
                icon: Icons.favorite_outline_rounded,
                description: 'Invitaciones, gastos compartidos y saldos entre ambos. Se habilita en la Fase 3.',
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.analytics,
              builder: (_, _) => const PendingSectionScreen(
                title: 'Análisis',
                icon: Icons.insights_outlined,
                description: 'Reportes y gráficos de tus finanzas. Se habilita en la Fase 8.',
              ),
            ),
          ]),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
