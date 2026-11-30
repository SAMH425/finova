import 'package:flutter/painting.dart';

/// Paleta base de FINOVA. Único lugar del código con valores hexadecimales.
/// Los componentes nunca usan estos valores directamente: leen [FinovaPalette]
/// desde el tema (`context.palette`).
abstract final class FinovaColors {
  // Dark
  static const darkBackground = Color(0xFF0B0D12);
  static const darkSurface = Color(0xFF131722);
  static const darkCard = Color(0xFF191F2B);
  static const darkBorder = Color(0xFF272E3A);
  static const darkTextPrimary = Color(0xFFF4F5F8);
  static const darkTextSecondary = Color(0xFF929AAA);
  static const darkAccent = Color(0xFF8B7CFF);

  // Light
  static const lightBackground = Color(0xFFF6F7FB);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightBorder = Color(0xFFE3E6EE);
  static const lightTextPrimary = Color(0xFF171A23);
  static const lightTextSecondary = Color(0xFF747D8C);
  static const lightAccent = Color(0xFF7161E8);

  // Semánticos (compartidos)
  static const positive = Color(0xFF35C991);
  static const negative = Color(0xFFF16C76);
  static const warning = Color(0xFFE8B85D);

  // Variantes con más contraste para fondo claro (AA sobre blanco)
  static const positiveOnLight = Color(0xFF1E9A6B);
  static const negativeOnLight = Color(0xFFD2414D);
  static const warningOnLight = Color(0xFFA87A1E);
}
