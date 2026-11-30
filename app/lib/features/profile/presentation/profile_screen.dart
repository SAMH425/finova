import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/error/failure.dart';
import '../../../design_system/design_system.dart';
import '../../auth/domain/auth_validators.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/auth_scaffold.dart' show showFailure;
import 'profile_providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _saving = false;
  bool _initialized = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final result = await ref.read(profileControllerProvider.notifier).rename(_name.text);
    if (!mounted) return;
    setState(() => _saving = false);
    showFailure(context, switch (result) { Ok() => 'Perfil actualizado', Err(:final failure) => failure.message });
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileControllerProvider);
    final email = ref.watch(currentUserProvider)?.email ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => FinovaErrorView(
          message: e is Failure ? e.message : 'No pudimos cargar tu perfil.',
          onRetry: () => ref.invalidate(profileControllerProvider),
        ),
        data: (p) {
          if (p == null) return const SizedBox.shrink();
          if (!_initialized) {
            _name.text = p.displayName;
            _initialized = true;
          }
          return ListView(
            padding: const EdgeInsets.all(FinovaSpacing.md),
            children: [
              Center(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: context.palette.accent.withValues(alpha: 0.16),
                  child: Text(
                    p.displayName.isEmpty ? '?' : p.displayName.characters.first.toUpperCase(),
                    style: context.text.headlineMedium?.copyWith(color: context.palette.accent),
                  ),
                ),
              ),
              const SizedBox(height: FinovaSpacing.lg),
              Form(
                key: _form,
                child: FinovaTextField(label: 'Nombre', controller: _name, validator: AuthValidators.displayName),
              ),
              const SizedBox(height: FinovaSpacing.md),
              Text('Correo', style: context.text.labelMedium),
              const SizedBox(height: FinovaSpacing.xxs),
              Text(email, style: context.text.bodyLarge),
              const SizedBox(height: FinovaSpacing.xl),
              FinovaButton(label: 'Guardar', loading: _saving, onPressed: _save),
            ],
          );
        },
      ),
    );
  }
}
