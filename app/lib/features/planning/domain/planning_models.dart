import '../../../core/money/money.dart';
import 'loan_math.dart';

enum ReminderKind {
  payment('Pago de servicio', 'bolt'),
  installment('Cuota', 'credit'),
  card('Tarjeta', 'credit'),
  subscription('Suscripción', 'repeat'),
  transfer('Transferencia', 'swap'),
  collection('Cobro', 'store'),
  event('Evento', 'event'),
  task('Tarea', 'task'),
  personal('Recordatorio personal', 'note'),
  goal('Objetivo', 'flag');

  const ReminderKind(this.label, this.icon);
  final String label;
  final String icon;

  /// Tipos que implican salida de dinero y permiten registrar el gasto al completarlos.
  bool get isPayment => const {payment, installment, card, subscription, transfer}.contains(this);
}

enum Repeat {
  none('No se repite'),
  daily('Cada día'),
  weekly('Cada semana'),
  monthly('Cada mes'),
  yearly('Cada año');

  const Repeat(this.label);
  final String label;
}

enum Priority { low, normal, high }

/// Avisos previos en minutos (spec §11): mismo día, 1 día, 3 días, 1 semana.
const notifyOptions = <int, String>{
  0: 'El mismo día',
  1440: '1 día antes',
  4320: '3 días antes',
  10080: '1 semana antes',
};

/// Siguiente ocurrencia. Los meses respetan el día original y lo ajustan al último día
/// cuando el mes es más corto (31 → 30, 28/29), sin "derivar" hacia días menores.
DateTime nextOccurrence(DateTime anchor, DateTime current, Repeat repeat, int interval) {
  switch (repeat) {
    case Repeat.none:
      return current;
    case Repeat.daily:
      return DateTime(current.year, current.month, current.day + interval, current.hour, current.minute);
    case Repeat.weekly:
      return DateTime(current.year, current.month, current.day + 7 * interval, current.hour, current.minute);
    case Repeat.monthly:
    case Repeat.yearly:
      final months = repeat == Repeat.monthly ? interval : 12 * interval;
      final y = current.year + (current.month - 1 + months) ~/ 12;
      final m = (current.month - 1 + months) % 12 + 1;
      final lastDay = DateTime(y, m + 1, 0).day;
      final d = anchor.day > lastDay ? lastDay : anchor.day;
      return DateTime(y, m, d, current.hour, current.minute);
  }
}

/// Ocurrencias dentro de [from, to) a partir de la próxima pendiente.
List<DateTime> occurrencesBetween(
  DateTime due,
  Repeat repeat,
  int interval,
  DateTime from,
  DateTime to, {
  int max = 400,
}) {
  final out = <DateTime>[];
  var t = due;
  for (var i = 0; i < max && t.isBefore(to); i++) {
    if (!t.isBefore(from)) out.add(t);
    if (repeat == Repeat.none) break;
    t = nextOccurrence(due, t, repeat, interval);
  }
  return out;
}

class Reminder {
  const Reminder({
    required this.id,
    required this.title,
    required this.kind,
    required this.dueAt,
    required this.allDay,
    required this.repeat,
    required this.repeatInterval,
    required this.notifyOffsets,
    required this.priority,
    required this.done,
    this.description = '',
    this.amount,
    this.accountId,
    this.categoryId,
  });

  final String id;
  final String title;
  final String description;
  final ReminderKind kind;
  final Money? amount;
  final String? accountId;
  final String? categoryId;
  final DateTime dueAt;
  final bool allDay;
  final Repeat repeat;
  final int repeatInterval;
  final List<int> notifyOffsets;
  final Priority priority;
  final bool done;

  /// Importe mensual equivalente (para el total de suscripciones).
  Money? get monthlyEquivalent {
    final a = amount;
    if (a == null) return null;
    final factor = switch (repeat) {
      Repeat.monthly => 1 / repeatInterval,
      Repeat.yearly => 1 / (12 * repeatInterval),
      Repeat.weekly => 52 / 12 / repeatInterval,
      Repeat.daily => 365 / 12 / repeatInterval,
      Repeat.none => 0.0,
    };
    return Money.fromMinor((a.minor * factor).round(), a.currency);
  }
}

class ReminderDraft {
  const ReminderDraft({
    required this.title,
    required this.kind,
    required this.dueAt,
    this.allDay = true,
    this.repeat = Repeat.none,
    this.repeatInterval = 1,
    this.notifyOffsets = const [1440],
    this.priority = Priority.normal,
    this.description = '',
    this.amount,
    this.accountId,
    this.categoryId,
  });

  final String title;
  final String description;
  final ReminderKind kind;
  final Money? amount;
  final String? accountId;
  final String? categoryId;
  final DateTime dueAt;
  final bool allDay;
  final Repeat repeat;
  final int repeatInterval;
  final List<int> notifyOffsets;
  final Priority priority;
}

enum DebtKind {
  personalLoan('Préstamo personal'),
  bankLoan('Crédito bancario'),
  vehicle('Crédito vehicular'),
  mortgage('Crédito hipotecario'),
  creditCard('Tarjeta de crédito'),
  lentToOther('Dinero que presté'),
  borrowedFromOther('Dinero que me prestaron');

  const DebtKind(this.label);
  final String label;

  bool get owedToMe => this == lentToOther;
}

class Debt {
  const Debt({
    required this.id,
    required this.name,
    required this.kind,
    required this.principal,
    required this.paidPrincipal,
    required this.paidInterest,
    required this.rateEa,
    required this.startDate,
    this.termMonths,
    this.system = AmortizationSystem.french,
    this.counterparty,
    this.accountId,
  });

  final String id;
  final String name;
  final DebtKind kind;
  final String? counterparty;
  final Money principal;
  final Money paidPrincipal;
  final Money paidInterest;
  final double rateEa;
  final int? termMonths;
  final AmortizationSystem system;
  final DateTime startDate;
  final String? accountId;

  Money get outstanding => principal - paidPrincipal;
  bool get settled => outstanding.minor <= 0;
  double get progress => principal.minor == 0 ? 0 : (paidPrincipal.minor / principal.minor).clamp(0, 1).toDouble();

  /// Cuota del plan original (si tiene plazo).
  Money? get plannedPayment {
    final n = termMonths;
    if (n == null) return null;
    final r = amortize(principalMinor: principal.minor, rateEa: rateEa, months: n, system: system);
    return Money.fromMinor(r.firstPaymentMinor, principal.currency);
  }
}

class DebtPayment {
  const DebtPayment({
    required this.id,
    required this.paidAt,
    required this.amount,
    required this.principal,
    required this.interest,
    required this.extra,
  });

  final String id;
  final DateTime paidAt;
  final Money amount;
  final Money principal;
  final Money interest;
  final bool extra;
}

class DebtDraft {
  const DebtDraft({
    required this.name,
    required this.kind,
    required this.principal,
    required this.startDate,
    this.rateEa = 0,
    this.termMonths,
    this.system = AmortizationSystem.french,
    this.counterparty,
    this.accountId,
  });

  final String name;
  final DebtKind kind;
  final String? counterparty;
  final Money principal;
  final double rateEa;
  final int? termMonths;
  final AmortizationSystem system;
  final DateTime startDate;
  final String? accountId;
}

class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.icon,
    required this.target,
    required this.saved,
    required this.monthlyPace,
    this.targetDate,
  });

  final String id;
  final String name;
  final String icon;
  final Money target;
  final Money saved;

  /// Ahorro mensual promedio de los últimos 90 días.
  final Money monthlyPace;
  final DateTime? targetDate;

  Money get remaining => target - saved;
  bool get completed => saved.minor >= target.minor;
  double get progress => (saved.minor / target.minor).clamp(0, 1).toDouble();

  /// Meses estimados al ritmo actual (null si no hay ritmo).
  int? get monthsToGoal {
    if (completed) return 0;
    if (monthlyPace.minor <= 0) return null;
    return (remaining.minor / monthlyPace.minor).ceil();
  }

  /// Ahorro mensual necesario para llegar a la fecha objetivo.
  Money? requiredMonthly(DateTime now) {
    final d = targetDate;
    if (d == null || completed) return null;
    final months = (d.year - now.year) * 12 + d.month - now.month;
    if (months <= 0) return remaining;
    return Money.fromMinor((remaining.minor / months).ceil(), target.currency);
  }
}
