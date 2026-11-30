import 'package:material_ui/material_ui.dart';

import '../theme/finova_palette.dart';
import '../tokens/finova_tokens.dart';

/// Botón principal. Muestra un indicador mientras [loading] es true y se deshabilita.
class FinovaButton extends StatelessWidget {
  const FinovaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.secondary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final child = AnimatedSwitcher(
      duration: FinovaMotion.fast,
      child: loading
          ? SizedBox.square(
              key: const ValueKey('loading'),
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: secondary ? context.palette.textPrimary : context.palette.onAccent,
              ),
            )
          : Text(label, key: const ValueKey('label')),
    );
    final action = loading ? null : onPressed;
    return Semantics(
      button: true,
      label: loading ? '$label, cargando' : null,
      child: secondary
          ? OutlinedButton(onPressed: action, child: child)
          : FilledButton(onPressed: action, child: child),
    );
  }
}

/// Campo de texto con etiqueta y validación.
class FinovaTextField extends StatelessWidget {
  const FinovaTextField({
    super.key,
    required this.label,
    this.controller,
    this.validator,
    this.keyboardType,
    this.obscureText = false,
    this.autofillHints,
    this.textInputAction,
    this.onFieldSubmitted,
    this.enabled = true,
    this.suffix,
  });

  final String label;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final void Function(String)? onFieldSubmitted;
  final bool enabled;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      obscureText: obscureText,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      enabled: enabled,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      style: context.text.bodyLarge,
      decoration: InputDecoration(labelText: label, suffixIcon: suffix),
    );
  }
}

/// Superficie contenedora. Úsala solo cuando agrupar aporta claridad.
class FinovaCard extends StatelessWidget {
  const FinovaCard({super.key, required this.child, this.padding, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(FinovaRadius.lg);
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding ?? const EdgeInsets.all(FinovaSpacing.md), child: child),
      ),
    );
  }
}

/// Estado vacío o de módulo no disponible. Nunca muestra datos ficticios.
class FinovaEmptyState extends StatelessWidget {
  const FinovaEmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FinovaSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(FinovaSpacing.md),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(FinovaRadius.lg),
              ),
              child: Icon(icon, color: p.accent, size: 28),
            ),
            const SizedBox(height: FinovaSpacing.md),
            Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: FinovaSpacing.xs),
            Text(
              message,
              style: context.text.bodyMedium?.copyWith(color: p.textSecondary),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: FinovaSpacing.lg), action!],
          ],
        ),
      ),
    );
  }
}

/// Muestra un error recuperable con opción de reintentar.
class FinovaErrorView extends StatelessWidget {
  const FinovaErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return FinovaEmptyState(
      icon: Icons.error_outline_rounded,
      title: 'Algo salió mal',
      message: message,
      action: onRetry == null ? null : TextButton(onPressed: onRetry, child: const Text('Reintentar')),
    );
  }
}

/// Mensaje breve no bloqueante.
void showFinovaMessage(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}

/// Confirmación para acciones destructivas (spec §21). Devuelve true si el usuario confirma.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        TextButton(
          key: const Key('confirm.destructive'),
          style: TextButton.styleFrom(foregroundColor: c.palette.negative),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}
