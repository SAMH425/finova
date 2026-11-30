import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:finova/core/error/failure.dart';
import 'package:finova/core/money/money.dart';
import 'package:finova/data/local/database.dart';
import 'package:finova/data/local/local_finance_repository.dart';
import 'package:finova/data/local/local_profile_repository.dart';
import 'package:finova/features/finance/domain/finance_models.dart';
import 'package:finova/features/finance/domain/finance_repository.dart';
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
  late LocalFinanceRepository repo;
  late String bank, savings, card;
  late String food, salary;

  setUp(() async {
    db = FinovaDatabase(NativeDatabase.memory());
    repo = LocalFinanceRepository(db);
    bank = ok(
      await repo.createAccount(
        AccountDraft(name: 'Bancolombia', type: AccountType.bank, currency: 'COP', openingBalance: cop(1000000)),
      ),
    ).id;
    savings = ok(
      await repo.createAccount(
        AccountDraft(name: 'Ahorros', type: AccountType.savings, currency: 'COP', openingBalance: cop(0)),
      ),
    ).id;
    card = ok(
      await repo.createAccount(
        AccountDraft(
          name: 'Visa',
          type: AccountType.creditCard,
          currency: 'COP',
          openingBalance: cop(0),
          creditLimit: cop(5000000),
          statementDay: 15,
          paymentDueDay: 30,
        ),
      ),
    ).id;
    final cats = await repo.watchCategories().first;
    food = cats.firstWhere((c) => c.name == 'Alimentación').id;
    salary = cats.firstWhere((c) => c.name == 'Salario').id;
  });

  tearDown(() => db.close());

  TransactionDraft draft(TxType type, String account, num amount, {String? dest, String? cat, DateTime? at}) =>
      TransactionDraft(
        type: type,
        accountId: account,
        destinationAccountId: dest,
        amount: cop(amount),
        categoryId: cat,
        occurredAt: at ?? DateTime(2026, 11, 15),
      );

  Future<Map<String, Account>> balances() async => {for (final a in await repo.watchAccounts().first) a.id: a};

  test('la BD nueva trae las 16 categorías del sistema y el espacio personal', () async {
    expect(await repo.watchCategories().first, hasLength(16));
    expect(await db.select(db.financialSpaces).get(), hasLength(1));
  });

  test('saldos: ingreso, gasto, transferencia y tarjeta (espejo de las pruebas SQL)', () async {
    ok(await repo.createTransaction(draft(TxType.income, bank, 4000000, cat: salary)));
    ok(await repo.createTransaction(draft(TxType.expense, bank, 300000, cat: food)));
    ok(await repo.createTransaction(draft(TxType.transfer, bank, 500000, dest: savings)));
    ok(await repo.createTransaction(draft(TxType.expense, card, 1200000, cat: food)));

    final b = await balances();
    expect(b[bank]!.balance, cop(4200000));
    expect(b[savings]!.balance, cop(500000));
    expect(b[card]!.balance, cop(-1200000));
    expect(b[card]!.usedCredit, cop(1200000));
    expect(b[card]!.availableCredit, cop(3800000));
  });

  test('resumen del mes: transferencias no son ingreso ni gasto; cupo no es dinero disponible', () async {
    ok(await repo.createTransaction(draft(TxType.income, bank, 4000000, cat: salary)));
    ok(await repo.createTransaction(draft(TxType.expense, bank, 300000, cat: food)));
    ok(await repo.createTransaction(draft(TxType.transfer, bank, 500000, dest: savings)));
    ok(await repo.createTransaction(draft(TxType.expense, card, 1200000, cat: food)));
    ok(await repo.createTransaction(draft(TxType.expense, bank, 99, cat: food, at: DateTime(2026, 10, 31, 23, 59))));

    final s = await repo.watchMonthSummary(DateTime(2026, 11, 20), 'COP').first;
    expect(s.income, cop(4000000));
    expect(s.expenses, cop(1500000), reason: 'excluye transferencia y el gasto de octubre');
    expect(s.available, cop(4700000 - 99), reason: 'banco + ahorros; la tarjeta no suma');
    expect(s.netWorth, cop(4200000 - 99 + 500000 - 1200000));
    expect(s.topCategories.single.$3, cop(1500000));
  });

  test('reembolso reduce los gastos del mes', () async {
    ok(await repo.createTransaction(draft(TxType.expense, bank, 100000, cat: food)));
    ok(await repo.createTransaction(draft(TxType.refund, bank, 30000, cat: food)));
    final s = await repo.watchMonthSummary(DateTime(2026, 11, 1), 'COP').first;
    expect(s.expenses, cop(70000));
    expect((await balances())[bank]!.balance, cop(1000000 - 70000));
  });

  test('validaciones de negocio', () async {
    expect(err(await repo.createTransaction(draft(TxType.expense, bank, 0, cat: food))), isA<ValidationFailure>());
    expect(err(await repo.createTransaction(draft(TxType.expense, bank, -5, cat: food))), isA<ValidationFailure>());
    expect(
      err(await repo.createTransaction(draft(TxType.income, bank, 5, cat: food))).message,
      contains('incompatible'),
    );
    expect(err(await repo.createTransaction(draft(TxType.transfer, bank, 5, dest: bank))), isA<ValidationFailure>());
    expect(err(await repo.createTransaction(draft(TxType.transfer, bank, 5))), isA<ValidationFailure>());
    expect(
      err(await repo.createTransaction(draft(TxType.transfer, bank, 5, dest: savings, cat: food))),
      isA<ValidationFailure>(),
    );
    expect(
      err(
        await repo.createTransaction(
          TransactionDraft(
            type: TxType.expense,
            accountId: bank,
            amount: Money(Decimal.one, 'USD'),
            occurredAt: DateTime(2026),
          ),
        ),
      ).message,
      contains('no coincide'),
    );
    expect(err(await repo.createTransaction(draft(TxType.expense, 'no-existe', 5))), isA<NotFoundFailure>());
    expect(await repo.watchTransactions(const TransactionFilter()).first, isEmpty, reason: 'nada inválido se guardó');
  });

  test('transferencia entre monedas exige el importe de destino', () async {
    final usd = ok(
      await repo.createAccount(
        AccountDraft(name: 'USD', type: AccountType.bank, currency: 'USD', openingBalance: Money.zero('USD')),
      ),
    ).id;
    expect(
      err(await repo.createTransaction(draft(TxType.transfer, bank, 400000, dest: usd))).message,
      contains('destino'),
    );
    ok(
      await repo.createTransaction(
        TransactionDraft(
          type: TxType.transfer,
          accountId: bank,
          destinationAccountId: usd,
          amount: cop(400000),
          destinationAmount: Money(Decimal.parse('100'), 'USD'),
          occurredAt: DateTime(2026, 11, 2),
        ),
      ),
    );
    final b = await balances();
    expect(b[usd]!.balance, Money(Decimal.parse('100'), 'USD'));
    expect(b[bank]!.balance, cop(600000));
    final s = await repo.watchMonthSummary(DateTime(2026, 11, 2), 'COP').first;
    expect(s.excludedCurrencies, {'USD'});
  });

  test('eliminar es reversible y saca el movimiento de saldos y listas', () async {
    final id = ok(await repo.createTransaction(draft(TxType.expense, bank, 50000, cat: food)));
    ok(await repo.deleteTransaction(id));
    expect((await balances())[bank]!.balance, cop(1000000));
    expect(await repo.watchTransactions(const TransactionFilter()).first, isEmpty);
    ok(await repo.restoreTransaction(id));
    expect((await balances())[bank]!.balance, cop(950000));
  });

  test('editar recalcula saldos', () async {
    final id = ok(await repo.createTransaction(draft(TxType.expense, bank, 50000, cat: food)));
    ok(await repo.updateTransaction(id, draft(TxType.expense, savings, 20000, cat: food)));
    final b = await balances();
    expect(b[bank]!.balance, cop(1000000));
    expect(b[savings]!.balance, cop(-20000));
  });

  test('búsqueda y filtros', () async {
    ok(await repo.createTransaction(draft(TxType.expense, bank, 1, cat: food).copyWithDescription('Mercado D1')));
    ok(await repo.createTransaction(draft(TxType.income, bank, 2, cat: salary)));
    ok(await repo.createTransaction(draft(TxType.transfer, bank, 3, dest: savings)));
    expect(await repo.watchTransactions(const TransactionFilter(query: 'merc')).first, hasLength(1));
    expect(
      await repo.watchTransactions(const TransactionFilter(query: 'alimen')).first,
      hasLength(1),
      reason: 'busca por categoría',
    );
    expect(
      await repo.watchTransactions(const TransactionFilter(query: '100%')).first,
      isEmpty,
      reason: 'comodines escapados',
    );
    expect(await repo.watchTransactions(const TransactionFilter(type: TxType.income)).first, hasLength(1));
    expect(await repo.watchTransactions(TransactionFilter(accountId: savings)).first, hasLength(1));
  });

  test('cuentas: reglas de tarjeta, moneda bloqueada con movimientos, archivado', () async {
    expect(
      err(
        await repo.createAccount(
          AccountDraft(name: 'X', type: AccountType.bank, currency: 'COP', openingBalance: cop(0), creditLimit: cop(1)),
        ),
      ),
      isA<ValidationFailure>(),
    );
    expect(
      err(
        await repo.createAccount(
          AccountDraft(name: ' ', type: AccountType.cash, currency: 'COP', openingBalance: cop(0)),
        ),
      ),
      isA<ValidationFailure>(),
    );
    ok(await repo.createTransaction(draft(TxType.expense, bank, 1, cat: food)));
    expect(
      err(
        await repo.updateAccount(
          bank,
          AccountDraft(name: 'B', type: AccountType.bank, currency: 'USD', openingBalance: Money.zero('USD')),
        ),
      ).message,
      contains('moneda'),
    );
    ok(await repo.setAccountArchived(bank, true));
    expect((await balances()).containsKey(bank), isFalse);
    final s = await repo.watchMonthSummary(DateTime(2026, 11), 'COP').first;
    expect(s.netWorth, cop(0), reason: 'cuenta archivada no suma al patrimonio');
  });

  test('categorías personalizadas sin duplicados', () async {
    ok(await repo.createCategory(CategoryKind.expense, 'Mascotas'));
    expect(err(await repo.createCategory(CategoryKind.expense, 'mascotas')), isA<ConflictFailure>());
    expect(err(await repo.createCategory(CategoryKind.expense, 'alimentación')), isA<ConflictFailure>());
    expect(await repo.watchCategories().first, hasLength(17));
  });

  test('perfil: configuración inicial y borrado total', () async {
    final profiles = LocalProfileRepository(db);
    expect((await profiles.watch().first).onboarded, isFalse);
    expect(
      err(await profiles.completeOnboarding(displayName: ' ', currency: 'COP', timezone: 'America/Bogota')),
      isA<ValidationFailure>(),
    );
    ok(await profiles.completeOnboarding(displayName: 'Ana', currency: 'COP', timezone: 'America/Bogota'));
    expect((await profiles.watch().first).onboarded, isTrue);
    ok(await repo.createTransaction(draft(TxType.expense, bank, 1, cat: food)));
    ok(await profiles.eraseAll());
    expect((await profiles.watch().first).onboarded, isFalse);
    expect(await repo.watchAccounts(includeArchived: true).first, isEmpty);
    expect(await repo.watchCategories().first, hasLength(16), reason: 'las del sistema se conservan');
  });
}

extension on TransactionDraft {
  TransactionDraft copyWithDescription(String d) => TransactionDraft(
    type: type,
    accountId: accountId,
    destinationAccountId: destinationAccountId,
    amount: amount,
    categoryId: categoryId,
    description: d,
    occurredAt: occurredAt,
  );
}
