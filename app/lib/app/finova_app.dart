import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../features/profile/domain/profile.dart';
import '../features/profile/presentation/profile_providers.dart';
import 'router/app_router.dart';

const _locale = Locale('es', 'CO');
const _supportedLocales = [Locale('es', 'CO'), Locale('es'), Locale('en')];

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
      locale: _locale,
      supportedLocales: _supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

/// Se muestra cuando faltan credenciales de Supabase. No se simula ningún backend.
class ConfigMissingApp extends StatelessWidget {
  const ConfigMissingApp({super.key, required this.problems});

  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: FinovaTheme.light(),
      darkTheme: FinovaTheme.dark(),
      locale: _locale,
      supportedLocales: _supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(
        builder: (context) => Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(FinovaSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Configuración incompleta', style: context.text.headlineMedium),
                  const SizedBox(height: FinovaSpacing.sm),
                  Text(
                    'FINOVA necesita un proyecto de Supabase. Ejecuta la app con '
                    '--dart-define-from-file=env/dev.json (ver README).',
                    style: context.text.bodyMedium,
                  ),
                  const SizedBox(height: FinovaSpacing.md),
                  for (final p in problems)
                    Padding(
                      padding: const EdgeInsets.only(bottom: FinovaSpacing.xs),
                      child: Text('• $p', style: context.text.bodyMedium?.copyWith(color: context.palette.negative)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
