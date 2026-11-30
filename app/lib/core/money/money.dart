import 'package:decimal/decimal.dart';
import 'package:decimal/intl.dart';
import 'package:intl/intl.dart';

/// Importe monetario exacto. Nunca usa `double`.
class Money implements Comparable<Money> {
  const Money(this.amount, this.currency);

  factory Money.zero([String currency = 'COP']) => Money(Decimal.zero, currency);

  /// Construye desde el valor NUMERIC que devuelve PostgREST (string o num).
  factory Money.fromDb(Object value, String currency) => Money(Decimal.parse(value.toString()), currency);

  /// Construye desde unidades menores almacenadas (escala fija 2: centavos).
  factory Money.fromMinor(int minor, String currency) =>
      Money((Decimal.fromInt(minor) / Decimal.fromInt(100)).toDecimal(), currency);

  final Decimal amount;
  final String currency;

  /// Unidades menores (centavos) para almacenar como entero exacto. Redondeo half-up a 2 decimales.
  int get minor => (amount.round(scale: 2) * Decimal.fromInt(100)).toBigInt().toInt();

  bool get isNegative => amount < Decimal.zero;
  bool get isZero => amount == Decimal.zero;

  Money operator +(Money other) {
    _assertSameCurrency(other);
    return Money(amount + other.amount, currency);
  }

  Money operator -(Money other) {
    _assertSameCurrency(other);
    return Money(amount - other.amount, currency);
  }

  Money operator -() => Money(-amount, currency);

  void _assertSameCurrency(Money other) {
    if (other.currency != currency) {
      throw ArgumentError('No se pueden operar monedas distintas: $currency y ${other.currency}');
    }
  }

  /// Valor para enviar a la BD (string exacto, sin pérdida).
  String toDb() => amount.toString();

  @override
  int compareTo(Money other) {
    _assertSameCurrency(other);
    return amount.compareTo(other.amount);
  }

  @override
  bool operator ==(Object other) => other is Money && other.amount == amount && other.currency == currency;

  @override
  int get hashCode => Object.hash(amount, currency);

  @override
  String toString() => MoneyFormatter.format(this);
}

/// Formato y parseo de importes para la región es-CO.
abstract final class MoneyFormatter {
  static const _decimalsByCurrency = {'COP': 0, 'USD': 2, 'EUR': 2};

  static int decimalsFor(String currency) => _decimalsByCurrency[currency] ?? 2;

  /// `$ 1.234.567` para COP; `US$ 1.234,50` para USD.
  static String format(Money money, {bool showSign = false, bool compact = false}) {
    final digits = decimalsFor(money.currency);
    final symbol = switch (money.currency) {
      'COP' => r'$',
      'USD' => r'US$',
      'EUR' => '€',
      _ => money.currency,
    };
    final abs = money.amount.abs();
    final String body;
    if (compact) {
      body = NumberFormat.compact(locale: 'es_CO').format(abs.toDouble());
    } else {
      final f = NumberFormat.decimalPatternDigits(locale: 'es_CO', decimalDigits: digits);
      // Redondeo exacto con Decimal antes de formatear (half-up para presentación).
      final rounded = abs.round(scale: digits);
      body = DecimalFormatter(f).format(rounded);
    }
    final sign = money.isNegative ? '−' : (showSign && !money.isZero ? '+' : '');
    return '$sign$symbol $body';
  }

  /// Parsea lo que escribe el usuario en es-CO: "1.234.567", "1234567", "1.234,50", "$ 300.000".
  /// Devuelve `null` si el texto no es un importe válido.
  static Decimal? parse(String input) {
    var s = input.trim().replaceAll(RegExp(r'[\s$€]|US|COP'), '');
    if (s.isEmpty) return null;
    final negative = s.startsWith('-') || s.startsWith('−');
    if (negative) s = s.substring(1);
    if (!RegExp(r'^[0-9.,]+$').hasMatch(s)) return null;

    final lastComma = s.lastIndexOf(',');
    String normalized;
    if (lastComma >= 0) {
      // La coma es el separador decimal en es-CO.
      final intPart = s.substring(0, lastComma).replaceAll('.', '');
      final decPart = s.substring(lastComma + 1);
      if (decPart.contains('.') || decPart.isEmpty || intPart.contains(',')) return null;
      normalized = '${intPart.isEmpty ? '0' : intPart}.$decPart';
    } else {
      // Solo puntos: deben ser separadores de miles bien formados.
      if (s.contains('.') && !RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) return null;
      normalized = s.replaceAll('.', '');
    }
    final value = Decimal.tryParse(normalized);
    if (value == null) return null;
    return negative ? -value : value;
  }
}
