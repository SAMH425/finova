import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../design_system/design_system.dart';

/// Tiempo en segundo plano tras el cual se vuelve a pedir el PIN.
const relockAfter = Duration(minutes: 1);

final localAuthProvider = Provider<LocalAuthentication>((ref) => LocalAuthentication());

/// true = la app está bloqueada y debe mostrar la pantalla de PIN.
class AppLockController extends Notifier<bool> {
  DateTime? _backgroundSince;

  @override
  bool build() {
    // Bloqueada al arrancar si hay PIN configurado.
    final hasPin = ref.read(profileProvider).value?.hasPin ?? false;
    ref.listen(profileProvider.select((p) => p.value?.hasPin), (prev, hasPin) {
      // Si el PIN se acaba de cargar al iniciar, bloquea; si se quita, desbloquea.
      if (prev == null && hasPin == true) state = true;
      if (hasPin == false) state = false;
    });
    return hasPin;
  }

  void unlock() => state = false;

  void onBackground() => _backgroundSince = DateTime.now();

  void onForeground() {
    final since = _backgroundSince;
    _backgroundSince = null;
    final hasPin = ref.read(profileProvider).value?.hasPin ?? false;
    if (hasPin && since != null && DateTime.now().difference(since) >= relockAfter) state = true;
  }
}

final appLockProvider = NotifierProvider<AppLockController, bool>(AppLockController.new);

/// Envuelve la app y superpone la pantalla de bloqueo cuando corresponde.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = ref.read(appLockProvider.notifier);
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) c.onBackground();
    if (s == AppLifecycleState.resumed) c.onForeground();
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(appLockProvider);
    return Stack(
      children: [
        // El contenido queda oculto a lectores de pantalla y capturas mientras está bloqueado.
        ExcludeSemantics(
          excluding: locked,
          child: Offstage(offstage: locked, child: widget.child),
        ),
        if (locked) const Positioned.fill(child: LockScreen()),
      ],
    );
  }
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String _pin = '';
  String? _error;
  bool _checking = false;
  int _failures = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometrics());
  }

  Future<void> _tryBiometrics() async {
    if (!(ref.read(profileProvider).value?.biometricsEnabled ?? false)) return;
    try {
      final ok = await ref
          .read(localAuthProvider)
          .authenticate(localizedReason: 'Desbloquea FINOVA', biometricOnly: false);
      if (ok && mounted) ref.read(appLockProvider.notifier).unlock();
    } on PlatformException {
      // Sin biometría disponible: se usa el PIN.
    } on LocalAuthException {
      // Cancelado o no disponible: se usa el PIN.
    }
  }

  Future<void> _press(String d) async {
    if (_checking || _pin.length >= 6) return;
    setState(() {
      _pin += d;
      _error = null;
    });
    if (_pin.length >= 4) await _check(final_: _pin.length == 6);
  }

  Future<void> _check({required bool final_}) async {
    setState(() => _checking = true);
    final ok = await ref.read(profileRepositoryProvider).verifyPin(_pin);
    if (!mounted) return;
    setState(() => _checking = false);
    if (ok) {
      ref.read(appLockProvider.notifier).unlock();
    } else if (final_) {
      _failures++;
      // Pausa creciente tras varios intentos fallidos.
      final wait = _failures >= 5 ? Duration(seconds: 5 * (_failures - 4)) : Duration.zero;
      setState(() {
        _pin = '';
        _error = wait == Duration.zero ? 'PIN incorrecto' : 'PIN incorrecto. Espera ${wait.inSeconds} s';
        _checking = wait > Duration.zero;
      });
      if (wait > Duration.zero) {
        await Future<void>.delayed(wait);
        if (mounted) setState(() => _checking = false);
      }
    }
  }

  void _submitShort() {
    // PIN de 4 o 5 dígitos que no coincidió en la verificación automática: se confirma con el botón.
    if (_pin.length >= 4 && !_checking) {
      _check(final_: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bio = ref.watch(profileProvider).value?.biometricsEnabled ?? false;
    Widget key(String label, {VoidCallback? onTap, Widget? child}) => SizedBox(
      width: 76,
      height: 76,
      child: TextButton(
        style: TextButton.styleFrom(shape: const CircleBorder(), foregroundColor: p.textPrimary),
        onPressed: onTap,
        child: child ?? Text(label, style: context.text.headlineMedium),
      ),
    );

    return Material(
      color: p.background,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, size: 40, color: p.accent),
                const SizedBox(height: FinovaSpacing.md),
                Text('Ingresa tu PIN', style: context.text.titleLarge),
                const SizedBox(height: FinovaSpacing.lg),
                Semantics(
                  label: '${_pin.length} dígitos ingresados',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 6; i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _pin.length ? p.accent : p.border,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 32,
                  child: Center(
                    child: Text(_error ?? '', style: context.text.bodySmall?.copyWith(color: p.negative)),
                  ),
                ),
                for (final row in const [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [for (final d in row) key(d, onTap: () => _press(d))],
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    bio
                        ? key('', onTap: _tryBiometrics, child: const Icon(Icons.fingerprint_rounded, size: 32))
                        : key('', onTap: _submitShort, child: const Icon(Icons.check_rounded)),
                    key('0', onTap: () => _press('0')),
                    key(
                      '',
                      onTap: _pin.isEmpty ? null : () => setState(() => _pin = _pin.substring(0, _pin.length - 1)),
                      child: const Icon(Icons.backspace_outlined),
                    ),
                  ],
                ),
                if (bio) TextButton(onPressed: _submitShort, child: const Text('Confirmar PIN')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
