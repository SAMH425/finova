import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design_system/design_system.dart';
import '../../finance/presentation/transaction_sheet.dart';

/// Ancho a partir del cual se usa la barra lateral (tablet horizontal / PC).
const wideLayoutBreakpoint = 840.0;

/// Contenedor de las 5 secciones principales (spec §20) con acción rápida global de registro.
/// Celular: barra inferior + botón flotante. PC/tablet: barra lateral + contenido centrado.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Inicio'),
    (Icons.swap_vert_rounded, Icons.swap_vert_rounded, 'Movimientos'),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Cuentas'),
    (Icons.favorite_outline_rounded, Icons.favorite_rounded, 'Pareja'),
    (Icons.insights_outlined, Icons.insights_rounded, 'Análisis'),
  ];

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutBreakpoint;
    if (!wide) {
      return Scaffold(
        body: shell,
        floatingActionButton: FloatingActionButton(
          key: const Key('quickAdd'),
          tooltip: 'Registrar movimiento',
          onPressed: () => openTransactionSheet(context),
          child: const Icon(Icons.add_rounded),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          destinations: [
            for (final (icon, selected, label) in _items)
              NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: label),
          ],
          onDestinationSelected: _go,
        ),
      );
    }

    final p = context.palette;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            backgroundColor: p.surface,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            labelType: NavigationRailLabelType.all,
            indicatorColor: p.accent.withValues(alpha: 0.16),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: FinovaSpacing.md),
              child: FloatingActionButton(
                key: const Key('quickAdd'),
                elevation: 0,
                tooltip: 'Registrar movimiento',
                onPressed: () => openTransactionSheet(context),
                child: const Icon(Icons.add_rounded),
              ),
            ),
            destinations: [
              for (final (icon, selected, label) in _items)
                NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label)),
            ],
          ),
          VerticalDivider(width: 1, color: p.border),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: shell),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sección cuyo módulo aún no está implementado. Lo dice explícitamente; nunca simula datos.
class PendingSectionScreen extends StatelessWidget {
  const PendingSectionScreen({super.key, required this.title, required this.icon, required this.message});

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FinovaEmptyState(icon: icon, title: 'Módulo en desarrollo', message: message),
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}
