import 'package:drift/drift.dart';

import '../../core/error/failure.dart';
import '../../core/money/money.dart';
import '../../features/finance/domain/finance_models.dart';
import '../../features/finance/domain/finance_repository.dart';
import '../../features/planning/domain/loan_math.dart';
import '../../features/planning/domain/planning_models.dart';
import 'database.dart';

/// Recordatorios, deudas y metas (Fases 4 y 5), en SQLite local.
class LocalPlanningRepository {
  LocalPlanningRepository(this._db, this._finance, {this.spaceId = FinovaDatabase.personalSpaceId});

  final FinovaDatabase _db;
  final FinanceRepository _finance;
  final String spaceId;

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Ok(await _db.transaction(action));
    } on Failure catch (f) {
      return Err(f);
    } catch (e) {
      return Err(UnexpectedFailure('No se pudo guardar. Inténtalo de nuevo.', e));
    }
  }

  // ───────────────────────── Recordatorios ─────────────────────────

  static Reminder _reminder(ReminderRow r) => Reminder(
    id: r.id,
    title: r.title,
    description: r.description,
    kind: ReminderKind.values.byName(r.kind),
    amount: r.amountMinor == null ? null : Money.fromMinor(r.amountMinor!, r.currency ?? 'COP'),
    accountId: r.accountId,
    categoryId: r.categoryId,
    dueAt: r.dueAt,
    allDay: r.allDay,
    repeat: Repeat.values.byName(r.repeat),
    repeatInterval: r.repeatInterval,
    notifyOffsets: r.notifyOffsets.isEmpty ? const [] : r.notifyOffsets.split(',').map(int.parse).toList(),
    priority: Priority.values.byName(r.priority),
    done: r.status != 'pending',
  );

  /// Recordatorios pendientes ordenados por fecha.
  Stream<List<Reminder>> watchPending() {
    final q = _db.select(_db.reminders)
      ..where((r) => r.spaceId.equals(spaceId) & r.status.equals('pending'))
      ..orderBy([(r) => OrderingTerm.asc(r.dueAt)]);
    return q.watch().map((rows) => rows.map(_reminder).toList());
  }

  Future<Reminder?> reminderById(String id) async {
    final r = await (_db.select(_db.reminders)..where((x) => x.id.equals(id))).getSingleOrNull();
    return r == null ? null : _reminder(r);
  }

  RemindersCompanion _reminderCompanion(ReminderDraft d) {
    final t = d.title.trim();
    if (t.isEmpty || t.length > 80) throw const ValidationFailure('El título debe tener entre 1 y 80 caracteres.');
    if (d.repeatInterval < 1 || d.repeatInterval > 365) throw const ValidationFailure('Intervalo no válido.');
    if (d.amount != null && d.amount!.minor <= 0) throw const ValidationFailure('El importe debe ser mayor que cero.');
    if (d.notifyOffsets.any((o) => o < 0 || o > 60 * 24 * 60)) throw const ValidationFailure('Aviso no válido.');
    final offsets = d.notifyOffsets.toSet().toList()..sort();
    return RemindersCompanion(
      title: Value(t),
      description: Value(d.description.trim()),
      kind: Value(d.kind.name),
      amountMinor: Value(d.amount?.minor),
      currency: Value(d.amount?.currency),
      accountId: Value(d.accountId),
      categoryId: Value(d.categoryId),
      dueAt: Value(d.allDay ? DateTime(d.dueAt.year, d.dueAt.month, d.dueAt.day) : d.dueAt),
      allDay: Value(d.allDay),
      repeat: Value(d.repeat.name),
      repeatInterval: Value(d.repeatInterval),
      notifyOffsets: Value(offsets.join(',')),
      priority: Value(d.priority.name),
    );
  }

  Future<Result<String>> saveReminder(ReminderDraft d, {String? id}) => _guard(() async {
    final c = _reminderCompanion(d);
    if (id == null) {
      final newRowId = newId();
      await _db.into(_db.reminders).insert(c.copyWith(id: Value(newRowId), spaceId: Value(spaceId)));
      return newRowId;
    }
    final n = await (_db.update(_db.reminders)..where((r) => r.id.equals(id) & r.spaceId.equals(spaceId))).write(c);
    if (n == 0) throw const NotFoundFailure('El recordatorio no existe.');
    return id;
  });

  Future<Result<void>> deleteReminder(String id) => _guard(() async {
    await (_db.update(
      _db.reminders,
    )..where((r) => r.id.equals(id))).write(const RemindersCompanion(status: Value('cancelled')));
  });

  /// Marca la ocurrencia actual como hecha. Si se repite, avanza a la siguiente fecha.
  /// Si [registerFrom] trae una cuenta y el recordatorio tiene importe, registra el gasto.
  Future<Result<void>> completeReminder(String id, {String? registerFromAccountId}) => _guard(() async {
    final row = await (_db.select(_db.reminders)..where((r) => r.id.equals(id))).getSingleOrNull();
    if (row == null || row.status != 'pending') throw const NotFoundFailure('El recordatorio ya no está pendiente.');
    final r = _reminder(row);
    String? txId;
    if (registerFromAccountId != null && r.amount != null) {
      final cat = r.categoryId ?? await _systemCategoryId('expense.other');
      final res = await _finance.createTransaction(
        TransactionDraft(
          type: TxType.expense,
          accountId: registerFromAccountId,
          amount: r.amount!,
          categoryId: cat,
          description: r.title,
          occurredAt: DateTime.now(),
        ),
      );
      txId = switch (res) {
        Ok(:final value) => value,
        Err(:final failure) => throw failure,
      };
    }
    await _db
        .into(_db.reminderCompletions)
        .insert(ReminderCompletionsCompanion.insert(reminderId: id, occurrenceAt: r.dueAt, transactionId: Value(txId)));
    if (r.repeat == Repeat.none) {
      await (_db.update(
        _db.reminders,
      )..where((x) => x.id.equals(id))).write(const RemindersCompanion(status: Value('done')));
    } else {
      // El ancla es la fecha de creación de la serie: conserva el día 31 aunque pase por febrero.
      final anchor = await _anchor(id) ?? r.dueAt;
      final next = nextOccurrence(anchor, r.dueAt, r.repeat, r.repeatInterval);
      await (_db.update(_db.reminders)..where((x) => x.id.equals(id))).write(RemindersCompanion(dueAt: Value(next)));
    }
  });

  Future<DateTime?> _anchor(String id) async {
    final first = await _db
        .customSelect(
          'SELECT MIN(occurrence_at) AS a FROM reminder_completions WHERE reminder_id = ?',
          variables: [Variable.withString(id)],
        )
        .getSingle();
    return first.readNullable<DateTime>('a');
  }

  Future<String?> _systemCategoryId(String key) async =>
      (await (_db.select(_db.categories)..where((c) => c.systemKey.equals(key))).getSingleOrNull())?.id;

  // ─────────────────────────── Deudas ────────────────────────────

  Stream<List<Debt>> watchDebts() => _db
      .customSelect(
        'SELECT d.*, COALESCE(SUM(p.principal_minor), 0) AS paid_principal, '
        'COALESCE(SUM(p.interest_minor), 0) AS paid_interest '
        'FROM debts d LEFT JOIN debt_payments p ON p.debt_id = d.id '
        "WHERE d.space_id = ? AND d.status = 'active' GROUP BY d.id ORDER BY d.created_at",
        variables: [Variable.withString(spaceId)],
        readsFrom: {_db.debts, _db.debtPayments},
      )
      .map((r) {
        final cur = r.read<String>('currency');
        final system = r.read<String>('system');
        return Debt(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          kind: DebtKind.values.byName(r.read<String>('kind')),
          counterparty: r.readNullable<String>('counterparty'),
          principal: Money.fromMinor(r.read<int>('principal_minor'), cur),
          paidPrincipal: Money.fromMinor(r.read<int>('paid_principal'), cur),
          paidInterest: Money.fromMinor(r.read<int>('paid_interest'), cur),
          rateEa: double.parse(r.read<String>('rate_ea')),
          termMonths: r.readNullable<int>('term_months'),
          system: system == 'german' ? AmortizationSystem.german : AmortizationSystem.french,
          startDate: r.read<DateTime>('start_date'),
          accountId: r.readNullable<String>('account_id'),
        );
      })
      .watch();

  Stream<List<DebtPayment>> watchDebtPayments(String debtId) {
    final q = _db.select(_db.debtPayments)
      ..where((p) => p.debtId.equals(debtId))
      ..orderBy([(p) => OrderingTerm.desc(p.paidAt)]);
    return q.watch().asyncMap((rows) async {
      final debt = await (_db.select(_db.debts)..where((d) => d.id.equals(debtId))).getSingleOrNull();
      final cur = debt?.currency ?? 'COP';
      return [
        for (final p in rows)
          DebtPayment(
            id: p.id,
            paidAt: p.paidAt,
            amount: Money.fromMinor(p.amountMinor, cur),
            principal: Money.fromMinor(p.principalMinor, cur),
            interest: Money.fromMinor(p.interestMinor, cur),
            extra: p.extra,
          ),
      ];
    });
  }

  Future<Result<String>> saveDebt(DebtDraft d, {String? id}) => _guard(() async {
    final name = d.name.trim();
    if (name.isEmpty || name.length > 60) {
      throw const ValidationFailure('El nombre debe tener entre 1 y 60 caracteres.');
    }
    if (d.principal.minor <= 0) throw const ValidationFailure('El capital debe ser mayor que cero.');
    if (d.rateEa < 0 || d.rateEa > 10) throw const ValidationFailure('Tasa E.A. no válida.');
    if (d.termMonths != null && (d.termMonths! < 1 || d.termMonths! > 600)) {
      throw const ValidationFailure('El plazo debe estar entre 1 y 600 meses.');
    }
    final c = DebtsCompanion(
      name: Value(name),
      kind: Value(d.kind.name),
      direction: Value(d.kind.owedToMe ? 'owed' : 'owe'),
      counterparty: Value(d.counterparty?.trim().isEmpty ?? true ? null : d.counterparty!.trim()),
      principalMinor: Value(d.principal.minor),
      currency: Value(d.principal.currency),
      rateEa: Value(d.rateEa.toString()),
      termMonths: Value(d.termMonths),
      system: Value(d.system == AmortizationSystem.german ? 'german' : 'french'),
      startDate: Value(d.startDate),
      accountId: Value(d.accountId),
    );
    if (id == null) {
      final nid = newId();
      await _db.into(_db.debts).insert(c.copyWith(id: Value(nid), spaceId: Value(spaceId)));
      return nid;
    }
    await (_db.update(_db.debts)..where((x) => x.id.equals(id) & x.spaceId.equals(spaceId))).write(c);
    return id;
  });

  Future<Result<void>> archiveDebt(String id) => _guard(() async {
    await (_db.update(_db.debts)..where((d) => d.id.equals(id))).write(const DebtsCompanion(status: Value('closed')));
  });

  /// Registra un pago (o cobro, si te deben). Calcula intereses del mes sobre el saldo y,
  /// si se indica cuenta, crea el movimiento: "pago de deuda" si debes, "ingreso" si te pagan.
  Future<Result<void>> registerDebtPayment(
    String debtId, {
    required Money amount,
    required DateTime paidAt,
    bool extra = false,
    String? fromAccountId,
  }) => _guard(() async {
    final d = await (_db.select(_db.debts)..where((x) => x.id.equals(debtId))).getSingleOrNull();
    if (d == null) throw const NotFoundFailure('La deuda no existe.');
    if (amount.currency != d.currency) throw const ValidationFailure('La moneda no coincide con la de la deuda.');
    if (amount.minor <= 0) throw const ValidationFailure('El importe debe ser mayor que cero.');
    final paid = await _db
        .customSelect(
          'SELECT COALESCE(SUM(principal_minor), 0) AS p FROM debt_payments WHERE debt_id = ?',
          variables: [Variable.withString(debtId)],
        )
        .getSingle();
    final outstanding = d.principalMinor - paid.read<int>('p');
    if (outstanding <= 0) throw const ValidationFailure('Esta deuda ya está saldada.');
    final rate = double.parse(d.rateEa);
    // Un abono extraordinario va completo a capital.
    final (interest, principal) = extra
        ? (0, amount.minor < outstanding ? amount.minor : outstanding)
        : splitPayment(outstandingMinor: outstanding, rateEa: rate, amountMinor: amount.minor);
    if (principal + interest < amount.minor) {
      throw ValidationFailure('El pago supera lo que falta (${Money.fromMinor(outstanding + interest, d.currency)}).');
    }

    String? txId;
    if (fromAccountId != null) {
      final owe = d.direction == 'owe';
      final res = await _finance.createTransaction(
        TransactionDraft(
          type: owe ? TxType.debtPayment : TxType.income,
          accountId: fromAccountId,
          amount: amount,
          categoryId: await _systemCategoryId(owe ? 'expense.debts' : 'income.other'),
          description: '${owe ? 'Pago' : 'Cobro'}: ${d.name}',
          occurredAt: paidAt,
        ),
      );
      txId = switch (res) {
        Ok(:final value) => value,
        Err(:final failure) => throw failure,
      };
    }
    await _db
        .into(_db.debtPayments)
        .insert(
          DebtPaymentsCompanion.insert(
            debtId: debtId,
            paidAt: paidAt,
            amountMinor: amount.minor,
            principalMinor: principal,
            interestMinor: Value(interest),
            extra: Value(extra),
            transactionId: Value(txId),
          ),
        );
  });

  // ──────────────────────────── Metas ────────────────────────────

  Stream<List<Goal>> watchGoals(DateTime now) => _db
      .customSelect(
        'SELECT g.*, COALESCE(SUM(c.amount_minor), 0) AS saved, '
        'COALESCE(SUM(CASE WHEN c.contributed_at >= ? THEN c.amount_minor END), 0) AS last90 '
        'FROM savings_goals g LEFT JOIN goal_contributions c ON c.goal_id = g.id '
        "WHERE g.space_id = ? AND g.status = 'active' GROUP BY g.id ORDER BY g.created_at",
        variables: [Variable.withDateTime(now.subtract(const Duration(days: 90))), Variable.withString(spaceId)],
        readsFrom: {_db.savingsGoals, _db.goalContributions},
      )
      .map((r) {
        final cur = r.read<String>('currency');
        return Goal(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          icon: r.read<String>('icon'),
          target: Money.fromMinor(r.read<int>('target_minor'), cur),
          saved: Money.fromMinor(r.read<int>('saved'), cur),
          monthlyPace: Money.fromMinor((r.read<int>('last90') / 3).round(), cur),
          targetDate: r.readNullable<DateTime>('target_date'),
        );
      })
      .watch();

  Future<Result<String>> saveGoal({
    required String name,
    required Money target,
    DateTime? targetDate,
    String icon = 'flag',
    String? id,
  }) => _guard(() async {
    final n = name.trim();
    if (n.isEmpty || n.length > 60) throw const ValidationFailure('El nombre debe tener entre 1 y 60 caracteres.');
    if (target.minor <= 0) throw const ValidationFailure('La meta debe ser mayor que cero.');
    final c = SavingsGoalsCompanion(
      name: Value(n),
      icon: Value(icon),
      targetMinor: Value(target.minor),
      currency: Value(target.currency),
      targetDate: Value(targetDate),
    );
    if (id == null) {
      final nid = newId();
      await _db.into(_db.savingsGoals).insert(c.copyWith(id: Value(nid), spaceId: Value(spaceId)));
      return nid;
    }
    await (_db.update(_db.savingsGoals)..where((g) => g.id.equals(id))).write(c);
    return id;
  });

  Future<Result<void>> archiveGoal(String id) => _guard(() async {
    await (_db.update(
      _db.savingsGoals,
    )..where((g) => g.id.equals(id))).write(const SavingsGoalsCompanion(status: Value('archived')));
  });

  /// Aporte (positivo) o retiro (negativo). Un retiro no puede dejar la meta en negativo.
  Future<Result<void>> contribute(String goalId, Money amount, {DateTime? at, String note = ''}) => _guard(() async {
    if (amount.minor == 0) throw const ValidationFailure('El importe no puede ser cero.');
    final g = await (_db.select(_db.savingsGoals)..where((x) => x.id.equals(goalId))).getSingleOrNull();
    if (g == null) throw const NotFoundFailure('La meta no existe.');
    if (g.currency != amount.currency) throw const ValidationFailure('La moneda no coincide con la de la meta.');
    if (amount.isNegative) {
      final saved = await _db
          .customSelect(
            'SELECT COALESCE(SUM(amount_minor), 0) AS s FROM goal_contributions WHERE goal_id = ?',
            variables: [Variable.withString(goalId)],
          )
          .getSingle();
      if (saved.read<int>('s') + amount.minor < 0) {
        throw const ValidationFailure('No puedes retirar más de lo ahorrado.');
      }
    }
    await _db
        .into(_db.goalContributions)
        .insert(
          GoalContributionsCompanion.insert(
            goalId: goalId,
            amountMinor: amount.minor,
            contributedAt: at ?? DateTime.now(),
            note: Value(note.trim()),
          ),
        );
  });

  // ───────────────────── Registro de notificaciones ──────────────────

  /// Devuelve true solo la primera vez que se registra [key] (evita avisos duplicados).
  Future<bool> markNotified(String key) async {
    return _db.transaction(() async {
      final exists = await (_db.select(_db.notificationLogs)..where((l) => l.key.equals(key))).getSingleOrNull();
      if (exists != null) return false;
      await _db.into(_db.notificationLogs).insert(NotificationLogsCompanion.insert(key: key));
      return true;
    });
  }
}
