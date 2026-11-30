import '../../../core/error/failure.dart';
import '../../importing/domain/importers.dart';
import 'finance_models.dart';

class TransactionFilter {
  const TransactionFilter({this.query = '', this.type, this.accountId, this.from, this.to});
  final String query;
  final TxType? type;
  final String? accountId;
  final DateTime? from;
  final DateTime? to;

  TransactionFilter copyWith({String? query, TxType? type, bool clearType = false}) => TransactionFilter(
    query: query ?? this.query,
    type: clearType ? null : (type ?? this.type),
    accountId: accountId,
    from: from,
    to: to,
  );
}

/// Contrato del núcleo financiero. Hoy lo implementa SQLite local; mañana un repositorio con sincronización.
abstract interface class FinanceRepository {
  Stream<List<Account>> watchAccounts({bool includeArchived = false});
  Future<Result<Account>> createAccount(AccountDraft draft);
  Future<Result<void>> updateAccount(String id, AccountDraft draft);
  Future<Result<void>> setAccountArchived(String id, bool archived);

  Stream<List<Category>> watchCategories();
  Future<Result<Category>> createCategory(CategoryKind kind, String name);
  Future<Result<void>> archiveCategory(String id);

  Stream<List<String>> watchTagNames();

  Stream<List<Budget>> watchBudgets(DateTime month, String currency);
  Future<Result<void>> saveBudget(BudgetDraft draft, {String? id});
  Future<Result<void>> archiveBudget(String id);

  Stream<List<FinTransaction>> watchTransactions(TransactionFilter filter);
  Future<Result<String>> createTransaction(TransactionDraft draft);
  Future<Result<void>> updateTransaction(String id, TransactionDraft draft);
  Future<Result<void>> deleteTransaction(String id);
  Future<Result<void>> restoreTransaction(String id);

  /// Importa filas revisadas de un extracto. Omite las ya importadas antes (misma huella).
  /// Devuelve (importadas, omitidas por duplicado).
  Future<Result<(int, int)>> importRows(String accountId, List<ImportRow> rows);

  Stream<MonthSummary> watchMonthSummary(DateTime month, String baseCurrency);

  /// Últimos [months] meses hasta [until] (incluido), del más antiguo al más reciente.
  Stream<List<MonthPoint>> watchMonthlySeries(DateTime until, String baseCurrency, {int months = 12});
}
