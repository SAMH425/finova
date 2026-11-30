import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../features/planning/presentation/planning_services.dart';
import '../features/profile/domain/profile.dart';
import '../features/security/app_lock.dart';
import '../features/update/update_ui.dart';
import 'providers.dart';
import 'router/app_router.dart';

class FinovaApp extends ConsumerWidget {
  const FinovaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final theme = ref.watch(themePreferenceProvider);
    return MaterialApp.router(
      title: 'FINOVA',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: FinovaTheme.light(),
      darkTheme: FinovaTheme.dark(),
      themeMode: switch (theme) {
        ThemePreference.system => ThemeMode.system,
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
      },
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO'), Locale('es'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => AppLockGate(
        child: PlanningServices(
          child: UpdateOnLaunch(navigatorKey: rootNavigatorKey, child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}
