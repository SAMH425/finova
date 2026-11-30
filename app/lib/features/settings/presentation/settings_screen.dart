import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/routes.dart';
import '../../../core/error/failure.dart';
import '../../../design_system/design_system.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/auth_scaffold.dart' show showFailure;
import '../../profile/domain/profile.dart';
import '../../profile/presentation/profile_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('Tendrás que volver a iniciar sesión en este dispositivo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(
            key: const Key('signOut.confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final result = await ref.read(authRepositoryProvider).signOut();
    if (result case Err(:final failure) when context.mounted) showFailure(context, failure.message);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final theme = ref.watch(themePreferenceProvider);
    final p = context.palette;

    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, FinovaSpacing.lg, FinovaSpacing.md, FinovaSpacing.xs),
          child: Text(title.toUpperCase(), style: context.text.labelSmall),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        children: [
          section('Cuenta'),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('Perfil'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(Routes.profile),
          ),
          section('Apariencia'),
          Padding(
            padding: FinovaSpacing.screen,
            child: SegmentedButton<ThemePreference>(
              segments: const [
                ButtonSegment(value: ThemePreference.system, label: Text('Sistema'), icon: Icon(Icons.brightness_auto_outlined)),
                ButtonSegment(value: ThemePreference.light, label: Text('Claro'), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: ThemePreference.dark, label: Text('Oscuro'), icon: Icon(Icons.dark_mode_outlined)),
              ],
              selected: {theme},
              onSelectionChanged: settings.value == null
                  ? null
                  : (s) async {
                      final r = await ref.read(settingsControllerProvider.notifier).setTheme(s.first);
                      if (r case Err(:final failure) when context.mounted) showFailure(context, failure.message);
                    },
            ),
          ),
          section('Región'),
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Moneda'),
            trailing: Text(settings.value?.currency ?? '—', style: context.text.bodyMedium?.copyWith(color: p.textSecondary)),
          ),
          ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('Zona horaria'),
            trailing: Text(settings.value?.timezone ?? '—', style: context.text.bodyMedium?.copyWith(color: p.textSecondary)),
          ),
          section('Sesión'),
          ListTile(
            leading: Icon(Icons.logout_rounded, color: p.negative),
            title: Text('Cerrar sesión', style: TextStyle(color: p.negative)),
            onTap: () => _confirmSignOut(context, ref),
          ),
          if (settings.hasError)
            Padding(
              padding: const EdgeInsets.all(FinovaSpacing.md),
              child: Text(
                'No pudimos cargar tus ajustes.',
                style: context.text.bodySmall?.copyWith(color: p.negative),
              ),
            ),
        ],
      ),
    );
  }
}
