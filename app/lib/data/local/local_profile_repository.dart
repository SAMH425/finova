import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../core/error/failure.dart';
import '../../core/security/pin_hasher.dart';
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
          hasPin: r.pinHash != null,
          biometricsEnabled: r.biometricsEnabled,
          autoUpdate: r.autoUpdate,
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
  Future<Result<void>> setAutoUpdate(bool enabled) => _write(LocalProfileCompanion(autoUpdate: Value(enabled)));

  @override
  Future<Result<void>> setPin(String pin) async {
    if (!PinHasher.isValidPin(pin)) return const Err(ValidationFailure('El PIN debe tener de 4 a 6 números.'));
    final salt = PinHasher.newSalt();
    final hash = await Isolate.run(() => PinHasher.hash(pin, salt));
    return _write(LocalProfileCompanion(pinHash: Value(hash), pinSalt: Value(salt)));
  }

  @override
  Future<bool> verifyPin(String pin) async {
    final r = await _db.select(_db.localProfile).getSingle();
    final hash = r.pinHash, salt = r.pinSalt;
    if (hash == null || salt == null) return true;
    return Isolate.run(() => PinHasher.verify(pin, salt, hash));
  }

  @override
  Future<Result<void>> removePin(String currentPin) async {
    if (!await verifyPin(currentPin)) return const Err(ValidationFailure('PIN incorrecto.'));
    return _write(
      const LocalProfileCompanion(pinHash: Value(null), pinSalt: Value(null), biometricsEnabled: Value(false)),
    );
  }

  @override
  Future<Result<void>> setBiometrics(bool enabled) async {
    final r = await _db.select(_db.localProfile).getSingle();
    if (enabled && r.pinHash == null) return const Err(ValidationFailure('Primero crea un PIN.'));
    return _write(LocalProfileCompanion(biometricsEnabled: Value(enabled)));
  }

  @override
  Future<Result<void>> eraseAll() async {
    try {
      await _db.transaction(() async {
        await _db.delete(_db.assetValuations).go();
        await _db.delete(_db.investmentAssets).go();
        await _db.delete(_db.goalContributions).go();
        await _db.delete(_db.savingsGoals).go();
        await _db.delete(_db.debtPayments).go();
        await _db.delete(_db.debts).go();
        await _db.delete(_db.reminderCompletions).go();
        await _db.delete(_db.reminders).go();
        await _db.delete(_db.notificationLogs).go();
        await _db.delete(_db.transactionTags).go();
        await _db.delete(_db.tags).go();
        await _db.delete(_db.budgets).go();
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
                pinHash: Value(null),
                pinSalt: Value(null),
                biometricsEnabled: Value(false),
              ),
            );
      });
      return const Ok(null);
    } catch (e) {
      return Err(UnexpectedFailure('No se pudieron borrar los datos.', e));
    }
  }
}
