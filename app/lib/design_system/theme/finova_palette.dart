import 'package:material_ui/material_ui.dart';

import '../tokens/finova_colors.dart';

/// Colores semánticos de FINOVA expuestos vía [ThemeExtension].
@immutable
class FinovaPalette extends ThemeExtension<FinovaPalette> {
  const FinovaPalette({
    required this.background,
    required this.surface,
    required this.card,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.onAccent,
    required this.positive,
    required this.negative,
    required this.warning,
  });

  final Color background;
  final Color surface;
  final Color card;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color onAccent;
  final Color positive;
  final Color negative;
  final Color warning;

  static const dark = FinovaPalette(
    background: FinovaColors.darkBackground,
    surface: FinovaColors.darkSurface,
    card: FinovaColors.darkCard,
    border: FinovaColors.darkBorder,
    textPrimary: FinovaColors.darkTextPrimary,
    textSecondary: FinovaColors.darkTextSecondary,
    accent: FinovaColors.darkAccent,
    onAccent: FinovaColors.darkBackground,
    positive: FinovaColors.positive,
    negative: FinovaColors.negative,
    warning: FinovaColors.warning,
  );

  static const light = FinovaPalette(
    background: FinovaColors.lightBackground,
    surface: FinovaColors.lightSurface,
    card: FinovaColors.lightCard,
    border: FinovaColors.lightBorder,
    textPrimary: FinovaColors.lightTextPrimary,
    textSecondary: FinovaColors.lightTextSecondary,
    accent: FinovaColors.lightAccent,
    onAccent: FinovaColors.lightSurface,
    positive: FinovaColors.positiveOnLight,
    negative: FinovaColors.negativeOnLight,
    warning: FinovaColors.warningOnLight,
  );

  @override
  FinovaPalette copyWith({
    Color? background,
    Color? surface,
    Color? card,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? onAccent,
    Color? positive,
    Color? negative,
    Color? warning,
  }) {
    return FinovaPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      positive: positive ?? this.positive,
      negative: negative ?? this.negative,
      warning: warning ?? this.warning,
    );
  }

  @override
  FinovaPalette lerp(FinovaPalette? other, double t) {
    if (other == null) return this;
    return FinovaPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      positive: Color.lerp(positive, other.positive, t)!,
      negative: Color.lerp(negative, other.negative, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

extension FinovaThemeContext on BuildContext {
  FinovaPalette get palette => Theme.of(this).extension<FinovaPalette>()!;
  TextTheme get text => Theme.of(this).textTheme;
}
