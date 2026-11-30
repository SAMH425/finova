import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/error/failure.dart';
import '../../core/update/update_service.dart';
import '../../design_system/design_system.dart';

/// Diálogo de actualización con barra de progreso. Se usa al arrancar y desde Ajustes.
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(info: info),
  );
}

class _UpdateDialog extends ConsumerStatefulWidget {
  const _UpdateDialog({required this.info});
  final UpdateInfo info;

  @override
  ConsumerState<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<_UpdateDialog> {
  bool _working = false;
  double? _progress;
  String? _error;

  Future<void> _install() async {
    setState(() {
      _working = true;
      _error = null;
      _progress = 0;
    });
    final r = await ref
        .read(updateServiceProvider)
        .install(widget.info, onProgress: (p) => mounted ? setState(() => _progress = p) : null);
    if (!mounted) return;
    switch (r) {
      case Ok():
        Navigator.pop(context); // Android: el instalador del sistema toma el control. Windows: la app se reinicia.
      case Err(:final failure):
        setState(() {
          _working = false;
          _error = failure.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final android = UpdateService.platform == UpdatePlatform.android;
    return AlertDialog(
      title: Text('Nueva versión ${widget.info.version}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            android
                ? 'Se descargará e instalará encima de la actual. Tus datos se conservan.'
                : 'Se descargará, FINOVA se cerrará un momento y se abrirá actualizada. Tus datos se conservan.',
          ),
          if (_working) ...[const SizedBox(height: FinovaSpacing.md), LinearProgressIndicator(value: _progress)],
          if (_error != null) ...[
            const SizedBox(height: FinovaSpacing.sm),
            Text(_error!, style: TextStyle(color: context.palette.negative)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: const Text('Más tarde')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _working ? null : _install,
          child: const Text('Actualizar'),
        ),
      ],
    );
  }
}

/// Revisa una vez al abrir la app (solo en versiones publicadas y si el usuario no lo desactivó).
class UpdateOnLaunch extends ConsumerStatefulWidget {
  const UpdateOnLaunch({super.key, required this.navigatorKey, required this.child});
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<UpdateOnLaunch> createState() => _UpdateOnLaunchState();
}

class _UpdateOnLaunchState extends ConsumerState<UpdateOnLaunch> {
  bool _checked = false;

  Future<void> _maybeCheck() async {
    if (_checked || !kReleaseMode) return;
    final profile = ref.read(profileProvider).value;
    if (profile == null || !profile.onboarded || !profile.autoUpdate) return;
    _checked = true;
    final r = await ref.read(updateServiceProvider).check();
    final ctx = widget.navigatorKey.currentContext;
    if (r case Ok(value: final info?) when ctx != null && ctx.mounted) {
      await showUpdateDialog(ctx, info);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (_, _) => _maybeCheck());
    return widget.child;
  }
}
