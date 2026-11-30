import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/error/failure.dart';
import '../../design_system/design_system.dart';
import '../profile/domain/profile.dart';

/// Configuración inicial: nombre, moneda y zona horaria. Sin cuenta ni contraseña: todo vive en el celular.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  String _currency = 'COP';
  String _timezone = 'America/Bogota';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final r = await ref
        .read(profileRepositoryProvider)
        .completeOnboarding(displayName: _name.text, currency: _currency, timezone: _timezone);
    if (!mounted) return;
    setState(() => _saving = false);
    // En éxito el router redirige al Inicio al detectar el perfil completo.
    if (r case Err(:final failure)) showFinovaMessage(context, failure.message);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(FinovaSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FinovaMark(),
                    const SizedBox(height: FinovaSpacing.xl),
                    Text('Bienvenido a FINOVA', style: context.text.displayMedium),
                    const SizedBox(height: FinovaSpacing.xs),
                    Text(
                      'Tus datos se guardan solo en este celular. No necesitas crear una cuenta.',
                      style: context.text.bodyLarge?.copyWith(color: p.textSecondary),
                    ),
                    const SizedBox(height: FinovaSpacing.xl),
                    FinovaTextField(
                      key: const Key('onboarding.name'),
                      label: '¿Cómo te llamas?',
                      controller: _name,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Escribe tu nombre'
                          : (v.trim().length > 80 ? 'Máximo 80 caracteres' : null),
                      textInputAction: TextInputAction.done,
                    ),
                    const SizedBox(height: FinovaSpacing.md),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _currency,
                      decoration: const InputDecoration(labelText: 'Moneda principal'),
                      items: [
                        for (final e in supportedCurrencies.entries)
                          DropdownMenuItem(value: e.key, child: Text('${e.key} · ${e.value}')),
                      ],
                      onChanged: (v) => setState(() => _currency = v ?? _currency),
                    ),
                    const SizedBox(height: FinovaSpacing.md),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _timezone,
                      decoration: const InputDecoration(labelText: 'Zona horaria'),
                      items: [
                        for (final z in supportedTimezones)
                          DropdownMenuItem(value: z, child: Text(z.replaceAll('_', ' '))),
                      ],
                      onChanged: (v) => setState(() => _timezone = v ?? _timezone),
                    ),
                    const SizedBox(height: FinovaSpacing.xl),
                    FinovaButton(
                      key: const Key('onboarding.submit'),
                      label: 'Empezar',
                      loading: _saving,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marca tipográfica de FINOVA.
class FinovaMark extends StatelessWidget {
  const FinovaMark({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'FINOVA',
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(FinovaRadius.md)),
            alignment: Alignment.center,
            child: Text(
              'F',
              style: context.text.titleLarge?.copyWith(color: p.onAccent, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: FinovaSpacing.sm),
          Text('FINOVA', style: context.text.titleMedium?.copyWith(letterSpacing: 2)),
        ],
      ),
    );
  }
}
