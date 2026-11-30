import 'package:material_ui/material_ui.dart';

import '../../../design_system/design_system.dart';

/// Marco visual común de las pantallas de autenticación.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.child, this.showBack = false});

  final String title;
  final String subtitle;
  final Widget child;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: showBack ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(FinovaSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!showBack) ...[
                    const FinovaMark(),
                    const SizedBox(height: FinovaSpacing.xl),
                  ],
                  Text(title, style: context.text.displayMedium),
                  const SizedBox(height: FinovaSpacing.xs),
                  Text(subtitle, style: context.text.bodyLarge?.copyWith(color: p.textSecondary)),
                  const SizedBox(height: FinovaSpacing.xl),
                  child,
                ],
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
            child: Text('F', style: context.text.titleLarge?.copyWith(color: p.onAccent, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: FinovaSpacing.sm),
          Text('FINOVA', style: context.text.titleMedium?.copyWith(letterSpacing: 2)),
        ],
      ),
    );
  }
}

void showFailure(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
