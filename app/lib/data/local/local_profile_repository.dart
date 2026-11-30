import 'package:drift/drift.dart';

import '../../core/error/failure.dart';
import '../../features/profile/domain/profile.dart';
import 'database.dart';

class LocalProfileRepository implements ProfileRepository {
  LocalProfileRepository(this._db);
  final FinovaDatabase _db;

  @override
  Stream<UserProfile> watch() => _db
      .select(_db.localProfile)
      .watchSingle()
      .map(
        (r) => UserProfile(
          displayName: r.displayName,
          currency: r.currency,
          timezone: r.timezone,
          theme: ThemePreference.values.byName(r.theme),
          onboarded: r.onboardedAt != null,
        ),
      );

  Future<Result<void>> _write(LocalProfileCompanion c) async {
    try {
      await _db.update(_db.localProfile).write(c);
      return const Ok(null);
    } catch (e) {
      return Err(UnexpectedFailure('No se pudo guardar.', e));
    }
  }

  static Failure? _nameError(String name) {
    final n = name.trim();
    if (n.isEmpty) return const ValidationFailure('Escribe tu nombre', field: 'name');
    if (n.length > 80) return const ValidationFailure('Máximo 80 caracteres', field: 'name');
    return null;
  }

  @override
  Future<Result<void>> completeOnboarding({
    required String displayName,
    required String currency,
    required String timezone,
  }) async {
    final err = _nameError(displayName);
    if (err != null) return Err(err);
    if (!supportedCurrencies.containsKey(currency)) return const Err(ValidationFailure('Moneda no soportada'));
    return _write(
      LocalProfileCompanion(
        displayName: Value(displayName.trim()),
        currency: Value(currency),
        timezone: Value(timezone),
        onboardedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<Result<void>> rename(String displayName) async {
    final err = _nameError(displayName);
    if (err != null) return Err(err);
    return _write(LocalProfileCompanion(displayName: Value(displayName.trim())));
  }

  @override
  Future<Result<void>> setTheme(ThemePreference theme) => _write(LocalProfileCompanion(theme: Value(theme.name)));

  @override
  Future<Result<void>> eraseAll() async {
    try {
      await _db.transaction(() async {
        await _db.delete(_db.transactions).go();
        await _db.delete(_db.accounts).go();
        await (_db.delete(_db.categories)..where((c) => c.systemKey.isNull())).go();
        await _db
            .update(_db.localProfile)
            .write(
              const LocalProfileCompanion(
                displayName: Value(''),
                currency: Value('COP'),
                timezone: Value('America/Bogota'),
                theme: Value('system'),
                onboardedAt: Value(null),
              ),
            );
      });
      return const Ok(null);
    } catch (e) {
      return Err(UnexpectedFailure('No se pudieron borrar los datos.', e));
    }
  }
}
