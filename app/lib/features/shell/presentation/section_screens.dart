import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/routes.dart';
import '../../../design_system/design_system.dart';
import '../../profile/presentation/profile_providers.dart';

/// Inicio. En Fase 1 muestra saludo y fecha reales; los bloques financieros llegan en Fase 2.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, this.now});

  /// Inyectable para pruebas.
  final DateTime? now;

  static String greetingFor(DateTime t) => switch (t.hour) {
        < 12 => 'Buenos días',
        < 19 => 'Buenas tardes',
        _ => 'Buenas noches',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = now ?? DateTime.now();
    final name = ref.watch(profileControllerProvider).value?.displayName ?? '';
    final date = DateFormat("EEEE d 'de' MMMM", 'es_CO').format(t);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 88,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name.isEmpty ? greetingFor(t) : '${greetingFor(t)}, $name', style: context.text.headlineMedium),
            const SizedBox(height: FinovaSpacing.xxs),
            Text(toBeginningOfSentenceCase(date), style: context.text.bodySmall),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      body: const FinovaEmptyState(
        icon: Icons.dashboard_customize_outlined,
        title: 'Tu panel está en construcción',
        message: 'Patrimonio, disponible, ingresos y gastos del mes aparecerán aquí cuando el módulo de cuentas esté listo.',
      ),
    );
  }
}

/// Sección cuyo módulo aún no está implementado. Lo dice explícitamente; nunca simula datos.
class PendingSectionScreen extends StatelessWidget {
  const PendingSectionScreen({super.key, required this.title, required this.icon, required this.description});

  final String title;
  final IconData icon;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FinovaEmptyState(icon: icon, title: 'Módulo en desarrollo', message: description),
    );
  }
}

/// Pantalla de espera mientras se restaura la sesión.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}
