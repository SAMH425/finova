import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:finova/data/local/database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../generated_migrations/schema.dart';

/// Quien instaló la 0.2 (esquema v1) no debe perder nada al actualizar.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('v1 → v2 produce exactamente el esquema v2', () async {
    final connection = await verifier.startAt(1);
    final db = FinovaDatabase(connection);
    await verifier.migrateAndValidate(db, 2);
    await db.close();
  });

  test('v1 → v2 conserva cuentas, movimientos y perfil', () async {
    final schema = await verifier.schemaAt(1);
    final raw = schema.rawDatabase;
    raw.execute(
      "INSERT INTO local_profile (id, display_name, currency, timezone, theme, onboarded_at) VALUES (1, 'Ana', 'COP', 'America/Bogota', 'dark', 1)",
    );
    raw.execute(
      "INSERT INTO financial_spaces (id, kind, name, created_at) VALUES ('${FinovaDatabase.personalSpaceId}', 'personal', 'Personal', 1)",
    );
    raw.execute(
      'INSERT INTO accounts (id, space_id, name, type, currency, opening_balance_minor, status, created_at, updated_at) '
      "VALUES ('a1', '${FinovaDatabase.personalSpaceId}', 'Banco', 'bank', 'COP', 100000, 'active', 1, 1)",
    );
    raw.execute(
      'INSERT INTO transactions (id, space_id, type, account_id, amount_minor, currency, description, occurred_at, created_at, updated_at, status) '
      "VALUES ('t1', '${FinovaDatabase.personalSpaceId}', 'expense', 'a1', 2500, 'COP', 'Café', 1, 1, 1, 'cleared')",
    );

    final db = FinovaDatabase(schema.newConnection());
    final profile = await db.select(db.localProfile).getSingle();
    expect(profile.displayName, 'Ana');
    expect(profile.theme, 'dark');
    expect(profile.pinHash, isNull);
    expect(profile.autoUpdate, isTrue, reason: 'las actualizaciones automáticas quedan activas por defecto');
    expect((await db.select(db.accounts).get()).single.name, 'Banco');
    expect((await db.select(db.transactions).get()).single.description, 'Café');
    expect(await db.select(db.budgets).get(), isEmpty);
    await db.close();
  });
}
