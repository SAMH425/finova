import 'dart:math' as math;

import 'package:finova/features/planning/domain/loan_math.dart';
import 'package:finova/features/planning/domain/planning_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('tasas (Colombia)', () {
    test('E.A. ↔ mensual sin confundir nominal con efectiva', () {
      final i = Rates.eaToPeriodic(0.25);
      expect(i, closeTo(0.018769, 1e-6)); // 1.25^(1/12) − 1
      expect(Rates.periodicToEa(i), closeTo(0.25, 1e-12));
      expect(i * 12, isNot(closeTo(0.25, 1e-3)), reason: 'la nominal (≈22,5 %) no es la E.A.');
      expect(Rates.eaToNominal(0.25), closeTo(0.225231, 1e-6));
    });

    test('N.M.V. 24 % → E.A. 26,82 %', () {
      expect(Rates.nominalToEa(0.24), closeTo(0.268242, 1e-6));
    });
  });

  group('sistema francés', () {
    test('cuota de referencia: 10.000.000 a 12 meses, 24 % E.A.', () {
      final i = Rates.eaToPeriodic(0.24);
      final expected = 10000000 * 100 * i / (1 - math.pow(1 + i, -12));
      final r = amortize(principalMinor: 1000000000, rateEa: 0.24, months: 12);
      expect(r.firstPaymentMinor, expected.round());
      expect(r.months, 12);
      expect(r.rows.last.balanceMinor, 0);
      // Capital pagado = préstamo exacto; total = capital + intereses.
      expect(r.rows.fold<int>(0, (a, x) => a + x.principalMinor), 1000000000);
      expect(r.totalPaidMinor, 1000000000 + r.totalInterestMinor);
      // Todas las cuotas iguales salvo la última (ajuste de redondeo de centavos).
      expect(r.rows.take(11).map((x) => x.paymentMinor).toSet(), {r.firstPaymentMinor});
      expect((r.rows.last.paymentMinor - r.firstPaymentMinor).abs(), lessThan(100));
    });

    test('tasa 0: cuotas iguales sin intereses', () {
      final r = amortize(principalMinor: 120000, rateEa: 0, months: 12);
      expect(r.totalInterestMinor, 0);
      expect(r.rows.every((x) => x.paymentMinor == 10000), isTrue);
    });

    test('abono extraordinario: reducir plazo acorta y ahorra intereses', () {
      final base = amortize(principalMinor: 2000000000, rateEa: 0.18, months: 60);
      final reduced = amortize(
        principalMinor: 2000000000,
        rateEa: 0.18,
        months: 60,
        extras: const [ExtraPayment(period: 12, amountMinor: 500000000)],
      );
      expect(reduced.months, lessThan(60));
      expect(reduced.totalInterestMinor, lessThan(base.totalInterestMinor));
      expect(reduced.rows[20].paymentMinor, base.firstPaymentMinor, reason: 'la cuota se mantiene');
      expect(reduced.rows.last.balanceMinor, 0);
    });

    test('abono extraordinario: reducir cuota mantiene el plazo', () {
      final reduced = amortize(
        principalMinor: 2000000000,
        rateEa: 0.18,
        months: 60,
        extras: const [ExtraPayment(period: 12, amountMinor: 500000000, mode: ExtraMode.reducePayment)],
      );
      expect(reduced.months, 60);
      expect(reduced.rows[20].paymentMinor, lessThan(reduced.firstPaymentMinor));
      expect(reduced.rows.last.balanceMinor, 0);
    });

    test('abono que liquida la deuda termina en ese periodo', () {
      final r = amortize(
        principalMinor: 100000,
        rateEa: 0.1,
        months: 10,
        extras: const [ExtraPayment(period: 2, amountMinor: 999999999)],
      );
      expect(r.months, 2);
      expect(r.rows.last.balanceMinor, 0);
    });
  });

  test('sistema alemán: abono a capital fijo y cuota decreciente', () {
    final r = amortize(principalMinor: 1200000, rateEa: 0.2, months: 12, system: AmortizationSystem.german);
    expect(r.rows.take(11).every((x) => x.principalMinor == 100000), isTrue);
    expect(r.rows.first.paymentMinor, greaterThan(r.rows.last.paymentMinor));
    expect(r.rows.last.balanceMinor, 0);
  });

  test('meses para pagar con cuota fija', () {
    final i = Rates.eaToPeriodic(0.24);
    final c = frenchPayment(1000000, i, 24);
    expect(monthsToPayOff(1000000, i, c), 24);
    expect(() => monthsToPayOff(1000000, i, 1), throwsArgumentError);
  });

  test('dividir un pago real en interés y capital', () {
    final (interest, principal) = splitPayment(outstandingMinor: 10000000, rateEa: 0.24, amountMinor: 500000);
    expect(interest, (10000000 * Rates.eaToPeriodic(0.24)).round());
    expect(interest + principal, 500000);
    final (i2, p2) = splitPayment(outstandingMinor: 10000000, rateEa: 0.24, amountMinor: 1000);
    expect((i2, p2), (1000, 0), reason: 'si no alcanza, todo es interés');
    final (_, p3) = splitPayment(outstandingMinor: 5000, rateEa: 0, amountMinor: 9000);
    expect(p3, 5000, reason: 'nunca abona más que el saldo');
  });

  group('recurrencias', () {
    test('mensual el 31 se ajusta a fin de mes sin derivar', () {
      final anchor = DateTime(2026, 1, 31, 9);
      var t = anchor;
      final seen = <DateTime>[];
      for (var i = 0; i < 4; i++) {
        t = nextOccurrence(anchor, t, Repeat.monthly, 1);
        seen.add(t);
      }
      expect(seen, [
        DateTime(2026, 2, 28, 9),
        DateTime(2026, 3, 31, 9),
        DateTime(2026, 4, 30, 9),
        DateTime(2026, 5, 31, 9),
      ]);
    });

    test('anual 29 de febrero', () {
      final a = DateTime(2028, 2, 29);
      expect(nextOccurrence(a, a, Repeat.yearly, 1), DateTime(2029, 2, 28));
      expect(nextOccurrence(a, DateTime(2031, 2, 28), Repeat.yearly, 1), DateTime(2032, 2, 29));
    });

    test('semanal, diaria e intervalos', () {
      final a = DateTime(2026, 11, 30);
      expect(nextOccurrence(a, a, Repeat.weekly, 2), DateTime(2026, 12, 14));
      expect(nextOccurrence(a, a, Repeat.daily, 3), DateTime(2026, 12, 3));
      expect(nextOccurrence(a, a, Repeat.monthly, 3), DateTime(2027, 2, 28));
    });

    test('ocurrencias en un rango (calendario)', () {
      final due = DateTime(2026, 11, 15);
      final dec = occurrencesBetween(due, Repeat.weekly, 1, DateTime(2026, 12), DateTime(2027));
      expect(dec.first, DateTime(2026, 12, 6));
      expect(dec, hasLength(4));
      expect(occurrencesBetween(due, Repeat.none, 1, DateTime(2026, 12), DateTime(2027)), isEmpty);
    });
  });
}
