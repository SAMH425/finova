import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../app/router/routes.dart';
import '../../../core/error/failure.dart';
import '../../../core/security/pin_hasher.dart';
import '../../../core/update/update_service.dart';
import '../../../design_system/design_system.dart';
import '../../profile/domain/profile.dart';
import '../../security/app_lock.dart';
import '../../update/update_ui.dart';

final appVersionProvider = FutureProvider<String>((ref) async {
  final s = ref.read(updateServiceProvider);
  return '${await s.currentVersion()} (${await s.currentBuild()})';
});

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _checkingUpdate = false;
  bool _busy = false;

  void _msg(String m) => showFinovaMessage(context, m);

  Future<String?> _ask(String title, {String initial = '', bool pin = false, int maxLength = 80}) async {
    final c = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const Key('settings.input'),
          controller: c,
          autofocus: true,
          obscureText: pin,
          maxLength: pin ? 6 : maxLength,
          keyboardType: pin ? TextInputType.number : null,
          inputFormatters: pin ? [FilteringTextInputFormatter.digitsOnly] : null,
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          TextButton(
            key: const Key('settings.input.ok'),
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
    c.dispose();
    return v;
  }

  Future<void> _rename(String current) async {
    final name = await _ask('Tu nombre', initial: current);
    if (name == null || !mounted) return;
    final r = await ref.read(profileRepositoryProvider).rename(name);
    if (r case Err(:final failure)) _msg(failure.message);
  }

  // ── Seguridad ──
  Future<void> _setPin() async {
    final a = await _ask('Crea un PIN (4 a 6 números)', pin: true);
    if (a == null || !mounted) return;
    if (!PinHasher.isValidPin(a)) return _msg('El PIN debe tener de 4 a 6 números.');
    final b = await _ask('Repite el PIN', pin: true);
    if (b == null || !mounted) return;
    if (a != b) return _msg('Los PIN no coinciden.');
    setState(() => _busy = true);
    final r = await ref.read(profileRepositoryProvider).setPin(a);
    if (!mounted) return;
    setState(() => _busy = false);
    _msg(r is Ok ? 'PIN activado. FINOVA se bloqueará al abrirla.' : (r as Err).failure.message);
  }

  Future<void> _removePin() async {
    final cur = await _ask('PIN actual', pin: true);
    if (cur == null || !mounted) return;
    setState(() => _busy = true);
    final r = await ref.read(profileRepositoryProvider).removePin(cur);
    if (!mounted) return;
    setState(() => _busy = false);
    _msg(r is Ok ? 'PIN desactivado' : (r as Err).failure.message);
  }

  Future<void> _toggleBiometrics(bool enable) async {
    if (enable) {
      final auth = ref.read(localAuthProvider);
      try {
        if (!await auth.isDeviceSupported()) return _msg('Este dispositivo no tiene huella ni rostro configurados.');
        final ok = await auth.authenticate(localizedReason: 'Confirma para activar el desbloqueo biométrico');
        if (!ok) return;
      } on PlatformException catch (e) {
        return _msg('No se pudo usar la biometría: ${e.message ?? e.code}');
      } on LocalAuthException catch (e) {
        return _msg('No se pudo usar la biometría: ${e.description ?? e.code.name}');
      }
    }
    final r = await ref.read(profileRepositoryProvider).setBiometrics(enable);
    if (r case Err(:final failure)) _msg(failure.message);
  }

  // ── Datos ──
  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final json = await ref.read(backupServiceProvider).exportJson();
      final name = 'finova-copia-${DateFormat('yyyy-MM-dd-HHmm').format(DateTime.now())}.json';
      if (Platform.isAndroid || Platform.isIOS) {
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}/$name');
        await f.writeAsString(json);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(f.path, mimeType: 'application/json')],
            subject: name,
          ),
        );
      } else {
        final loc = await getSaveLocation(
          suggestedName: name,
          acceptedTypeGroups: const [
            XTypeGroup(
              label: 'Copia FINOVA',
              extensions: ['json'],
              mimeTypes: ['application/json', 'text/plain', 'application/octet-stream'],
              uniformTypeIdentifiers: ['public.json'],
            ),
          ],
        );
        if (loc == null) return;
        await File(loc.path).writeAsString(json);
        if (mounted) _msg('Copia guardada');
      }
    } catch (e) {
      if (mounted) _msg('No se pudo exportar la copia.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Copia FINOVA',
          extensions: ['json'],
          mimeTypes: ['application/json', 'text/plain', 'application/octet-stream'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    final ok = await confirmDestructive(
      context,
      title: 'Restaurar copia',
      message: 'Se reemplazarán TODOS los datos de este dispositivo por los de "${file.name}".',
      confirmLabel: 'Restaurar',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final r = await ref.read(backupServiceProvider).importJson(await file.readAsString());
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r) {
      case Ok(:final value):
        _msg(
          'Restaurado: ${value.accounts} cuentas, ${value.transactions} movimientos, ${value.budgets} presupuestos.',
        );
      case Err(:final failure):
        _msg(failure.message);
    }
  }

  Future<void> _erase() async {
    final ok = await confirmDestructive(
      context,
      title: 'Borrar todos los datos',
      message:
          'Se eliminarán tus cuentas, movimientos, presupuestos y ajustes de este dispositivo. No se puede deshacer.',
      confirmLabel: 'Borrar todo',
    );
    if (!ok || !mounted) return;
    final r = await ref.read(profileRepositoryProvider).eraseAll();
    if (r case Err(:final failure) when mounted) _msg(failure.message);
  }

  // ── Actualizaciones ──
  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    final r = await ref.read(updateServiceProvider).check();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    switch (r) {
      case Ok(value: final info?):
        await showUpdateDialog(context, info);
      case Ok():
        _msg('Ya tienes la última versión');
      case Err(:final failure):
        _msg(failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).value;
    final theme = ref.watch(themePreferenceProvider);
    final version = ref.watch(appVersionProvider).value ?? '';
    final p = context.palette;
    final canUpdate = UpdateService.platform != UpdatePlatform.unsupported;

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, FinovaSpacing.lg, FinovaSpacing.md, FinovaSpacing.xs),
      child: Text(title.toUpperCase(), style: context.text.labelSmall),
    );
    Widget value(String v) => Text(v, style: context.text.bodyMedium?.copyWith(color: p.textSecondary));
    const chevron = Icon(Icons.chevron_right_rounded);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajustes'),
        bottom: _busy
            ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: FinovaSpacing.xl),
        children: [
          section('Perfil'),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('Nombre'),
            trailing: value(profile?.displayName ?? '—'),
            onTap: profile == null ? null : () => _rename(profile.displayName),
          ),
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Moneda principal'),
            trailing: value(profile?.currency ?? '—'),
          ),
          section('Apariencia'),
          Padding(
            padding: FinovaSpacing.screen,
            child: SegmentedButton<ThemePreference>(
              segments: const [
                ButtonSegment(value: ThemePreference.system, label: Text('Sistema')),
                ButtonSegment(value: ThemePreference.light, label: Text('Claro')),
                ButtonSegment(value: ThemePreference.dark, label: Text('Oscuro')),
              ],
              selected: {theme},
              showSelectedIcon: false,
              onSelectionChanged: (s) => ref.read(profileRepositoryProvider).setTheme(s.first),
            ),
          ),
          section('Organización'),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('Categorías'),
            trailing: chevron,
            onTap: () => context.push(Routes.categories),
          ),
          ListTile(
            leading: const Icon(Icons.donut_large_rounded),
            title: const Text('Presupuestos'),
            trailing: chevron,
            onTap: () => context.push(Routes.budgets),
          ),
          section('Seguridad'),
          if (profile?.hasPin ?? false) ...[
            ListTile(
              leading: const Icon(Icons.pin_outlined),
              title: const Text('Cambiar PIN'),
              onTap: _busy ? null : _setPin,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.fingerprint_rounded),
              title: const Text('Desbloquear con huella o rostro'),
              value: profile?.biometricsEnabled ?? false,
              onChanged: _busy ? null : _toggleBiometrics,
            ),
            ListTile(
              leading: const Icon(Icons.lock_open_rounded),
              title: const Text('Quitar PIN'),
              onTap: _busy ? null : _removePin,
            ),
          ] else
            ListTile(
              key: const Key('settings.setPin'),
              leading: const Icon(Icons.lock_outline_rounded),
              title: const Text('Proteger con PIN'),
              subtitle: const Text('Pide el PIN al abrir FINOVA'),
              onTap: _busy ? null : _setPin,
            ),
          section('Datos'),
          const ListTile(
            leading: Icon(Icons.phonelink_lock_outlined),
            title: Text('Tus datos viven solo en este dispositivo'),
            subtitle: Text('Haz copias para no perderlos al desinstalar o para pasarlos a otro dispositivo.'),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('Exportar copia de seguridad'),
            onTap: _busy ? null : _export,
          ),
          ListTile(
            leading: const Icon(Icons.restore_rounded),
            title: const Text('Restaurar copia'),
            onTap: _busy ? null : _import,
          ),
          ListTile(
            leading: Icon(Icons.delete_forever_outlined, color: p.negative),
            title: Text('Borrar todos los datos', style: TextStyle(color: p.negative)),
            onTap: _busy ? null : _erase,
          ),
          section('Actualizaciones'),
          if (canUpdate) ...[
            SwitchListTile(
              secondary: const Icon(Icons.system_update_outlined),
              title: const Text('Buscar al abrir la app'),
              value: profile?.autoUpdate ?? true,
              onChanged: (v) => ref.read(profileRepositoryProvider).setAutoUpdate(v),
            ),
            ListTile(
              leading: const Icon(Icons.refresh_rounded),
              title: const Text('Buscar actualización ahora'),
              trailing: _checkingUpdate
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : null,
              onTap: _checkingUpdate ? null : _checkUpdate,
            ),
          ],
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('Versión'),
            trailing: value(version),
          ),
        ],
      ),
    );
  }
}
