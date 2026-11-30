import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:finova/data/local/database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../generated_migrations/schema.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  for (final from in [1, 2, 3]) {
    test('v$from → v3 produce exactamente el esquema actual', () async {
      final db = FinovaDatabase(await verifier.startAt(from));
      await verifier.migrateAndValidate(db, 4);
      await db.close();
    });
  }
}
