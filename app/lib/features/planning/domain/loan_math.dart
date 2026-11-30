import 'dart:math' as math;

/// Matemática de créditos para Colombia. Ver docs/ARCHITECTURE.md §7.
///
/// - Las tasas se reciben como fracción (0.25 = 25 %).
/// - Los importes son enteros en centavos; cada periodo se redondea al centavo y la última
///   cuota absorbe la diferencia, de modo que el saldo termina exactamente en 0.
/// - Las potencias fraccionarias requieren `double` solo para la tasa; el dinero nunca.
abstract final class Rates {
  /// E.A. → tasa periódica con [periodsPerYear] periodos: (1 + EA)^(1/n) − 1.
  static double eaToPeriodic(double ea, {int periodsPerYear = 12}) => math.pow(1 + ea, 1 / periodsPerYear) - 1;

  /// Tasa periódica → E.A.
  static double periodicToEa(double i, {int periodsPerYear = 12}) => math.pow(1 + i, periodsPerYear) - 1;

  /// Nominal anual capitalizable n veces (p. ej. N.M.V. con n = 12) → E.A.
  static double nominalToEa(double nominal, {int periodsPerYear = 12}) =>
      math.pow(1 + nominal / periodsPerYear, periodsPerYear) - 1;

  /// E.A. → nominal anual capitalizable n veces.
  static double eaToNominal(double ea, {int periodsPerYear = 12}) =>
      eaToPeriodic(ea, periodsPerYear: periodsPerYear) * periodsPerYear;
}

enum AmortizationSystem {
  french('Cuota fija (francés)'),
  german('Abono a capital fijo (alemán)');

  const AmortizationSystem(this.label);
  final String label;
}

enum ExtraMode {
  reduceTerm('Reducir plazo'),
  reducePayment('Reducir cuota');

  const ExtraMode(this.label);
  final String label;
}

class ExtraPayment {
  const ExtraPayment({required this.period, required this.amountMinor, this.mode = ExtraMode.reduceTerm});

  /// Se aplica después de pagar la cuota de este periodo (1-based).
  final int period;
  final int amountMinor;
  final ExtraMode mode;
}

class AmortizationRow {
  const AmortizationRow({
    required this.period,
    required this.paymentMinor,
    required this.interestMinor,
    required this.principalMinor,
    required this.extraMinor,
    required this.balanceMinor,
  });

  final int period;
  final int paymentMinor;
  final int interestMinor;
  final int principalMinor;
  final int extraMinor;
  final int balanceMinor;
}

class AmortizationResult {
  const AmortizationResult(this.rows, this.firstPaymentMinor);
  final List<AmortizationRow> rows;
  final int firstPaymentMinor;

  int get months => rows.length;
  int get totalInterestMinor => rows.fold(0, (a, r) => a + r.interestMinor);
  int get totalPaidMinor => rows.fold(0, (a, r) => a + r.paymentMinor + r.extraMinor);
}

/// Cuota fija del sistema francés: C = P·i / (1 − (1+i)^−n); si i = 0, C = P/n.
int frenchPayment(int principalMinor, double monthlyRate, int months) {
  if (months <= 0) throw ArgumentError('El plazo debe ser mayor que cero');
  if (monthlyRate == 0) return (principalMinor / months).ceil();
  return (principalMinor * monthlyRate / (1 - math.pow(1 + monthlyRate, -months))).round();
}

/// Meses necesarios para pagar [balance] con cuota fija [payment]: n = −ln(1 − S·i/C) / ln(1+i).
int monthsToPayOff(int balanceMinor, double monthlyRate, int paymentMinor) {
  if (monthlyRate == 0) return (balanceMinor / paymentMinor).ceil();
  final x = 1 - balanceMinor * monthlyRate / paymentMinor;
  if (x <= 0) throw ArgumentError('La cuota no alcanza a cubrir los intereses');
  return (-math.log(x) / math.log(1 + monthlyRate)).ceil();
}

AmortizationResult amortize({
  required int principalMinor,
  required double rateEa,
  required int months,
  AmortizationSystem system = AmortizationSystem.french,
  List<ExtraPayment> extras = const [],
}) {
  if (principalMinor <= 0) throw ArgumentError('El capital debe ser mayor que cero');
  if (months <= 0 || months > 600) throw ArgumentError('Plazo entre 1 y 600 meses');
  if (rateEa < 0 || rateEa > 10) throw ArgumentError('Tasa E.A. no válida');

  final i = Rates.eaToPeriodic(rateEa);
  final extrasByPeriod = <int, ExtraPayment>{for (final e in extras) e.period: e};
  var balance = principalMinor;
  var remaining = months; // periodos restantes del plan vigente
  var payment = frenchPayment(principalMinor, i, months);
  var fixedPrincipal = (principalMinor / months).round();
  final first = system == AmortizationSystem.french ? payment : fixedPrincipal + (principalMinor * i).round();
  final rows = <AmortizationRow>[];

  for (var period = 1; balance > 0 && period <= 1200; period++) {
    final interest = (balance * i).round();
    var principal = system == AmortizationSystem.french ? payment - interest : fixedPrincipal;
    if (principal <= 0 && system == AmortizationSystem.french) {
      throw StateError('La cuota no cubre los intereses');
    }
    if (principal >= balance || remaining <= 1) principal = balance; // última cuota: cierra exacto
    balance -= principal;
    remaining--;

    var extra = 0;
    final e = extrasByPeriod[period];
    if (e != null && balance > 0) {
      extra = math.min(e.amountMinor, balance);
      balance -= extra;
      if (balance > 0) {
        if (e.mode == ExtraMode.reducePayment) {
          payment = frenchPayment(balance, i, remaining);
          fixedPrincipal = (balance / remaining).round();
        } else {
          // Mantener cuota (francés) o abono (alemán): el plazo se acorta solo.
          remaining = system == AmortizationSystem.french
              ? monthsToPayOff(balance, i, payment)
              : (balance / fixedPrincipal).ceil();
        }
      }
    }
    rows.add(
      AmortizationRow(
        period: period,
        paymentMinor: principal + interest,
        interestMinor: interest,
        principalMinor: principal,
        extraMinor: extra,
        balanceMinor: balance,
      ),
    );
  }
  return AmortizationResult(rows, first);
}

/// Divide un pago real entre intereses del mes y abono a capital.
(int interest, int principal) splitPayment({
  required int outstandingMinor,
  required double rateEa,
  required int amountMinor,
}) {
  final interest = math.min((outstandingMinor * Rates.eaToPeriodic(rateEa)).round(), amountMinor);
  final principal = math.min(amountMinor - interest, outstandingMinor);
  return (interest, principal);
}
