import 'package:decimal/decimal.dart';

import '../../../core/money/money.dart';

enum AssetType {
  stock('Acciones'),
  etf('ETF'),
  fund('Fondo'),
  crypto('Criptomoneda'),
  deposit('Depósito / CDT'),
  other('Otro activo');

  const AssetType(this.label);
  final String label;
}

class Asset {
  const Asset({
    required this.id,
    required this.name,
    required this.type,
    required this.quantity,
    required this.invested,
    required this.currentValue,
    required this.valuedAt,
    required this.estimated,
    this.symbol,
  });

  final String id;
  final String name;
  final AssetType type;
  final String? symbol;
  final Decimal quantity;
  final Money invested;

  /// Último valor registrado (o el capital invertido si nunca se ha valorado).
  final Money currentValue;
  final DateTime? valuedAt;

  /// true si el último valor es una estimación del usuario y no un dato real (spec §15).
  final bool estimated;

  Money get gain => currentValue - invested;

  /// Rentabilidad simple sobre el capital invertido (null si no hay capital).
  double? get returnRate => invested.minor == 0 ? null : gain.minor / invested.minor;
}

class AssetDraft {
  const AssetDraft({required this.name, required this.type, required this.invested, this.quantity, this.symbol});
  final String name;
  final AssetType type;
  final String? symbol;
  final Decimal? quantity;
  final Money invested;
}

/// Patrimonio neto = activos − pasivos (spec §15), en la moneda principal.
class WealthSummary {
  const WealthSummary({
    required this.accounts,
    required this.investments,
    required this.receivables,
    required this.liabilities,
    required this.hasEstimates,
    required this.excludedCurrencies,
  });

  /// Suma de saldos de cuentas (las tarjetas ya restan su deuda).
  final Money accounts;
  final Money investments;

  /// Dinero que te deben.
  final Money receivables;

  /// Créditos y préstamos pendientes (excluye tarjetas, que ya están en cuentas).
  final Money liabilities;
  final bool hasEstimates;
  final Set<String> excludedCurrencies;

  Money get netWorth => accounts + investments + receivables - liabilities;
}
