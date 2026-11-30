import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/routes.dart';
import '../../../core/error/failure.dart';
import '../../../design_system/design_system.dart';
import '../domain/auth_validators.dart';
import 'auth_providers.dart';
import 'auth_scaffold.dart';

/// Solicitar enlace de recuperación.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _loading = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final result = await ref.read(authRepositoryProvider).sendPasswordReset(_email.text);
    if (!mounted) return;
    setState(() => _loading = false);
    switch (result) {
      case Ok():
        setState(() => _sent = true);
      case Err(:final failure):
        showFailure(context, failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return AuthScaffold(
        showBack: true,
        title: 'Enlace enviado',
        // Mismo mensaje exista o no la cuenta: no revela qué correos están registrados.
        subtitle: 'Si existe una cuenta con ese correo, recibirás un enlace para restablecer tu contraseña.',
        child: FinovaButton(label: 'Volver', onPressed: () => context.go(Routes.signIn)),
      );
    }
    return AuthScaffold(
      showBack: true,
      title: 'Recupera tu acceso',
      subtitle: 'Te enviaremos un enlace para crear una nueva contraseña.',
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FinovaTextField(
              label: 'Correo',
              controller: _email,
              validator: AuthValidators.email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: FinovaSpacing.lg),
            FinovaButton(label: 'Enviar enlace', loading: _loading, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}

/// Definir nueva contraseña (tras abrir el enlace de recuperación).
class UpdatePasswordScreen extends ConsumerStatefulWidget {
  const UpdatePasswordScreen({super.key});

  @override
  ConsumerState<UpdatePasswordScreen> createState() => _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends ConsumerState<UpdatePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final result = await ref.read(authRepositoryProvider).updatePassword(_password.text);
    if (!mounted) return;
    setState(() => _loading = false);
    switch (result) {
      case Ok():
        ref.invalidate(authStateProvider);
        context.go(Routes.home);
      case Err(:final failure):
        showFailure(context, failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Nueva contraseña',
      subtitle: 'Elige una contraseña segura que no uses en otros servicios.',
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FinovaTextField(
              label: 'Nueva contraseña',
              controller: _password,
              validator: AuthValidators.newPassword,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: FinovaSpacing.md),
            FinovaTextField(
              label: 'Confirmar contraseña',
              controller: _confirm,
              validator: AuthValidators.confirmPassword(() => _password.text),
              obscureText: true,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: FinovaSpacing.lg),
            FinovaButton(label: 'Guardar contraseña', loading: _loading, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
