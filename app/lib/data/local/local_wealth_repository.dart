import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

import '../../core/error/failure.dart';
import '../../core/money/money.dart';
import '../../features/wealth/domain/wealth_models.dart';
import 'database.dart';

/// Inversiones (Fase 8): registro manual de activos y sus valoraciones.
class LocalWealthRepository {
  LocalWealthRepository(this._db, {this.spaceId = FinovaDatabase.personalSpaceId});
  final FinovaDatabase _db;
  final String spaceId;

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Ok(await _db.transaction(action));
    } on Failure catch (f) {
      return Err(f);
    } catch (e) {
      return Err(UnexpectedFailure('No se pudo guardar. Inténtalo de nuevo.', e));
    }
  }

  Stream<List<Asset>> watchAssets() => _db
      .customSelect(
        'SELECT a.*, v.value_minor, v.valued_at, v.estimated FROM investment_assets a '
        'LEFT JOIN asset_valuations v ON v.id = ('
        '  SELECT id FROM asset_valuations WHERE asset_id = a.id ORDER BY valued_at DESC, rowid DESC LIMIT 1) '
        "WHERE a.space_id = ? AND a.status = 'active' ORDER BY a.created_at",
        variables: [Variable.withString(spaceId)],
        readsFrom: {_db.investmentAssets, _db.assetValuations},
      )
      .map((r) {
        final cur = r.read<String>('currency');
        final invested = Money.fromMinor(r.read<int>('invested_minor'), cur);
        final value = r.readNullable<int>('value_minor');
        return Asset(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          type: AssetType.values.byName(r.read<String>('type')),
          symbol: r.readNullable<String>('symbol'),
          quantity: Decimal.parse(r.read<String>('quantity')),
          invested: invested,
          currentValue: value == null ? invested : Money.fromMinor(value, cur),
          valuedAt: r.readNullable<DateTime>('valued_at'),
          estimated: value == null || (r.readNullable<bool>('estimated') ?? false),
        );
      })
      .watch();

  Future<Result<String>> saveAsset(AssetDraft d, {String? id}) => _guard(() async {
    final n = d.name.trim();
    if (n.isEmpty || n.length > 60) throw const ValidationFailure('El nombre debe tener entre 1 y 60 caracteres.');
    if (d.invested.isNegative) throw const ValidationFailure('El capital invertido no puede ser negativo.');
    if (d.quantity != null && d.quantity! < Decimal.zero) throw const ValidationFailure('Cantidad no válida.');
    final c = InvestmentAssetsCompanion(
      name: Value(n),
      type: Value(d.type.name),
      symbol: Value(d.symbol?.trim().isEmpty ?? true ? null : d.symbol!.trim().toUpperCase()),
      quantity: Value((d.quantity ?? Decimal.zero).toString()),
      investedMinor: Value(d.invested.minor),
      currency: Value(d.invested.currency),
    );
    if (id == null) {
      final nid = newId();
      await _db.into(_db.investmentAssets).insert(c.copyWith(id: Value(nid), spaceId: Value(spaceId)));
      return nid;
    }
    await (_db.update(_db.investmentAssets)..where((a) => a.id.equals(id))).write(c);
    return id;
  });

  Future<Result<void>> addValuation(String assetId, Money value, {bool estimated = false, DateTime? at}) =>
      _guard(() async {
        if (value.isNegative) throw const ValidationFailure('El valor no puede ser negativo.');
        final a = await (_db.select(_db.investmentAssets)..where((x) => x.id.equals(assetId))).getSingleOrNull();
        if (a == null) throw const NotFoundFailure('El activo no existe.');
        if (a.currency != value.currency) throw const ValidationFailure('La moneda no coincide con la del activo.');
        await _db
            .into(_db.assetValuations)
            .insert(
              AssetValuationsCompanion.insert(
                assetId: assetId,
                valueMinor: value.minor,
                valuedAt: at ?? DateTime.now(),
                estimated: Value(estimated),
              ),
            );
      });

  Future<Result<void>> archiveAsset(String id) => _guard(() async {
    await (_db.update(
      _db.investmentAssets,
    )..where((a) => a.id.equals(id))).write(const InvestmentAssetsCompanion(status: Value('archived')));
  });
}
