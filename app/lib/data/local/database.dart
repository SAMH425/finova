import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:uuid/uuid.dart';

part 'database.g.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Perfil local (una sola fila, id = 1). Sustituye a profiles + user_settings mientras no hay servidor.
@DataClassName('LocalProfileRow')
class LocalProfile extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get displayName => text().withLength(max: 80).withDefault(const Constant(''))();
  TextColumn get currency => text().withLength(min: 3, max: 3).withDefault(const Constant('COP'))();
  TextColumn get timezone => text().withDefault(const Constant('America/Bogota'))();
  TextColumn get theme => text().withDefault(const Constant('system'))();
  DateTimeColumn get onboardedAt => dateTime().nullable()();
  // v2: bloqueo de la app (PIN guardado como hash PBKDF2 con sal) y actualizaciones.
  TextColumn get pinHash => text().nullable()();
  TextColumn get pinSalt => text().nullable()();
  BoolColumn get biometricsEnabled => boolean().withDefault(const Constant(false))();
  BoolColumn get autoUpdate => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (id = 1)'];
}

/// Espacio financiero. Hoy solo existe el personal; el compartido llega con la sincronización.
@DataClassName('SpaceRow')
class FinancialSpaces extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get kind => text()(); // personal | shared
  TextColumn get name => text().withLength(min: 1, max: 60)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('AccountRow')
class Accounts extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get institution => text().nullable()();
  TextColumn get type => text()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  IntColumn get openingBalanceMinor => integer().withDefault(const Constant(0))();
  DateTimeColumn get openedOn => dateTime().nullable()();
  IntColumn get color => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get creditLimitMinor => integer().nullable()();
  IntColumn get statementDay => integer().nullable()();
  IntColumn get paymentDueDay => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    "CHECK (type = 'credit_card' OR (credit_limit_minor IS NULL AND statement_day IS NULL AND payment_due_day IS NULL))",
    'CHECK (credit_limit_minor IS NULL OR credit_limit_minor >= 0)',
    'CHECK (statement_day IS NULL OR statement_day BETWEEN 1 AND 31)',
    'CHECK (payment_due_day IS NULL OR payment_due_day BETWEEN 1 AND 31)',
  ];
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().nullable().references(FinancialSpaces, #id)();
  TextColumn get kind => text()(); // income | expense
  TextColumn get name => text().withLength(min: 1, max: 40)();
  TextColumn get icon => text().withDefault(const Constant('more'))();
  TextColumn get systemKey => text().nullable().unique()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TransactionRow')
class Transactions extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get type => text()();
  TextColumn get accountId => text().references(Accounts, #id)();
  TextColumn get destinationAccountId => text().nullable().references(Accounts, #id)();
  IntColumn get amountMinor => integer()();
  IntColumn get destinationAmountMinor => integer().nullable()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get occurredAt => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get status => text().withDefault(const Constant('cleared'))();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  // v4: huella de importación CSV (evita importar dos veces el mismo movimiento).
  TextColumn get importHash => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    "CHECK (CASE WHEN type = 'adjustment' THEN amount_minor <> 0 ELSE amount_minor > 0 END)",
    "CHECK ((type = 'transfer') = (destination_account_id IS NOT NULL))",
    'CHECK (destination_account_id IS NULL OR destination_account_id <> account_id)',
    "CHECK (destination_amount_minor IS NULL OR (type = 'transfer' AND destination_amount_minor > 0))",
    "CHECK (type NOT IN ('transfer', 'adjustment') OR category_id IS NULL)",
  ];
}

@DataClassName('TagRow')
class Tags extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get name => text().withLength(min: 1, max: 30)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TransactionTagRow')
class TransactionTags extends Table {
  TextColumn get transactionId => text().references(Transactions, #id, onDelete: KeyAction.cascade)();
  TextColumn get tagId => text().references(Tags, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column<Object>> get primaryKey => {transactionId, tagId};
}

/// Presupuesto mensual: por categoría o general (category_id NULL = todos los gastos).
@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  IntColumn get limitMinor => integer()();
  TextColumn get period => text().withDefault(const Constant('month'))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (limit_minor > 0)', "CHECK (period IN ('week', 'month', 'year'))"];
}

/// Recordatorio o compromiso (pago, suscripción, evento, tarea...). Si se repite, `due_at`
/// es siempre la próxima ocurrencia pendiente; completar la avanza (sin duplicar notificaciones).
@DataClassName('ReminderRow')
class Reminders extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get title => text().withLength(min: 1, max: 80)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get kind => text()();
  IntColumn get amountMinor => integer().nullable()();
  TextColumn get currency => text().nullable()();
  TextColumn get accountId => text().nullable().references(Accounts, #id)();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  DateTimeColumn get dueAt => dateTime()();
  BoolColumn get allDay => boolean().withDefault(const Constant(true))();
  TextColumn get repeat => text().withDefault(const Constant('none'))();
  IntColumn get repeatInterval => integer().withDefault(const Constant(1))();
  TextColumn get notifyOffsets => text().withDefault(const Constant('1440'))();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get debtId => text().nullable()();
  TextColumn get goalId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    "CHECK (repeat IN ('none', 'daily', 'weekly', 'monthly', 'yearly'))",
    'CHECK (repeat_interval BETWEEN 1 AND 365)',
    "CHECK (status IN ('pending', 'done', 'cancelled'))",
    'CHECK (amount_minor IS NULL OR amount_minor > 0)',
  ];
}

/// Historial de ocurrencias completadas.
@DataClassName('ReminderCompletionRow')
class ReminderCompletions extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get reminderId => text().references(Reminders, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get occurrenceAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get transactionId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('DebtRow')
class Debts extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get kind => text()();
  TextColumn get direction => text()(); // owe (yo debo) | owed (me deben)
  TextColumn get counterparty => text().nullable()();
  IntColumn get principalMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get rateEa => text().withDefault(const Constant('0'))(); // decimal: 0.2468 = 24,68 % E.A.
  IntColumn get termMonths => integer().nullable()();
  TextColumn get system => text().withDefault(const Constant('french'))();
  DateTimeColumn get startDate => dateTime()();
  TextColumn get accountId => text().nullable().references(Accounts, #id)();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (principal_minor > 0)',
    "CHECK (direction IN ('owe', 'owed'))",
    "CHECK (system IN ('french', 'german', 'none'))",
    'CHECK (term_months IS NULL OR term_months BETWEEN 1 AND 600)',
  ];
}

@DataClassName('DebtPaymentRow')
class DebtPayments extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get debtId => text().references(Debts, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get paidAt => dateTime()();
  IntColumn get amountMinor => integer()();
  IntColumn get principalMinor => integer()();
  IntColumn get interestMinor => integer().withDefault(const Constant(0))();
  BoolColumn get extra => boolean().withDefault(const Constant(false))();
  TextColumn get transactionId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (amount_minor > 0 AND principal_minor >= 0 AND interest_minor >= 0)',
    'CHECK (principal_minor + interest_minor = amount_minor)',
  ];
}

@DataClassName('GoalRow')
class SavingsGoals extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get icon => text().withDefault(const Constant('flag'))();
  IntColumn get targetMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  DateTimeColumn get targetDate => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (target_minor > 0)'];
}

@DataClassName('GoalContributionRow')
class GoalContributions extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get goalId => text().references(SavingsGoals, #id, onDelete: KeyAction.cascade)();
  IntColumn get amountMinor => integer()(); // negativo = retiro
  DateTimeColumn get contributedAt => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (amount_minor <> 0)'];
}

/// Claves de notificaciones ya enviadas (evita duplicados, spec §11).
@DataClassName('NotificationLogRow')
class NotificationLogs extends Table {
  TextColumn get key => text()();
  DateTimeColumn get sentAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Activo de inversión (acciones, ETF, fondos, cripto, CDT...). Registro manual (spec §15).
@DataClassName('AssetRow')
class InvestmentAssets extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get spaceId => text().references(FinancialSpaces, #id)();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get type => text()();
  TextColumn get symbol => text().nullable()();
  TextColumn get quantity => text().withDefault(const Constant('0'))(); // decimal exacto en texto
  IntColumn get investedMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (invested_minor >= 0)'];
}

/// Valor del activo en una fecha. `estimated` distingue valoraciones estimadas de valores reales.
@DataClassName('ValuationRow')
class AssetValuations extends Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get assetId => text().references(InvestmentAssets, #id, onDelete: KeyAction.cascade)();
  IntColumn get valueMinor => integer()();
  DateTimeColumn get valuedAt => dateTime()();
  BoolColumn get estimated => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (value_minor >= 0)'];
}

/// Categorías del sistema (spec §6). Datos de configuración, no datos ficticios.
const systemCategories = <(String key, String kind, String name, String icon)>[
  ('income.salary', 'income', 'Salario', 'briefcase'),
  ('income.business', 'income', 'Negocios', 'store'),
  ('income.investments', 'income', 'Inversiones', 'trending_up'),
  ('income.gifts', 'income', 'Regalos', 'gift'),
  ('income.other', 'income', 'Otros', 'more'),
  ('expense.food', 'expense', 'Alimentación', 'restaurant'),
  ('expense.housing', 'expense', 'Vivienda', 'home'),
  ('expense.transport', 'expense', 'Transporte', 'car'),
  ('expense.health', 'expense', 'Salud', 'heart'),
  ('expense.education', 'expense', 'Educación', 'school'),
  ('expense.entertainment', 'expense', 'Entretenimiento', 'movie'),
  ('expense.shopping', 'expense', 'Compras', 'shopping'),
  ('expense.utilities', 'expense', 'Servicios', 'bolt'),
  ('expense.subscriptions', 'expense', 'Suscripciones', 'repeat'),
  ('expense.debts', 'expense', 'Deudas', 'credit'),
  ('expense.other', 'expense', 'Otros', 'more'),
];

@DriftDatabase(
  tables: [
    LocalProfile,
    FinancialSpaces,
    Accounts,
    Categories,
    Transactions,
    Tags,
    TransactionTags,
    Budgets,
    Reminders,
    ReminderCompletions,
    Debts,
    DebtPayments,
    SavingsGoals,
    GoalContributions,
    NotificationLogs,
    InvestmentAssets,
    AssetValuations,
  ],
)
class FinovaDatabase extends _$FinovaDatabase {
  FinovaDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'finova'));

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await m.database.customStatement(
        'CREATE INDEX idx_tx_space_date ON transactions(space_id, occurred_at DESC) WHERE deleted_at IS NULL',
      );
      await m.database.customStatement('CREATE INDEX idx_tx_account ON transactions(account_id)');
      await m.database.customStatement('CREATE INDEX idx_tx_dest ON transactions(destination_account_id)');
      await _createV2Indexes(m);
      await _createV3Indexes(m);
      await _createV4Indexes(m);
      await into(localProfile).insert(const LocalProfileCompanion());
      await into(
        financialSpaces,
      ).insert(FinancialSpacesCompanion.insert(id: const Value(personalSpaceId), kind: 'personal', name: 'Personal'));
      await batch((b) {
        for (final c in systemCategories) {
          b.insert(
            categories,
            CategoriesCompanion.insert(kind: c.$2, name: c.$3, icon: Value(c.$4), systemKey: Value(c.$1)),
          );
        }
      });
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(localProfile, localProfile.pinHash);
        await m.addColumn(localProfile, localProfile.pinSalt);
        await m.addColumn(localProfile, localProfile.biometricsEnabled);
        await m.addColumn(localProfile, localProfile.autoUpdate);
        await m.createTable(tags);
        await m.createTable(transactionTags);
        await m.createTable(budgets);
        await _createV2Indexes(m);
      }
      if (from < 3) {
        for (final t in <TableInfo<Table, dynamic>>[
          reminders,
          reminderCompletions,
          debts,
          debtPayments,
          savingsGoals,
          goalContributions,
          notificationLogs,
        ]) {
          await m.createTable(t);
        }
        await _createV3Indexes(m);
      }
      if (from < 4) {
        await m.createTable(investmentAssets);
        await m.createTable(assetValuations);
        await m.addColumn(transactions, transactions.importHash);
        await _createV4Indexes(m);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _createV2Indexes(Migrator m) async {
    await m.database.customStatement('CREATE UNIQUE INDEX uq_tag_name ON tags(space_id, lower(name))');
    await m.database.customStatement(
      "CREATE UNIQUE INDEX uq_budget_category ON budgets(space_id, coalesce(category_id, ''), period) WHERE archived = 0",
    );
  }

  Future<void> _createV3Indexes(Migrator m) async {
    await m.database.customStatement(
      "CREATE INDEX idx_reminders_due ON reminders(space_id, due_at) WHERE status = 'pending'",
    );
    await m.database.customStatement('CREATE INDEX idx_debt_payments ON debt_payments(debt_id)');
    await m.database.customStatement('CREATE INDEX idx_goal_contrib ON goal_contributions(goal_id)');
  }

  Future<void> _createV4Indexes(Migrator m) async {
    await m.database.customStatement('CREATE INDEX idx_valuations ON asset_valuations(asset_id, valued_at DESC)');
    await m.database.customStatement(
      'CREATE UNIQUE INDEX uq_tx_import_hash ON transactions(space_id, import_hash) WHERE import_hash IS NOT NULL',
    );
  }

  /// Id fijo del espacio personal local; facilita la futura sincronización (se remapea al subir).
  static const personalSpaceId = '00000000-0000-0000-0000-00000000f1a0';
}
