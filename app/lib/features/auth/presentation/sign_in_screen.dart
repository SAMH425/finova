import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/routes.dart';
import '../../../core/error/failure.dart';
import '../../../design_system/design_system.dart';
import '../domain/auth_validators.dart';
import 'auth_providers.dart';
import 'auth_scaffold.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final result = await ref.read(authRepositoryProvider).signIn(email: _email.text, password: _password.text);
    if (!mounted) return;
    setState(() => _loading = false);
    // En éxito, el router redirige solo al detectar la sesión.
    if (result case Err(:final failure)) showFailure(context, failure.message);
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Bienvenido',
      subtitle: 'Inicia sesión para ver tus finanzas.',
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FinovaTextField(
                key: const Key('signIn.email'),
                label: 'Correo',
                controller: _email,
                validator: AuthValidators.email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: FinovaSpacing.md),
              FinovaTextField(
                key: const Key('signIn.password'),
                label: 'Contraseña',
                controller: _password,
                validator: AuthValidators.existingPassword,
                obscureText: _obscure,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                suffix: IconButton(
                  tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _loading ? null : () => context.push(Routes.forgotPassword),
                  child: const Text('¿Olvidaste tu contraseña?'),
                ),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              FinovaButton(key: const Key('signIn.submit'), label: 'Iniciar sesión', loading: _loading, onPressed: _submit),
              const SizedBox(height: FinovaSpacing.sm),
              FinovaButton(
                label: 'Crear cuenta',
                secondary: true,
                onPressed: _loading ? null : () => context.push(Routes.signUp),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
