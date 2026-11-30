import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/error/failure.dart';
import 'database.dart';

/// Copia de seguridad completa en JSON. Sirve para no perder datos al desinstalar
/// y para pasar los datos del celular al PC (o al revés) manualmente.
/// El PIN y los ajustes de seguridad nunca se exportan.
class BackupService {
  BackupService(this._db);
  final FinovaDatabase _db;

  static const app = 'finova';
  static const formatVersion = 1;

  Future<String> exportJson() async {
    final profile = await _db.select(_db.localProfile).getSingle();
    final data = <String, Object?>{
      'app': app,
      'formatVersion': formatVersion,
      'schemaVersion': _db.schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'profile': {
        'displayName': profile.displayName,
        'currency': profile.currency,
        'timezone': profile.timezone,
        'theme': profile.theme,
      },
      'accounts': [for (final r in await _db.select(_db.accounts).get()) r.toJson()],
      'categories': [
        for (final r in await (_db.select(_db.categories)..where((c) => c.systemKey.isNull())).get()) r.toJson(),
      ],
      'transactions': [for (final r in await _db.select(_db.transactions).get()) r.toJson()],
      'tags': [for (final r in await _db.select(_db.tags).get()) r.toJson()],
      'transactionTags': [for (final r in await _db.select(_db.transactionTags).get()) r.toJson()],
      'budgets': [for (final r in await _db.select(_db.budgets).get()) r.toJson()],
      'reminders': [for (final r in await _db.select(_db.reminders).get()) r.toJson()],
      'reminderCompletions': [for (final r in await _db.select(_db.reminderCompletions).get()) r.toJson()],
      'debts': [for (final r in await _db.select(_db.debts).get()) r.toJson()],
      'debtPayments': [for (final r in await _db.select(_db.debtPayments).get()) r.toJson()],
      'goals': [for (final r in await _db.select(_db.savingsGoals).get()) r.toJson()],
      'goalContributions': [for (final r in await _db.select(_db.goalContributions).get()) r.toJson()],
      'assets': [for (final r in await _db.select(_db.investmentAssets).get()) r.toJson()],
      'valuations': [for (final r in await _db.select(_db.assetValuations).get()) r.toJson()],
    };
    return const JsonEncoder.withIndent(' ').convert(data);
  }

  /// Reemplaza TODOS los datos por los del archivo. Atómico: si algo falla no cambia nada.
  Future<Result<BackupSummary>> importJson(String text) async {
    final Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      data = decoded;
    } catch (_) {
      return const Err(ValidationFailure('El archivo no es una copia de FINOVA válida.'));
    }
    if (data['app'] != app) return const Err(ValidationFailure('El archivo no es una copia de FINOVA.'));
    if (data['formatVersion'] != formatVersion) {
      return const Err(
        ValidationFailure('Esta copia es de otra versión de FINOVA. Actualiza la app e inténtalo de nuevo.'),
      );
    }

    List<Map<String, dynamic>> list(String key) =>
        ((data[key] as List<dynamic>?) ?? const []).cast<Map<String, dynamic>>();

    try {
      late BackupSummary summary;
      await _db.transaction(() async {
        await _db.delete(_db.assetValuations).go();
        await _db.delete(_db.investmentAssets).go();
        await _db.delete(_db.goalContributions).go();
        await _db.delete(_db.savingsGoals).go();
        await _db.delete(_db.debtPayments).go();
        await _db.delete(_db.debts).go();
        await _db.delete(_db.reminderCompletions).go();
        await _db.delete(_db.reminders).go();
        await _db.delete(_db.transactionTags).go();
        await _db.delete(_db.tags).go();
        await _db.delete(_db.budgets).go();
        await _db.delete(_db.transactions).go();
        await _db.delete(_db.accounts).go();
        await (_db.delete(_db.categories)..where((c) => c.systemKey.isNull())).go();

        final accounts = list('accounts').map(AccountRow.fromJson).toList();
        final categories = list('categories').map(CategoryRow.fromJson).toList();
        final txs = list('transactions').map(TransactionRow.fromJson).toList();
        final tags = list('tags').map(TagRow.fromJson).toList();
        final txTags = list('transactionTags').map(TransactionTagRow.fromJson).toList();
        final budgets = list('budgets').map(BudgetRow.fromJson).toList();
        final reminders = list('reminders').map(ReminderRow.fromJson).toList();
        final completions = list('reminderCompletions').map(ReminderCompletionRow.fromJson).toList();
        final debts = list('debts').map(DebtRow.fromJson).toList();
        final debtPayments = list('debtPayments').map(DebtPaymentRow.fromJson).toList();
        final goals = list('goals').map(GoalRow.fromJson).toList();
        final contributions = list('goalContributions').map(GoalContributionRow.fromJson).toList();
        final assets = list('assets').map(AssetRow.fromJson).toList();
        final valuations = list('valuations').map(ValuationRow.fromJson).toList();

        await _db.batch((b) {
          b.insertAll(_db.accounts, accounts);
          b.insertAll(_db.categories, categories);
          b.insertAll(_db.transactions, txs);
          b.insertAll(_db.tags, tags);
          b.insertAll(_db.transactionTags, txTags);
          b.insertAll(_db.budgets, budgets);
          b.insertAll(_db.reminders, reminders);
          b.insertAll(_db.reminderCompletions, completions);
          b.insertAll(_db.debts, debts);
          b.insertAll(_db.debtPayments, debtPayments);
          b.insertAll(_db.savingsGoals, goals);
          b.insertAll(_db.goalContributions, contributions);
          b.insertAll(_db.investmentAssets, assets);
          b.insertAll(_db.assetValuations, valuations);
        });

        final p = data['profile'] as Map<String, dynamic>?;
        if (p != null) {
          await _db
              .update(_db.localProfile)
              .write(
                LocalProfileCompanion(
                  displayName: Value(p['displayName'] as String? ?? ''),
                  currency: Value(p['currency'] as String? ?? 'COP'),
                  timezone: Value(p['timezone'] as String? ?? 'America/Bogota'),
                  theme: Value(p['theme'] as String? ?? 'system'),
                  onboardedAt: Value(DateTime.now()),
                ),
              );
        }
        summary = BackupSummary(accounts: accounts.length, transactions: txs.length, budgets: budgets.length);
      });
      return Ok(summary);
    } catch (e) {
      return Err(UnexpectedFailure('La copia está dañada o incompleta. No se cambió nada.', e));
    }
  }
}

class BackupSummary {
  const BackupSummary({required this.accounts, required this.transactions, required this.budgets});
  final int accounts;
  final int transactions;
  final int budgets;
}
