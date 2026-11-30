import 'package:material_ui/material_ui.dart';

import '../tokens/finova_tokens.dart';
import 'finova_palette.dart';

/// Construye los temas claro y oscuro a partir de [FinovaPalette].
abstract final class FinovaTheme {
  static ThemeData dark() => _build(FinovaPalette.dark, Brightness.dark);
  static ThemeData light() => _build(FinovaPalette.light, Brightness.light);

  static TextTheme _textTheme(FinovaPalette p) {
    // Tipografía del sistema (SF Pro / Roboto): respeta el escalado de texto del SO.
    TextStyle s(double size, FontWeight w, {Color? color, double? height, double ls = 0}) => TextStyle(
          fontSize: size,
          fontWeight: w,
          color: color ?? p.textPrimary,
          height: height,
          letterSpacing: ls,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    return TextTheme(
      displayLarge: s(40, FontWeight.w700, height: 1.1, ls: -0.8),
      displayMedium: s(32, FontWeight.w700, height: 1.15, ls: -0.6),
      headlineMedium: s(24, FontWeight.w600, height: 1.2, ls: -0.3),
      titleLarge: s(20, FontWeight.w600, height: 1.25),
      titleMedium: s(16, FontWeight.w600, height: 1.3),
      bodyLarge: s(16, FontWeight.w400, height: 1.45),
      bodyMedium: s(14, FontWeight.w400, height: 1.45),
      bodySmall: s(12, FontWeight.w400, color: p.textSecondary, height: 1.4),
      labelLarge: s(15, FontWeight.w600),
      labelMedium: s(13, FontWeight.w500, color: p.textSecondary),
      labelSmall: s(11, FontWeight.w500, color: p.textSecondary, ls: 0.3),
    );
  }

  static ThemeData _build(FinovaPalette p, Brightness b) {
    final scheme = ColorScheme(
      brightness: b,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.accent,
      onSecondary: p.onAccent,
      error: p.negative,
      onError: p.onAccent,
      surface: p.surface,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      outline: p.border,
      outlineVariant: p.border,
      surfaceContainerLowest: p.background,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.card,
      surfaceContainerHigh: p.card,
    );
    final text = _textTheme(p);
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(FinovaRadius.md),
      borderSide: BorderSide(color: p.border),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.background,
      textTheme: text,
      extensions: [p],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: FinovaSpacing.md, vertical: FinovaSpacing.md),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(borderSide: BorderSide(color: p.accent, width: 1.5)),
        errorBorder: inputBorder.copyWith(borderSide: BorderSide(color: p.negative)),
        focusedErrorBorder: inputBorder.copyWith(borderSide: BorderSide(color: p.negative, width: 1.5)),
        labelStyle: text.bodyMedium?.copyWith(color: p.textSecondary),
        hintStyle: text.bodyMedium?.copyWith(color: p.textSecondary),
        errorStyle: text.bodySmall?.copyWith(color: p.negative),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          minimumSize: const Size.fromHeight(52),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FinovaRadius.md)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: p.border),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FinovaRadius.md)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: p.accent, textStyle: text.labelLarge),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.accent.withValues(alpha: 0.16),
        surfaceTintColor: Colors.transparent,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => text.labelSmall?.copyWith(
            color: s.contains(WidgetState.selected) ? p.textPrimary : p.textSecondary,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.accent : p.textSecondary),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.textSecondary,
        textColor: p.textPrimary,
        contentPadding: const EdgeInsets.symmetric(horizontal: FinovaSpacing.md),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.card,
        contentTextStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FinovaRadius.md)),
      ),
    );
  }
}
