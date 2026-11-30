import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/notifications/notification_service.dart';
import '../core/update/update_service.dart';
import '../data/local/local_planning_repository.dart';
import '../features/planning/domain/planning_models.dart';
import '../data/local/backup_service.dart';
import '../data/local/database.dart';
import '../data/local/local_finance_repository.dart';
import '../data/local/local_profile_repository.dart';
import '../features/finance/domain/finance_models.dart';
import '../features/finance/domain/finance_repository.dart';
import '../features/profile/domain/profile.dart';

/// Base de datos local. Se sobrescribe en pruebas con una base en memoria.
final databaseProvider = Provider<FinovaDatabase>((ref) {
  final db = FinovaDatabase();
  ref.onDispose(db.close);
  return db;
});

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => LocalProfileRepository(ref.watch(databaseProvider)),
);
final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => LocalFinanceRepository(ref.watch(databaseProvider)),
);

final profileProvider = StreamProvider<UserProfile>((ref) => ref.watch(profileRepositoryProvider).watch());

final baseCurrencyProvider = Provider<String>((ref) => ref.watch(profileProvider).value?.currency ?? 'COP');

final themePreferenceProvider = Provider<ThemePreference>(
  (ref) => ref.watch(profileProvider).value?.theme ?? ThemePreference.system,
);

final accountsProvider = StreamProvider<List<Account>>((ref) => ref.watch(financeRepositoryProvider).watchAccounts());

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(financeRepositoryProvider).watchCategories(),
);

/// Filtro activo de la lista de movimientos.
class TransactionFilterController extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() => const TransactionFilter();
  void set(TransactionFilter f) => state = f;
}

final transactionFilterProvider = NotifierProvider<TransactionFilterController, TransactionFilter>(
  TransactionFilterController.new,
);

final transactionsProvider = StreamProvider<List<FinTransaction>>(
  (ref) => ref.watch(financeRepositoryProvider).watchTransactions(ref.watch(transactionFilterProvider)),
);

final recentTransactionsProvider = StreamProvider<List<FinTransaction>>(
  (ref) =>
      ref.watch(financeRepositoryProvider).watchTransactions(const TransactionFilter()).map((l) => l.take(5).toList()),
);

/// Reloj inyectable (pruebas).
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final monthSummaryProvider = StreamProvider<MonthSummary>((ref) {
  final now = ref.watch(clockProvider)();
  return ref.watch(financeRepositoryProvider).watchMonthSummary(now, ref.watch(baseCurrencyProvider));
});

final budgetsProvider = StreamProvider<List<Budget>>((ref) {
  final now = ref.watch(clockProvider)();
  return ref.watch(financeRepositoryProvider).watchBudgets(now, ref.watch(baseCurrencyProvider));
});

final tagNamesProvider = StreamProvider<List<String>>((ref) => ref.watch(financeRepositoryProvider).watchTagNames());

final backupServiceProvider = Provider<BackupService>((ref) => BackupService(ref.watch(databaseProvider)));

final updateServiceProvider = Provider<UpdateService>((ref) => UpdateService());

// ─────────────────── Planificación (Fases 4 y 5) ───────────────────

final planningRepositoryProvider = Provider<LocalPlanningRepository>(
  (ref) => LocalPlanningRepository(ref.watch(databaseProvider), ref.watch(financeRepositoryProvider)),
);

final pendingRemindersProvider = StreamProvider<List<Reminder>>(
  (ref) => ref.watch(planningRepositoryProvider).watchPending(),
);

final debtsProvider = StreamProvider<List<Debt>>((ref) => ref.watch(planningRepositoryProvider).watchDebts());

final goalsProvider = StreamProvider<List<Goal>>(
  (ref) => ref.watch(planningRepositoryProvider).watchGoals(ref.watch(clockProvider)()),
);

final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService());
