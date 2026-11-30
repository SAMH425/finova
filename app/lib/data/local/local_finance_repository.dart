import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

import '../../core/error/failure.dart';
import '../../core/money/money.dart';
import '../../features/finance/domain/finance_models.dart';
import '../../features/finance/domain/finance_repository.dart';
import '../../features/importing/domain/importers.dart';
import 'database.dart';

/// Implementación local (SQLite) del núcleo financiero.
/// Replica las reglas de las migraciones de Supabase (ver docs/DATABASE_SCHEMA.md) para que
/// la futura sincronización no cambie el comportamiento.
class LocalFinanceRepository implements FinanceRepository {
  LocalFinanceRepository(this._db, {this.spaceId = FinovaDatabase.personalSpaceId});

  final FinovaDatabase _db;
  final String spaceId;

  // ─────────────────────────── Cuentas ───────────────────────────

  static const _balanceSql = '''
    SELECT a.*,
      a.opening_balance_minor
      + COALESCE((SELECT SUM(CASE t.type
            WHEN 'income' THEN t.amount_minor
            WHEN 'refund' THEN t.amount_minor
            WHEN 'adjustment' THEN t.amount_minor
            ELSE -t.amount_minor END)
          FROM transactions t
          WHERE t.account_id = a.id AND t.deleted_at IS NULL AND t.status = 'cleared'), 0)
      + COALESCE((SELECT SUM(COALESCE(t.destination_amount_minor, t.amount_minor))
          FROM transactions t
          WHERE t.destination_account_id = a.id AND t.deleted_at IS NULL AND t.status = 'cleared'), 0)
      AS balance_minor
    FROM accounts a
    WHERE a.space_id = ?
  ''';

  Account _accountFrom(QueryRow r) {
    final currency = r.read<String>('currency');
    final limit = r.readNullable<int>('credit_limit_minor');
    return Account(
      id: r.read<String>('id'),
      name: r.read<String>('name'),
      institution: r.readNullable<String>('institution'),
      type: AccountType.fromDb(r.read<String>('type')),
      currency: currency,
      openingBalance: Money.fromMinor(r.read<int>('opening_balance_minor'), currency),
      balance: Money.fromMinor(r.read<int>('balance_minor'), currency),
      color: r.readNullable<int>('color'),
      creditLimit: limit == null ? null : Money.fromMinor(limit, currency),
      statementDay: r.readNullable<int>('statement_day'),
      paymentDueDay: r.readNullable<int>('payment_due_day'),
      archived: r.read<String>('status') == 'archived',
    );
  }

  Selectable<Account> _accountsQuery({bool includeArchived = false, String? id}) => _db
      .customSelect(
        '$_balanceSql${includeArchived ? '' : " AND a.status = 'active'"}${id != null ? ' AND a.id = ?' : ''}'
        ' ORDER BY a.status, a.created_at',
        variables: [Variable.withString(spaceId), if (id != null) Variable.withString(id)],
        readsFrom: {_db.accounts, _db.transactions},
      )
      .map(_accountFrom);

  @override
  Stream<List<Account>> watchAccounts({bool includeArchived = false}) =>
      _accountsQuery(includeArchived: includeArchived).watch();

  Failure? _validateAccount(AccountDraft d) {
    if (d.name.trim().isEmpty || d.name.trim().length > 60) {
      return const ValidationFailure('El nombre debe tener entre 1 y 60 caracteres.', field: 'name');
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(d.currency)) return const ValidationFailure('Moneda no válida.');
    if (d.type != AccountType.creditCard &&
        (d.creditLimit != null || d.statementDay != null || d.paymentDueDay != null)) {
      return const ValidationFailure('Cupo y fechas de corte solo aplican a tarjetas de crédito.');
    }
    if (d.creditLimit != null && d.creditLimit!.isNegative) {
      return const ValidationFailure('El cupo no puede ser negativo.', field: 'creditLimit');
    }
    for (final day in [d.statementDay, d.paymentDueDay]) {
      if (day != null && (day < 1 || day > 31)) return const ValidationFailure('El día debe estar entre 1 y 31.');
    }
    return null;
  }

  AccountsCompanion _accountCompanion(AccountDraft d) => AccountsCompanion(
    name: Value(d.name.trim()),
    institution: Value(d.institution?.trim().isEmpty ?? true ? null : d.institution!.trim()),
    type: Value(d.type.db),
    currency: Value(d.currency),
    openingBalanceMinor: Value(d.openingBalance.minor),
    color: Value(d.color),
    creditLimitMinor: Value(d.creditLimit?.minor),
    statementDay: Value(d.statementDay),
    paymentDueDay: Value(d.paymentDueDay),
    updatedAt: Value(DateTime.now()),
  );

  @override
  Future<Result<Account>> createAccount(AccountDraft draft) => _guard(() async {
    final invalid = _validateAccount(draft);
    if (invalid != null) throw invalid;
    final id = newId();
    await _db.into(_db.accounts).insert(_accountCompanion(draft).copyWith(id: Value(id), spaceId: Value(spaceId)));
    return _accountsQuery(includeArchived: true, id: id).getSingle();
  });

  @override
  Future<Result<void>> updateAccount(String id, AccountDraft draft) => _guard(() async {
    final invalid = _validateAccount(draft);
    if (invalid != null) throw invalid;
    final existing = await _accountRow(id);
    if (existing.currency != draft.currency && await _hasMovements(id)) {
      throw const ValidationFailure('No se puede cambiar la moneda de una cuenta con movimientos.');
    }
    await (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(_accountCompanion(draft));
  });

  @override
  Future<Result<void>> setAccountArchived(String id, bool archived) => _guard(() async {
    await _accountRow(id);
    await (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(status: Value(archived ? 'archived' : 'active'), updatedAt: Value(DateTime.now())),
    );
  });

  Future<AccountRow> _accountRow(String id) async {
    final row = await (_db.select(
      _db.accounts,
    )..where((a) => a.id.equals(id) & a.spaceId.equals(spaceId))).getSingleOrNull();
    if (row == null) throw const NotFoundFailure('La cuenta no existe.');
    return row;
  }

  Future<bool> _hasMovements(String accountId) async {
    final c = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM transactions WHERE account_id = ?1 OR destination_account_id = ?1',
          variables: [Variable.withString(accountId)],
        )
        .getSingle();
    return c.read<int>('c') > 0;
  }

  // ────────────────────────── Categorías ─────────────────────────

  @override
  Stream<List<Category>> watchCategories() {
    final q = _db.select(_db.categories)
      ..where((c) => c.archived.equals(false) & (c.spaceId.isNull() | c.spaceId.equals(spaceId)))
      ..orderBy([(c) => OrderingTerm.asc(c.systemKey.isNull()), (c) => OrderingTerm.asc(c.rowId)]);
    return q.watch().map((rows) => rows.map(_categoryFrom).toList());
  }

  static Category _categoryFrom(CategoryRow c) => Category(
    id: c.id,
    kind: CategoryKind.values.byName(c.kind),
    name: c.name,
    icon: c.icon,
    isSystem: c.systemKey != null,
  );

  @override
  Future<Result<void>> archiveCategory(String id) => _guard(() async {
    final cat = await (_db.select(_db.categories)..where((c) => c.id.equals(id))).getSingleOrNull();
    if (cat == null) throw const NotFoundFailure('La categoría no existe.');
    if (cat.systemKey != null) throw const ValidationFailure('Las categorías del sistema no se pueden eliminar.');
    if (cat.spaceId != spaceId) throw const NotFoundFailure('La categoría no existe.');
    // Se archiva (no se borra) para conservar el historial de movimientos que la usan.
    await (_db.update(
      _db.categories,
    )..where((c) => c.id.equals(id))).write(const CategoriesCompanion(archived: Value(true)));
    await (_db.update(
      _db.budgets,
    )..where((b) => b.categoryId.equals(id))).write(const BudgetsCompanion(archived: Value(true)));
  });

  @override
  Future<Result<Category>> createCategory(CategoryKind kind, String name) => _guard(() async {
    final n = name.trim();
    if (n.isEmpty || n.length > 40) throw const ValidationFailure('El nombre debe tener entre 1 y 40 caracteres.');
    final dup = await _db
        .customSelect(
          'SELECT 1 FROM categories WHERE kind = ? AND lower(name) = lower(?) AND archived = 0 '
          'AND (space_id IS NULL OR space_id = ?)',
          variables: [Variable.withString(kind.name), Variable.withString(n), Variable.withString(spaceId)],
        )
        .get();
    if (dup.isNotEmpty) throw const ConflictFailure('Ya existe una categoría con ese nombre.');
    final row = await _db
        .into(_db.categories)
        .insertReturning(CategoriesCompanion.insert(kind: kind.name, name: n, spaceId: Value(spaceId)));
    return _categoryFrom(row);
  });

  // ────────────────────────── Movimientos ────────────────────────

  /// Mismas reglas que `validate_transaction()` en Postgres.
  Future<TransactionsCompanion> _validated(TransactionDraft d) async {
    final source = await _accountRow(d.accountId);
    if (d.amount.currency != source.currency) {
      throw ValidationFailure(
        'La moneda del movimiento (${d.amount.currency}) no coincide con la de la cuenta (${source.currency}).',
      );
    }
    final minor = d.amount.minor;
    if (d.type == TxType.adjustment ? minor == 0 : minor <= 0) {
      throw const ValidationFailure('El importe debe ser mayor que cero.', field: 'amount');
    }

    int? destMinor;
    if (d.type == TxType.transfer) {
      if (d.destinationAccountId == null) {
        throw const ValidationFailure('Elige la cuenta de destino.', field: 'destination');
      }
      if (d.destinationAccountId == d.accountId) {
        throw const ValidationFailure('El origen y el destino deben ser cuentas distintas.', field: 'destination');
      }
      final dest = await _accountRow(d.destinationAccountId!);
      if (dest.currency != source.currency) {
        if (d.destinationAmount == null || d.destinationAmount!.minor <= 0) {
          throw const ValidationFailure('Indica cuánto llega a la cuenta de destino.', field: 'destinationAmount');
        }
        destMinor = d.destinationAmount!.minor;
      }
    } else if (d.destinationAccountId != null) {
      throw const ValidationFailure('Solo las transferencias tienen cuenta de destino.');
    }

    final kind = d.type.categoryKind;
    if (kind == null && d.categoryId != null) {
      throw ValidationFailure('Una ${d.type.label.toLowerCase()} no lleva categoría.');
    }
    if (d.categoryId != null) {
      final cat = await (_db.select(_db.categories)..where((c) => c.id.equals(d.categoryId!))).getSingleOrNull();
      if (cat == null || (cat.spaceId != null && cat.spaceId != spaceId)) {
        throw const NotFoundFailure('La categoría no existe.');
      }
      if (cat.kind != kind!.name) throw const ValidationFailure('Tipo de categoría incompatible con el movimiento.');
    }
    if (d.description.length > 200) throw const ValidationFailure('Descripción de máximo 200 caracteres.');

    return TransactionsCompanion(
      spaceId: Value(spaceId),
      type: Value(d.type.db),
      accountId: Value(d.accountId),
      destinationAccountId: Value(d.destinationAccountId),
      amountMinor: Value(minor),
      destinationAmountMinor: Value(destMinor),
      currency: Value(source.currency),
      categoryId: Value(d.categoryId),
      description: Value(d.description.trim()),
      occurredAt: Value(d.occurredAt),
      updatedAt: Value(DateTime.now()),
    );
  }

  @override
  Future<Result<String>> createTransaction(TransactionDraft draft) => _guard(() async {
    final c = await _validated(draft);
    final id = newId();
    await _db.into(_db.transactions).insert(c.copyWith(id: Value(id)));
    await _setTags(id, draft.tags);
    return id;
  });

  @override
  Future<Result<void>> updateTransaction(String id, TransactionDraft draft) => _guard(() async {
    await _txRow(id);
    final c = await _validated(draft);
    await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(c);
    await _setTags(id, draft.tags);
  });

  @override
  Future<Result<void>> deleteTransaction(String id) => _guard(() async {
    await _txRow(id);
    await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(deletedAt: Value(DateTime.now()), updatedAt: Value(DateTime.now())),
    );
  });

  @override
  Future<Result<void>> restoreTransaction(String id) => _guard(() async {
    await _txRow(id, includeDeleted: true);
    await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(deletedAt: const Value(null), updatedAt: Value(DateTime.now())),
    );
  });

  Future<TransactionRow> _txRow(String id, {bool includeDeleted = false}) async {
    final q = _db.select(_db.transactions)..where((t) => t.id.equals(id) & t.spaceId.equals(spaceId));
    if (!includeDeleted) q.where((t) => t.deletedAt.isNull());
    final row = await q.getSingleOrNull();
    if (row == null) throw const NotFoundFailure('El movimiento no existe.');
    return row;
  }

  @override
  Stream<List<FinTransaction>> watchTransactions(TransactionFilter f) {
    final where = <String>['t.space_id = ?', 't.deleted_at IS NULL'];
    final vars = <Variable<Object>>[Variable.withString(spaceId)];
    if (f.type != null) {
      where.add('t.type = ?');
      vars.add(Variable.withString(f.type!.db));
    }
    if (f.accountId != null) {
      where.add('(t.account_id = ? OR t.destination_account_id = ?)');
      vars
        ..add(Variable.withString(f.accountId!))
        ..add(Variable.withString(f.accountId!));
    }
    if (f.from != null) {
      where.add('t.occurred_at >= ?');
      vars.add(Variable.withDateTime(f.from!));
    }
    if (f.to != null) {
      where.add('t.occurred_at < ?');
      vars.add(Variable.withDateTime(f.to!));
    }
    final q = f.query.trim().toLowerCase();
    if (q.isNotEmpty) {
      where.add(
        "(lower(t.description) LIKE ? ESCAPE '\\' OR lower(c.name) LIKE ? ESCAPE '\\' OR lower(a.name) LIKE ? ESCAPE '\\' "
        'OR EXISTS (SELECT 1 FROM transaction_tags tt JOIN tags g ON g.id = tt.tag_id '
        "WHERE tt.transaction_id = t.id AND lower(g.name) LIKE ? ESCAPE '\\'))",
      );
      final like = '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      vars.addAll(List.generate(4, (_) => Variable.withString(like)));
    }
    return _db
        .customSelect(
          'SELECT t.*, a.name AS account_name, d.name AS dest_name, d.currency AS dest_currency, '
          'c.name AS category_name, c.icon AS category_icon, '
          '(SELECT group_concat(g.name, char(31)) FROM transaction_tags tt JOIN tags g ON g.id = tt.tag_id '
          'WHERE tt.transaction_id = t.id) AS tag_names '
          'FROM transactions t JOIN accounts a ON a.id = t.account_id '
          'LEFT JOIN accounts d ON d.id = t.destination_account_id '
          'LEFT JOIN categories c ON c.id = t.category_id '
          'WHERE ${where.join(' AND ')} ORDER BY t.occurred_at DESC, t.created_at DESC LIMIT 500',
          variables: vars,
          readsFrom: {_db.transactions, _db.accounts, _db.categories, _db.tags, _db.transactionTags},
        )
        .map((r) {
          final tagNames = r.readNullable<String>('tag_names');
          final currency = r.read<String>('currency');
          final destMinor = r.readNullable<int>('destination_amount_minor');
          return FinTransaction(
            id: r.read<String>('id'),
            type: TxType.fromDb(r.read<String>('type')),
            accountId: r.read<String>('account_id'),
            accountName: r.read<String>('account_name'),
            destinationAccountId: r.readNullable<String>('destination_account_id'),
            destinationAccountName: r.readNullable<String>('dest_name'),
            amount: Money.fromMinor(r.read<int>('amount_minor'), currency),
            destinationAmount: destMinor == null ? null : Money.fromMinor(destMinor, r.read<String>('dest_currency')),
            categoryId: r.readNullable<String>('category_id'),
            categoryName: r.readNullable<String>('category_name'),
            categoryIcon: r.readNullable<String>('category_icon'),
            description: r.read<String>('description'),
            occurredAt: r.read<DateTime>('occurred_at'),
            tags: tagNames == null ? const [] : (tagNames.split('\u001f')..sort()),
          );
        })
        .watch();
  }

  @override
  Future<Result<(int, int)>> importRows(String accountId, List<ImportRow> rows) => _guard(() async {
    final account = await _accountRow(accountId);
    Future<String?> cat(String key) async =>
        (await (_db.select(_db.categories)..where((c) => c.systemKey.equals(key))).getSingleOrNull())?.id;
    final otherExpense = await cat('expense.other');
    final otherIncome = await cat('income.other');
    var imported = 0, skipped = 0;
    for (final row in rows) {
      final hash = row.hashFor(accountId);
      final exists = await (_db.select(
        _db.transactions,
      )..where((t) => t.spaceId.equals(spaceId) & t.importHash.equals(hash))).getSingleOrNull();
      if (exists != null) {
        skipped++;
        continue;
      }
      final income = row.amount > Decimal.zero;
      final c = await _validated(
        TransactionDraft(
          type: income ? TxType.income : TxType.expense,
          accountId: accountId,
          amount: Money(row.amount.abs(), account.currency),
          categoryId: income ? otherIncome : otherExpense,
          description: row.description.length > 200 ? row.description.substring(0, 200) : row.description,
          occurredAt: row.date,
        ),
      );
      await _db.into(_db.transactions).insert(c.copyWith(id: Value(newId()), importHash: Value(hash)));
      imported++;
    }
    return (imported, skipped);
  });

  // ─────────────────────────── Etiquetas ─────────────────────────

  static List<String> _normalizeTags(List<String> raw) {
    final seen = <String>{};
    final out = <String>[];
    for (final t in raw) {
      final n = t.trim().replaceAll(RegExp(r'^#'), '');
      if (n.isEmpty) continue;
      if (n.length > 30) throw const ValidationFailure('Cada etiqueta puede tener máximo 30 caracteres.');
      if (seen.add(n.toLowerCase())) out.add(n);
    }
    if (out.length > 10) throw const ValidationFailure('Máximo 10 etiquetas por movimiento.');
    return out;
  }

  Future<void> _setTags(String txId, List<String> raw) async {
    final names = _normalizeTags(raw);
    await (_db.delete(_db.transactionTags)..where((t) => t.transactionId.equals(txId))).go();
    for (final name in names) {
      final existing = await _db
          .customSelect(
            'SELECT id FROM tags WHERE space_id = ? AND lower(name) = lower(?)',
            variables: [Variable.withString(spaceId), Variable.withString(name)],
          )
          .getSingleOrNull();
      final tagId = existing?.read<String>('id') ?? newId();
      if (existing == null) {
        await _db.into(_db.tags).insert(TagsCompanion.insert(id: Value(tagId), spaceId: spaceId, name: name));
      }
      await _db.into(_db.transactionTags).insert(TransactionTagsCompanion.insert(transactionId: txId, tagId: tagId));
    }
    // Etiquetas sin uso se eliminan para no acumular basura.
    await _db.customUpdate(
      'DELETE FROM tags WHERE space_id = ? AND id NOT IN (SELECT tag_id FROM transaction_tags)',
      variables: [Variable.withString(spaceId)],
      updates: {_db.tags},
      updateKind: UpdateKind.delete,
    );
  }

  @override
  Stream<List<String>> watchTagNames() => _db
      .customSelect(
        'SELECT g.name FROM tags g WHERE g.space_id = ? ORDER BY lower(g.name)',
        variables: [Variable.withString(spaceId)],
        readsFrom: {_db.tags},
      )
      .map((r) => r.read<String>('name'))
      .watch();

  // ──────────────────────── Presupuestos ─────────────────────────

  @override
  Stream<List<Budget>> watchBudgets(DateTime month, String currency) {
    final from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1);
    return _db
        .customSelect(
          'SELECT b.id, b.category_id, b.limit_minor, c.name AS category_name, c.icon AS category_icon, '
          "(SELECT COALESCE(SUM(CASE WHEN t.type = 'refund' THEN -t.amount_minor ELSE t.amount_minor END), 0) "
          'FROM transactions t WHERE t.space_id = b.space_id AND t.deleted_at IS NULL '
          "AND t.status = 'cleared' AND t.currency = b.currency "
          "AND t.type IN ('expense', 'debt_payment', 'refund') "
          'AND t.occurred_at >= ? AND t.occurred_at < ? '
          'AND (b.category_id IS NULL OR t.category_id = b.category_id)) AS spent_minor '
          'FROM budgets b LEFT JOIN categories c ON c.id = b.category_id '
          'WHERE b.space_id = ? AND b.archived = 0 AND b.currency = ? '
          'ORDER BY b.category_id IS NOT NULL, c.name',
          variables: [
            Variable.withDateTime(from),
            Variable.withDateTime(to),
            Variable.withString(spaceId),
            Variable.withString(currency),
          ],
          readsFrom: {_db.budgets, _db.transactions, _db.categories},
        )
        .map(
          (r) => Budget(
            id: r.read<String>('id'),
            categoryId: r.readNullable<String>('category_id'),
            categoryName: r.readNullable<String>('category_name'),
            categoryIcon: r.readNullable<String>('category_icon'),
            limit: Money.fromMinor(r.read<int>('limit_minor'), currency),
            spent: Money.fromMinor(r.read<int>('spent_minor'), currency),
          ),
        )
        .watch();
  }

  @override
  Future<Result<void>> saveBudget(BudgetDraft draft, {String? id}) => _guard(() async {
    if (draft.limit.minor <= 0) throw const ValidationFailure('El límite debe ser mayor que cero.', field: 'limit');
    if (draft.categoryId != null) {
      final cat = await (_db.select(_db.categories)..where((c) => c.id.equals(draft.categoryId!))).getSingleOrNull();
      if (cat == null || cat.kind != 'expense') throw const ValidationFailure('Elige una categoría de gasto.');
    }
    final dup = await _db
        .customSelect(
          "SELECT id FROM budgets WHERE space_id = ? AND archived = 0 AND coalesce(category_id, '') = ? AND id <> ?",
          variables: [
            Variable.withString(spaceId),
            Variable.withString(draft.categoryId ?? ''),
            Variable.withString(id ?? ''),
          ],
        )
        .get();
    if (dup.isNotEmpty) throw const ConflictFailure('Ya tienes un presupuesto para esa categoría.');
    final companion = BudgetsCompanion(
      categoryId: Value(draft.categoryId),
      currency: Value(draft.limit.currency),
      limitMinor: Value(draft.limit.minor),
    );
    if (id == null) {
      await _db.into(_db.budgets).insert(companion.copyWith(spaceId: Value(spaceId)));
    } else {
      final n = await (_db.update(
        _db.budgets,
      )..where((b) => b.id.equals(id) & b.spaceId.equals(spaceId))).write(companion);
      if (n == 0) throw const NotFoundFailure('El presupuesto no existe.');
    }
  });

  @override
  Future<Result<void>> archiveBudget(String id) => _guard(() async {
    final n = await (_db.update(
      _db.budgets,
    )..where((b) => b.id.equals(id) & b.spaceId.equals(spaceId))).write(const BudgetsCompanion(archived: Value(true)));
    if (n == 0) throw const NotFoundFailure('El presupuesto no existe.');
  });

  // ─────────────────────────── Resumen ───────────────────────────

  @override
  Stream<MonthSummary> watchMonthSummary(DateTime month, String baseCurrency) {
    final from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1);
    final totals = _db
        .customSelect(
          'SELECT '
          "COALESCE(SUM(CASE WHEN type = 'income' THEN amount_minor END), 0) AS income, "
          "COALESCE(SUM(CASE WHEN type IN ('expense', 'debt_payment') THEN amount_minor END), 0) "
          "- COALESCE(SUM(CASE WHEN type = 'refund' THEN amount_minor END), 0) AS expenses "
          'FROM transactions WHERE space_id = ? AND deleted_at IS NULL AND status = ? '
          'AND currency = ? AND occurred_at >= ? AND occurred_at < ?',
          variables: [
            Variable.withString(spaceId),
            Variable.withString('cleared'),
            Variable.withString(baseCurrency),
            Variable.withDateTime(from),
            Variable.withDateTime(to),
          ],
          readsFrom: {_db.transactions},
        )
        .watchSingle();

    final categories = _db
        .customSelect(
          'SELECT c.name, c.icon, '
          "SUM(CASE WHEN t.type = 'refund' THEN -t.amount_minor ELSE t.amount_minor END) AS total "
          'FROM transactions t JOIN categories c ON c.id = t.category_id '
          "WHERE t.space_id = ? AND t.deleted_at IS NULL AND t.status = 'cleared' AND t.currency = ? "
          "AND t.type IN ('expense', 'debt_payment', 'refund') AND t.occurred_at >= ? AND t.occurred_at < ? "
          'GROUP BY c.id HAVING total > 0 ORDER BY total DESC LIMIT 5',
          variables: [
            Variable.withString(spaceId),
            Variable.withString(baseCurrency),
            Variable.withDateTime(from),
            Variable.withDateTime(to),
          ],
          readsFrom: {_db.transactions, _db.categories},
        )
        .watch();

    return _combine3(totals, categories, watchAccounts(), (t, cats, accounts) {
      var netWorth = Money.zero(baseCurrency);
      var available = Money.zero(baseCurrency);
      final excluded = <String>{};
      for (final a in accounts) {
        if (a.currency != baseCurrency) {
          excluded.add(a.currency);
          continue;
        }
        netWorth += a.balance;
        if (a.type.isLiquid && !a.balance.isNegative) available += a.balance;
      }
      return MonthSummary(
        income: Money.fromMinor(t.read<int>('income'), baseCurrency),
        expenses: Money.fromMinor(t.read<int>('expenses'), baseCurrency),
        netWorth: netWorth,
        available: available,
        topCategories: [
          for (final c in cats)
            (c.read<String>('name'), c.read<String>('icon'), Money.fromMinor(c.read<int>('total'), baseCurrency)),
        ],
        excludedCurrencies: excluded,
      );
    });
  }

  @override
  Stream<List<MonthPoint>> watchMonthlySeries(DateTime until, String baseCurrency, {int months = 12}) {
    const ym = "strftime('%Y-%m', t.occurred_at, 'unixepoch', 'localtime')";
    const live = "t.deleted_at IS NULL AND t.status = 'cleared' AND t.space_id = ?";
    final flows = _db
        .customSelect(
          'SELECT ym, SUM(inc) AS income, SUM(exp) AS expenses, SUM(delta) AS delta FROM ('
          'SELECT $ym AS ym, '
          "CASE WHEN t.type = 'income' THEN t.amount_minor ELSE 0 END AS inc, "
          "CASE WHEN t.type IN ('expense', 'debt_payment') THEN t.amount_minor "
          "WHEN t.type = 'refund' THEN -t.amount_minor ELSE 0 END AS exp, "
          "CASE WHEN t.type IN ('income', 'refund', 'adjustment') THEN t.amount_minor ELSE -t.amount_minor END AS delta "
          'FROM transactions t JOIN accounts a ON a.id = t.account_id '
          "WHERE a.currency = ? AND a.status = 'active' AND $live "
          'UNION ALL '
          'SELECT $ym AS ym, 0, 0, COALESCE(t.destination_amount_minor, t.amount_minor) '
          'FROM transactions t JOIN accounts a ON a.id = t.destination_account_id '
          "WHERE a.currency = ? AND a.status = 'active' AND $live"
          ') GROUP BY ym ORDER BY ym',
          variables: [
            Variable.withString(baseCurrency),
            Variable.withString(spaceId),
            Variable.withString(baseCurrency),
            Variable.withString(spaceId),
          ],
          readsFrom: {_db.transactions, _db.accounts},
        )
        .watch();
    final opening = _db
        .customSelect(
          "SELECT COALESCE(SUM(opening_balance_minor), 0) AS o FROM accounts WHERE space_id = ? AND currency = ? AND status = 'active'",
          variables: [Variable.withString(spaceId), Variable.withString(baseCurrency)],
          readsFrom: {_db.accounts},
        )
        .watchSingle();

    return _combine3(flows, opening, Stream.value(null), (rows, o, _) {
      final byMonth = {for (final r in rows) r.read<String>('ym'): r};
      final first = DateTime(until.year, until.month - months + 1);
      String key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
      // Patrimonio acumulado: saldo inicial + todo lo anterior a la ventana.
      var running = o.read<int>('o');
      for (final r in rows) {
        if (r.read<String>('ym').compareTo(key(first)) < 0) running += r.read<int>('delta');
      }
      final out = <MonthPoint>[];
      for (var i = 0; i < months; i++) {
        final m = DateTime(first.year, first.month + i);
        final r = byMonth[key(m)];
        running += r?.read<int>('delta') ?? 0;
        out.add(
          MonthPoint(
            month: m,
            income: Money.fromMinor(r?.read<int>('income') ?? 0, baseCurrency),
            expenses: Money.fromMinor(r?.read<int>('expenses') ?? 0, baseCurrency),
            netWorth: Money.fromMinor(running, baseCurrency),
          ),
        );
      }
      return out;
    });
  }

  // ─────────────────────────── Utilidades ────────────────────────

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Ok(await _db.transaction(action));
    } on Failure catch (f) {
      return Err(f);
    } catch (e) {
      if (e.toString().contains('constraint failed')) {
        return Err(UnexpectedFailure('Datos inconsistentes: no se guardó nada.', e));
      }
      return Err(UnexpectedFailure('No se pudo guardar. Inténtalo de nuevo.', e));
    }
  }
}

/// Combina tres streams emitiendo cuando todos tienen al menos un valor.
Stream<R> _combine3<A, B, C, R>(Stream<A> a, Stream<B> b, Stream<C> c, R Function(A, B, C) f) async* {
  A? va;
  B? vb;
  C? vc;
  var ha = false, hb = false, hc = false;
  final controller = StreamController<R>();
  void emit() {
    if (ha && hb && hc) controller.add(f(va as A, vb as B, vc as C));
  }

  final subs = [
    a.listen((v) {
      va = v;
      ha = true;
      emit();
    }, onError: controller.addError),
    b.listen((v) {
      vb = v;
      hb = true;
      emit();
    }, onError: controller.addError),
    c.listen((v) {
      vc = v;
      hc = true;
      emit();
    }, onError: controller.addError),
  ];
  try {
    yield* controller.stream;
  } finally {
    for (final s in subs) {
      await s.cancel();
    }
    await controller.close();
  }
}
