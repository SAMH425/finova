import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../design_system/design_system.dart';
import '../../profile/domain/profile.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _rename(BuildContext context, WidgetRef ref, String current) async {
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tu nombre'),
        content: TextField(controller: controller, autofocus: true, maxLength: 80),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('Guardar')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !context.mounted) return;
    final r = await ref.read(profileRepositoryProvider).rename(name);
    if (r case Err(:final failure) when context.mounted) showFinovaMessage(context, failure.message);
  }

  Future<void> _erase(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDestructive(
      context,
      title: 'Borrar todos los datos',
      message: 'Se eliminarán tus cuentas, movimientos y ajustes de este celular. No se puede deshacer.',
      confirmLabel: 'Borrar todo',
    );
    if (!ok || !context.mounted) return;
    final r = await ref.read(profileRepositoryProvider).eraseAll();
    if (r case Err(:final failure) when context.mounted) showFinovaMessage(context, failure.message);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final theme = ref.watch(themePreferenceProvider);
    final p = context.palette;

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, FinovaSpacing.lg, FinovaSpacing.md, FinovaSpacing.xs),
      child: Text(title.toUpperCase(), style: context.text.labelSmall),
    );
    Widget value(String v) => Text(v, style: context.text.bodyMedium?.copyWith(color: p.textSecondary));

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        children: [
          section('Perfil'),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('Nombre'),
            trailing: value(profile?.displayName ?? '—'),
            onTap: profile == null ? null : () => _rename(context, ref, profile.displayName),
          ),
          section('Apariencia'),
          Padding(
            padding: FinovaSpacing.screen,
            child: SegmentedButton<ThemePreference>(
              segments: const [
                ButtonSegment(
                  value: ThemePreference.system,
                  label: Text('Sistema'),
                  icon: Icon(Icons.brightness_auto_outlined),
                ),
                ButtonSegment(
                  value: ThemePreference.light,
                  label: Text('Claro'),
                  icon: Icon(Icons.light_mode_outlined),
                ),
                ButtonSegment(value: ThemePreference.dark, label: Text('Oscuro'), icon: Icon(Icons.dark_mode_outlined)),
              ],
              selected: {theme},
              onSelectionChanged: (s) => ref.read(profileRepositoryProvider).setTheme(s.first),
            ),
          ),
          section('Región'),
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Moneda principal'),
            trailing: value(profile?.currency ?? '—'),
          ),
          ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('Zona horaria'),
            trailing: value(profile?.timezone ?? '—'),
          ),
          section('Privacidad'),
          const ListTile(
            leading: Icon(Icons.phonelink_lock_outlined),
            title: Text('Datos solo en este celular'),
            subtitle: Text('FINOVA no envía tu información a ningún servidor.'),
          ),
          ListTile(
            leading: Icon(Icons.delete_forever_outlined, color: p.negative),
            title: Text('Borrar todos los datos', style: TextStyle(color: p.negative)),
            onTap: () => _erase(context, ref),
          ),
        ],
      ),
    );
  }
}
