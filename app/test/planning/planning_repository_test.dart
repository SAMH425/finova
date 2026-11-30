import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:finova/core/error/failure.dart';
import 'package:finova/core/money/money.dart';
import 'package:finova/core/notifications/notification_service.dart';
import 'package:finova/data/local/backup_service.dart';
import 'package:finova/data/local/database.dart';
import 'package:finova/data/local/local_finance_repository.dart';
import 'package:finova/data/local/local_planning_repository.dart';
import 'package:finova/features/finance/domain/finance_models.dart';
import 'package:finova/features/finance/domain/finance_repository.dart';
import 'package:finova/features/planning/domain/loan_math.dart';
import 'package:finova/features/planning/domain/planning_models.dart';
import 'package:flutter_test/flutter_test.dart';

Money cop(num v) => Money(Decimal.parse(v.toString()), 'COP');

T ok<T>(Result<T> r) => switch (r) {
  Ok(:final value) => value,
  Err(:final failure) => throw TestFailure('Se esperaba Ok y llegó $failure'),
};

Failure err<T>(Result<T> r) => switch (r) {
  Ok() => throw TestFailure('Se esperaba un error'),
  Err(:final failure) => failure,
};

void main() {
  late FinovaDatabase db;
  late LocalFinanceRepository finance;
  late LocalPlanningRepository repo;
  late String bank;

  setUp(() async {
    db = FinovaDatabase(NativeDatabase.memory());
    finance = LocalFinanceRepository(db);
    repo = LocalPlanningRepository(db, finance);
    bank = ok(
      await finance.createAccount(
        AccountDraft(name: 'Banco', type: AccountType.bank, currency: 'COP', openingBalance: cop(5000000)),
      ),
    ).id;
  });
  tearDown(() => db.close());

  Future<Money> bankBalance() async => (await finance.watchAccounts().first).firstWhere((a) => a.id == bank).balance;

  group('recordatorios', () {
    test('mensual el 31: completar avanza sin derivar y registra el pago', () async {
      final id = ok(
        await repo.saveReminder(
          ReminderDraft(
            title: 'Arriendo',
            kind: ReminderKind.payment,
            dueAt: DateTime(2027, 1, 31),
            repeat: Repeat.monthly,
            amount: cop(1500000),
          ),
        ),
      );
      ok(await repo.completeReminder(id, registerFromAccountId: bank));
      var r = (await repo.watchPending().first).single;
      expect(r.dueAt, DateTime(2027, 2, 28));
      expect(await bankBalance(), cop(3500000));
      ok(await repo.completeReminder(id));
      r = (await repo.watchPending().first).single;
      expect(r.dueAt, DateTime(2027, 3, 31), reason: 'vuelve al 31 gracias al ancla');
      expect(await bankBalance(), cop(3500000), reason: 'sin cuenta no se registra gasto');
    });

    test('único: completar lo saca de pendientes; eliminar también', () async {
      final a = ok(
        await repo.saveReminder(ReminderDraft(title: 'Cita', kind: ReminderKind.event, dueAt: DateTime(2027))),
      );
      final b = ok(
        await repo.saveReminder(ReminderDraft(title: 'Otra', kind: ReminderKind.task, dueAt: DateTime(2027))),
      );
      ok(await repo.completeReminder(a));
      ok(await repo.deleteReminder(b));
      expect(await repo.watchPending().first, isEmpty);
      expect(err(await repo.completeReminder(a)), isA<NotFoundFailure>(), reason: 'no se completa dos veces');
    });

    test('validaciones', () async {
      expect(
        err(await repo.saveReminder(ReminderDraft(title: ' ', kind: ReminderKind.task, dueAt: DateTime(2027)))),
        isA<ValidationFailure>(),
      );
      expect(
        err(
          await repo.saveReminder(
            ReminderDraft(title: 'x', kind: ReminderKind.task, dueAt: DateTime(2027), amount: cop(0)),
          ),
        ),
        isA<ValidationFailure>(),
      );
    });

    test('suscripción: equivalente mensual', () {
      Reminder s(Repeat r, int i) => Reminder(
        id: 'x',
        title: 's',
        kind: ReminderKind.subscription,
        dueAt: DateTime(2027),
        allDay: true,
        repeat: r,
        repeatInterval: i,
        notifyOffsets: const [],
        priority: Priority.normal,
        done: false,
        amount: cop(120000),
      );
      expect(s(Repeat.monthly, 1).monthlyEquivalent, cop(120000));
      expect(s(Repeat.yearly, 1).monthlyEquivalent, cop(10000));
      expect(s(Repeat.monthly, 3).monthlyEquivalent, cop(40000));
    });
  });

  group('plan de notificaciones', () {
    Reminder rem(String id, DateTime due, List<int> offsets, {bool allDay = true, bool done = false}) => Reminder(
      id: id,
      title: id,
      kind: ReminderKind.payment,
      dueAt: due,
      allDay: allDay,
      repeat: Repeat.none,
      repeatInterval: 1,
      notifyOffsets: offsets,
      priority: Priority.normal,
      done: done,
    );

    test('solo futuros, no completados, a las 9 a. m. para todo el día, ordenados', () {
      final now = DateTime(2027, 1, 10, 12);
      final plan = planNotifications([
        rem('a', DateTime(2027, 1, 12), [0, 1440, 4320]),
        rem('b', DateTime(2027, 1, 11, 15), [0], allDay: false),
        rem('c', DateTime(2027, 1, 20), [0], done: true),
      ], now);
      expect(plan.map((p) => p.at).toList(), [
        DateTime(2027, 1, 11, 9),
        DateTime(2027, 1, 11, 15),
        DateTime(2027, 1, 12, 9),
      ]);
      expect(plan.first.body, startsWith('Mañana'));
    });

    test('ids estables (reprogramar no duplica) y tope de 60', () {
      expect(notificationId('abc', 1440), notificationId('abc', 1440));
      expect(notificationId('abc', 1440), isNot(notificationId('abc', 0)));
      final many = [
        for (var i = 0; i < 100; i++) rem('r$i', DateTime(2027, 2, 1 + i % 20), [0]),
      ];
      expect(planNotifications(many, DateTime(2027)).length, maxScheduled);
    });

    test('registro de avisos enviados evita duplicados', () async {
      expect(await repo.markNotified('budget:x:2027-01:90'), isTrue);
      expect(await repo.markNotified('budget:x:2027-01:90'), isFalse);
    });
  });

  group('deudas', () {
    test('pago normal divide interés y capital y registra el movimiento', () async {
      final id = ok(
        await repo.saveDebt(
          DebtDraft(
            name: 'Libre inversión',
            kind: DebtKind.bankLoan,
            principal: cop(10000000),
            rateEa: 0.24,
            termMonths: 24,
            startDate: DateTime(2027),
          ),
        ),
      );
      final debt = (await repo.watchDebts().first).single;
      final cuota = debt.plannedPayment!;
      ok(await repo.registerDebtPayment(id, amount: cuota, paidAt: DateTime(2027, 2, 1), fromAccountId: bank));
      final after = (await repo.watchDebts().first).single;
      final interest = (1000000000 * Rates.eaToPeriodic(0.24)).round();
      expect(after.paidInterest.minor, interest);
      expect(after.paidPrincipal.minor, cuota.minor - interest);
      expect(await bankBalance(), cop(5000000) - cuota);
      final txs = await finance.watchTransactions(const TransactionFilter()).first;
      expect(txs.single.type, TxType.debtPayment);
      expect(txs.single.categoryName, 'Deudas');
    });

    test('abono extraordinario va todo a capital; no se puede pagar de más', () async {
      final id = ok(
        await repo.saveDebt(
          DebtDraft(
            name: 'Carro',
            kind: DebtKind.vehicle,
            principal: cop(1000000),
            rateEa: 0.2,
            startDate: DateTime(2027),
          ),
        ),
      );
      ok(await repo.registerDebtPayment(id, amount: cop(400000), paidAt: DateTime(2027), extra: true));
      var d = (await repo.watchDebts().first).single;
      expect(d.outstanding, cop(600000));
      expect(d.paidInterest, cop(0));
      expect(
        err(await repo.registerDebtPayment(id, amount: cop(5000000), paidAt: DateTime(2027))).message,
        contains('supera'),
      );
      ok(await repo.registerDebtPayment(id, amount: cop(600000), paidAt: DateTime(2027), extra: true));
      d = (await repo.watchDebts().first).single;
      expect(d.settled, isTrue);
      expect(
        err(await repo.registerDebtPayment(id, amount: cop(1), paidAt: DateTime(2027))).message,
        contains('saldada'),
      );
    });

    test('dinero que me deben: el cobro entra como ingreso', () async {
      final id = ok(
        await repo.saveDebt(
          DebtDraft(
            name: 'Préstamo a Juan',
            kind: DebtKind.lentToOther,
            principal: cop(200000),
            startDate: DateTime(2027),
          ),
        ),
      );
      ok(await repo.registerDebtPayment(id, amount: cop(50000), paidAt: DateTime(2027), fromAccountId: bank));
      expect(await bankBalance(), cop(5050000));
      expect((await repo.watchDebts().first).single.outstanding, cop(150000));
    });
  });

  group('metas', () {
    test('aportes, retiros, ritmo y validaciones', () async {
      final now = DateTime(2027, 6, 1);
      final id = ok(await repo.saveGoal(name: 'Viaje', target: cop(3000000), targetDate: DateTime(2027, 12, 1)));
      ok(await repo.contribute(id, cop(300000), at: DateTime(2027, 4, 1)));
      ok(await repo.contribute(id, cop(300000), at: DateTime(2027, 5, 1)));
      ok(await repo.contribute(id, cop(-100000), at: DateTime(2027, 5, 15)));
      expect(err(await repo.contribute(id, cop(-9999999))), isA<ValidationFailure>());
      final g = (await repo.watchGoals(now).first).single;
      expect(g.saved, cop(500000));
      expect(g.monthlyPace, Money.fromMinor((50000000 / 3).round(), 'COP'));
      expect(g.monthsToGoal, 15);
      expect(g.requiredMonthly(now), Money.fromMinor((250000000 / 6).ceil(), 'COP'));
    });
  });

  test('la copia de seguridad incluye recordatorios, deudas y metas', () async {
    ok(
      await repo.saveReminder(
        ReminderDraft(title: 'Netflix', kind: ReminderKind.subscription, dueAt: DateTime(2027), repeat: Repeat.monthly),
      ),
    );
    final d = ok(
      await repo.saveDebt(
        DebtDraft(name: 'Crédito', kind: DebtKind.bankLoan, principal: cop(100), startDate: DateTime(2027)),
      ),
    );
    ok(await repo.registerDebtPayment(d, amount: cop(10), paidAt: DateTime(2027)));
    final g = ok(await repo.saveGoal(name: 'Meta', target: cop(100)));
    ok(await repo.contribute(g, cop(10)));
    final backup = BackupService(db);
    final json = await backup.exportJson();
    await db.delete(db.goalContributions).go();
    await db.delete(db.savingsGoals).go();
    ok(await backup.importJson(json));
    expect((await repo.watchPending().first).single.title, 'Netflix');
    expect((await repo.watchDebts().first).single.outstanding, cop(90));
    expect((await repo.watchGoals(DateTime(2027)).first).single.saved, cop(10));
  });
}
