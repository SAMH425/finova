import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:finova/core/error/failure.dart';
import 'package:finova/core/export/report_export.dart';
import 'package:finova/core/money/money.dart';
import 'package:finova/data/local/backup_service.dart';
import 'package:finova/data/local/database.dart';
import 'package:finova/data/local/local_finance_repository.dart';
import 'package:finova/data/local/local_wealth_repository.dart';
import 'package:finova/features/finance/domain/finance_models.dart';
import 'package:finova/features/finance/domain/finance_repository.dart';
import 'package:finova/features/importing/domain/importers.dart';
import 'package:finova/features/reports/reports_screen.dart';
import 'package:finova/features/wealth/domain/wealth_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Money cop(num v) => Money(Decimal.parse(v.toString()), 'COP');
Decimal d(String s) => Decimal.parse(s);

T ok<T>(Result<T> r) => switch (r) {
  Ok(:final value) => value,
  Err(:final failure) => throw TestFailure('Se esperaba Ok y llegó $failure'),
};

void main() {
  setUpAll(() => initializeDateFormatting('es_CO'));

  group('CSV de bancos', () {
    test('Bancolombia-like: ";" con valor con signo y formato es-CO', () {
      const csv = 'FECHA;DESCRIPCIÓN;VALOR\n15/11/2026;COMPRA EXITO;-120.500,00\n16/11/2026;PAGO NOMINA;3.500.000\n';
      final r = CsvImporter.parse(csv);
      expect(r.errors, isEmpty);
      expect(r.rows.map((x) => x.amount), [d('-120500'), d('3500000')]);
      expect(r.rows.first.date, DateTime(2026, 11, 15));
      expect(r.rows.first.description, 'COMPRA EXITO');
    });

    test('débito y crédito en columnas separadas, "," y fecha ISO, comillas', () {
      const csv =
          'Date,Description,Debit,Credit\n2026-11-01,"Uber, viaje",25000,\n2026-11-02,Transferencia recibida,,100000\n';
      final r = CsvImporter.parse(csv);
      expect(r.rows.map((x) => x.amount), [d('-25000'), d('100000')]);
      expect(r.rows.first.description, 'Uber, viaje');
    });

    test('formatos de importe', () {
      expect(CsvImporter.parseAmount(r'$ 300.000'), d('300000'));
      expect(CsvImporter.parseAmount('1,234.56'), d('1234.56'));
      expect(CsvImporter.parseAmount('(5.000)'), d('-5000'));
      expect(CsvImporter.parseAmount('5000-'), d('-5000'));
      expect(CsvImporter.parseAmount('abc'), isNull);
    });

    test('fechas válidas e inválidas', () {
      expect(CsvImporter.parseDate('31/12/26'), DateTime(2026, 12, 31));
      expect(CsvImporter.parseDate('2026/02/30'), isNull);
      expect(CsvImporter.parseDate('13/13/2026'), isNull);
    });

    test('errores claros', () {
      expect(CsvImporter.parse('').errors, isNotEmpty);
      expect(CsvImporter.parse('a;b\n1;2').errors.single, contains('fecha'));
      final r = CsvImporter.parse('fecha;valor\nxx;1\n01/01/2026;5');
      expect(r.rows, hasLength(1));
      expect(r.errors.single, contains('Línea 2'));
    });
  });

  group('lector de facturas', () {
    test('extrae comercio, fecha, total, IVA y categoría sugerida', () {
      const text = '''
SUPERMERCADO EXITO LAURELES
NIT 890.900.608-9
Fecha: 14/11/2026 10:32
ARROZ 1KG            4.500
LECHE                3.900
SUBTOTAL            21.008
IVA 19%              3.992
TOTAL               25.000
''';
      final r = ReceiptParser.parse(text);
      expect(r.merchant, 'Supermercado Exito Laureles');
      expect(r.date, DateTime(2026, 11, 14));
      expect(r.total, d('25000'));
      expect(r.tax, d('3992'));
      expect(r.categoryKey, 'expense.food');
    });

    test('sin total identificable deja el campo vacío (no inventa)', () {
      final r = ReceiptParser.parse('Gracias por su compra\nVuelva pronto');
      expect(r.total, isNull);
      expect(r.date, isNull);
    });
  });

  group('importación y reportes', () {
    late FinovaDatabase db;
    late LocalFinanceRepository repo;
    late String bank;
    setUp(() async {
      db = FinovaDatabase(NativeDatabase.memory());
      repo = LocalFinanceRepository(db);
      bank = ok(
        await repo.createAccount(
          AccountDraft(name: 'Banco', type: AccountType.bank, currency: 'COP', openingBalance: cop(0)),
        ),
      ).id;
    });
    tearDown(() => db.close());

    test('importar dos veces el mismo extracto no duplica', () async {
      const csv = 'fecha;descripcion;valor\n01/11/2026;Mercado;-50.000\n02/11/2026;Sueldo;1.000.000\n';
      final rows = CsvImporter.parse(csv).rows;
      expect(ok(await repo.importRows(bank, rows)), (2, 0));
      expect(ok(await repo.importRows(bank, rows)), (0, 2));
      final acc = (await repo.watchAccounts().first).single;
      expect(acc.balance, cop(950000));
      final txs = await repo.watchTransactions(const TransactionFilter()).first;
      expect(txs.map((t) => t.categoryName).toSet(), {'Otros'});
    });

    test('CSV, Excel y PDF del periodo', () async {
      final cats = await repo.watchCategories().first;
      final food = cats.firstWhere((c) => c.name == 'Alimentación').id;
      ok(
        await repo.createTransaction(
          TransactionDraft(
            type: TxType.expense,
            accountId: bank,
            amount: cop(12500.5),
            categoryId: food,
            description: 'Café; "especial" <A&B>',
            occurredAt: DateTime(2026, 11, 3),
          ),
        ),
      );
      final (from, to) = periodRange(ReportPeriod.month, DateTime(2026, 11, 20));
      final data = ReportData(
        title: 'Noviembre',
        from: from,
        to: to,
        currency: 'COP',
        transactions: await repo.watchTransactions(TransactionFilter(from: from, to: to)).first,
      );
      expect(data.expenses, cop(12500.5));
      expect(data.byCategory.single.$1, 'Alimentación');

      final csv = utf8.decode(exportCsv(data).sublist(3));
      expect(csv.split('\r\n').first, startsWith('Fecha;Tipo;Cuenta'));
      expect(csv, contains('"Café; ""especial"" <A&B>"'));
      expect(csv, contains('-12500.5'));

      final zip = ZipDecoder().decodeBytes(exportXlsx(data));
      final names = zip.files.map((f) => f.name).toSet();
      expect(
        names,
        containsAll(['[Content_Types].xml', 'xl/workbook.xml', 'xl/worksheets/sheet1.xml', 'xl/worksheets/sheet2.xml']),
      );
      final sheet1 = utf8.decode(
        zip.files.firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml').content as List<int>,
      );
      expect(sheet1, contains('Café; "especial" &lt;A&amp;B&gt;'));
      expect(sheet1, contains('<v>-12500.5</v>'));

      final pdf = await exportPdf(data);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    });

    test('rangos de periodos', () {
      final now = DateTime(2026, 11, 26); // jueves
      expect(periodRange(ReportPeriod.week, now), (DateTime(2026, 11, 23), DateTime(2026, 11, 30)));
      expect(periodRange(ReportPeriod.lastMonth, now), (DateTime(2026, 10), DateTime(2026, 11)));
      expect(periodRange(ReportPeriod.year, now).$2, DateTime(2027));
    });
  });

  group('inversiones', () {
    late FinovaDatabase db;
    late LocalWealthRepository repo;
    setUp(() {
      db = FinovaDatabase(NativeDatabase.memory());
      repo = LocalWealthRepository(db);
    });
    tearDown(() => db.close());

    test('sin valorar = capital invertido y marcado como estimado; la última valoración manda', () async {
      final id = ok(
        await repo.saveAsset(
          AssetDraft(name: 'ETF S&P', type: AssetType.etf, invested: cop(1000000), quantity: d('2.5'), symbol: 'voo'),
        ),
      );
      var a = (await repo.watchAssets().first).single;
      expect(a.currentValue, cop(1000000));
      expect(a.estimated, isTrue);
      expect(a.symbol, 'VOO');
      ok(await repo.addValuation(id, cop(1100000), at: DateTime(2026, 11, 1)));
      ok(await repo.addValuation(id, cop(1200000), estimated: true, at: DateTime(2026, 11, 20)));
      a = (await repo.watchAssets().first).single;
      expect(a.currentValue, cop(1200000));
      expect(a.estimated, isTrue);
      expect(a.gain, cop(200000));
      expect(a.returnRate, closeTo(0.2, 1e-9));
      expect(a.quantity, d('2.5'));
    });

    test('validaciones y copia de seguridad', () async {
      expect(
        ok(await repo.saveAsset(AssetDraft(name: 'CDT', type: AssetType.deposit, invested: cop(500)))),
        isNotEmpty,
      );
      final r = await repo.addValuation('no-existe', cop(1));
      expect(r, isA<Err<void>>());
      final json = await BackupService(db).exportJson();
      await db.delete(db.investmentAssets).go();
      ok(await BackupService(db).importJson(json));
      expect((await repo.watchAssets().first).single.name, 'CDT');
    });

    test('patrimonio neto: activos − pasivos, tarjetas no se cuentan dos veces', () {
      final w = WealthSummary(
        accounts: cop(1000),
        investments: cop(500),
        receivables: cop(100),
        liabilities: cop(300),
        hasEstimates: false,
        excludedCurrencies: const {},
      );
      expect(w.netWorth, cop(1300));
    });
  });
}
