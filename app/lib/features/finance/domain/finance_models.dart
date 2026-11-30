import '../../../core/money/money.dart';

enum AccountType {
  cash('Efectivo'),
  bank('Cuenta bancaria'),
  savings('Cuenta de ahorros'),
  checking('Cuenta corriente'),
  creditCard('Tarjeta de crédito'),
  digitalWallet('Billetera digital'),
  investment('Cuenta de inversión'),
  other('Otra');

  const AccountType(this.label);
  final String label;

  String get db => switch (this) {
    creditCard => 'credit_card',
    digitalWallet => 'digital_wallet',
    _ => name,
  };

  static AccountType fromDb(String v) => values.firstWhere((t) => t.db == v);

  /// Cuentas cuyo saldo positivo cuenta como "dinero disponible".
  bool get isLiquid => const {cash, bank, savings, checking, digitalWallet}.contains(this);
}

enum TxType {
  expense('Gasto'),
  income('Ingreso'),
  transfer('Transferencia'),
  refund('Reembolso'),
  adjustment('Ajuste'),
  debtPayment('Pago de deuda');

  const TxType(this.label);
  final String label;

  String get db => this == debtPayment ? 'debt_payment' : name;
  static TxType fromDb(String v) => values.firstWhere((t) => t.db == v);

  /// Tipo de categoría que admite (null = no lleva categoría).
  CategoryKind? get categoryKind => switch (this) {
    income => CategoryKind.income,
    expense || refund || debtPayment => CategoryKind.expense,
    transfer || adjustment => null,
  };
}

enum CategoryKind { income, expense }

class Category {
  const Category({required this.id, required this.kind, required this.name, required this.icon, this.isSystem = false});
  final String id;
  final CategoryKind kind;
  final String name;
  final String icon;
  final bool isSystem;
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.openingBalance,
    required this.balance,
    this.institution,
    this.color,
    this.creditLimit,
    this.statementDay,
    this.paymentDueDay,
    this.archived = false,
  });

  final String id;
  final String name;
  final String? institution;
  final AccountType type;
  final String currency;
  final Money openingBalance;

  /// Saldo derivado de los movimientos (negativo = deuda, p. ej. tarjeta usada).
  final Money balance;
  final int? color;
  final Money? creditLimit;
  final int? statementDay;
  final int? paymentDueDay;
  final bool archived;

  bool get isCreditCard => type == AccountType.creditCard;

  /// Cupo disponible de tarjeta = cupo + saldo (el saldo usado es negativo). Nunca suma a dinero disponible.
  Money? get availableCredit => creditLimit == null ? null : creditLimit! + balance;

  /// Deuda de la tarjeta como importe positivo.
  Money get usedCredit => balance.isNegative ? -balance : Money.zero(currency);
}

class FinTransaction {
  const FinTransaction({
    required this.id,
    required this.type,
    required this.accountId,
    required this.accountName,
    required this.amount,
    required this.occurredAt,
    required this.description,
    this.destinationAccountId,
    this.destinationAccountName,
    this.destinationAmount,
    this.categoryId,
    this.categoryName,
    this.categoryIcon,
  });

  final String id;
  final TxType type;
  final String accountId;
  final String accountName;
  final String? destinationAccountId;
  final String? destinationAccountName;
  final Money amount;
  final Money? destinationAmount;
  final String? categoryId;
  final String? categoryName;
  final String? categoryIcon;
  final String description;
  final DateTime occurredAt;

  /// Efecto con signo para mostrar en listas (transferencias se muestran neutras).
  Money get signedAmount => switch (type) {
    TxType.income || TxType.refund => amount,
    TxType.adjustment => amount,
    TxType.transfer => amount,
    _ => -amount,
  };

  String get title => description.isNotEmpty
      ? description
      : type == TxType.transfer
      ? '$accountName → ${destinationAccountName ?? ''}'
      : categoryName ?? type.label;
}

/// Datos para crear o editar un movimiento.
class TransactionDraft {
  const TransactionDraft({
    required this.type,
    required this.accountId,
    required this.amount,
    required this.occurredAt,
    this.destinationAccountId,
    this.destinationAmount,
    this.categoryId,
    this.description = '',
  });

  final TxType type;
  final String accountId;
  final String? destinationAccountId;
  final Money amount;
  final Money? destinationAmount;
  final String? categoryId;
  final String description;
  final DateTime occurredAt;

  factory TransactionDraft.from(FinTransaction t, {DateTime? occurredAt}) => TransactionDraft(
    type: t.type,
    accountId: t.accountId,
    destinationAccountId: t.destinationAccountId,
    amount: t.amount,
    destinationAmount: t.destinationAmount,
    categoryId: t.categoryId,
    description: t.description,
    occurredAt: occurredAt ?? t.occurredAt,
  );
}

class AccountDraft {
  const AccountDraft({
    required this.name,
    required this.type,
    required this.currency,
    required this.openingBalance,
    this.institution,
    this.color,
    this.creditLimit,
    this.statementDay,
    this.paymentDueDay,
  });

  final String name;
  final AccountType type;
  final String currency;
  final Money openingBalance;
  final String? institution;
  final int? color;
  final Money? creditLimit;
  final int? statementDay;
  final int? paymentDueDay;
}

/// Resumen del mes en la moneda principal.
class MonthSummary {
  const MonthSummary({
    required this.income,
    required this.expenses,
    required this.netWorth,
    required this.available,
    required this.topCategories,
    required this.excludedCurrencies,
  });

  final Money income;
  final Money expenses;
  final Money netWorth;
  final Money available;
  final List<(String name, String icon, Money amount)> topCategories;

  /// Monedas de cuentas que no se suman (no hay conversión todavía). Se avisa al usuario.
  final Set<String> excludedCurrencies;

  Money get balance => income - expenses;
}
