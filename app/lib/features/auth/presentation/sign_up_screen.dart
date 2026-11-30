import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/routes.dart';
import '../../../core/error/failure.dart';
import '../../../design_system/design_system.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_validators.dart';
import 'auth_providers.dart';
import 'auth_scaffold.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _emailSent = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final result = await ref.read(authRepositoryProvider).signUp(
          email: _email.text,
          password: _password.text,
          displayName: _name.text,
        );
    if (!mounted) return;
    setState(() => _loading = false);
    switch (result) {
      case Ok(value: SignUpOutcome.confirmationEmailSent):
        setState(() => _emailSent = true);
      case Ok():
        break; // Sesión iniciada: el router redirige.
      case Err(:final failure):
        showFailure(context, failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_emailSent) {
      return AuthScaffold(
        showBack: true,
        title: 'Revisa tu correo',
        subtitle: 'Enviamos un enlace de confirmación a ${_email.text.trim()}. Ábrelo desde este dispositivo.',
        child: FinovaButton(label: 'Volver a iniciar sesión', onPressed: () => context.go(Routes.signIn)),
      );
    }
    return AuthScaffold(
      showBack: true,
      title: 'Crea tu cuenta',
      subtitle: 'Tu información personal es privada. Tú decides qué compartir.',
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FinovaTextField(
                label: 'Nombre',
                controller: _name,
                validator: AuthValidators.displayName,
                autofillHints: const [AutofillHints.givenName],
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: FinovaSpacing.md),
              FinovaTextField(
                label: 'Correo',
                controller: _email,
                validator: AuthValidators.email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: FinovaSpacing.md),
              FinovaTextField(
                label: 'Contraseña',
                controller: _password,
                validator: AuthValidators.newPassword,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: FinovaSpacing.md),
              FinovaTextField(
                label: 'Confirmar contraseña',
                controller: _confirm,
                validator: AuthValidators.confirmPassword(() => _password.text),
                obscureText: true,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: FinovaSpacing.lg),
              FinovaButton(label: 'Crear cuenta', loading: _loading, onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}
