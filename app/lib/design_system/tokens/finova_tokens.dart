import 'package:flutter/widgets.dart';

/// Escala de espaciado (múltiplos de 4).
abstract final class FinovaSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Margen lateral estándar de pantalla.
  static const EdgeInsets screen = EdgeInsets.symmetric(horizontal: md);
}

abstract final class FinovaRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

/// Duraciones cortas: las animaciones nunca deben frenar la navegación.
abstract final class FinovaMotion {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve curve = Curves.easeOutCubic;
}
