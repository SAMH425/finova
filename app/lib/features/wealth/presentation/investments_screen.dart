import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../domain/wealth_models.dart';

class InvestmentsScreen extends ConsumerWidget {
  const InvestmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final wealth = ref.watch(wealthProvider).value;
    final assets = ref.watch(assetsProvider).value ?? const <Asset>[];
    final base = ref.watch(baseCurrencyProvider);
    final invested = assets.where((a) => a.invested.currency == base).fold(Money.zero(base), (s, a) => s + a.invested);
    final current = assets
        .where((a) => a.currentValue.currency == base)
        .fold(Money.zero(base), (s, a) => s + a.currentValue);
    final gain = current - invested;

    return Scaffold(
      appBar: AppBar(title: const Text('Patrimonio e inversiones')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('asset.add'),
        onPressed: () => _assetForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Inversión'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
        children: [
          if (wealth != null)
            FinovaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Patrimonio neto', style: context.text.labelMedium),
                  FittedBox(child: MoneyText(wealth.netWorth, style: context.text.displayMedium)),
                  const SizedBox(height: FinovaSpacing.sm),
                  _line(context, 'Cuentas', wealth.accounts),
                  _line(context, 'Inversiones', wealth.investments),
                  _line(context, 'Te deben', wealth.receivables),
                  _line(context, 'Créditos y préstamos', -wealth.liabilities),
                  if (wealth.hasEstimates)
                    Padding(
                      padding: const EdgeInsets.only(top: FinovaSpacing.xs),
                      child: Text(
                        'Incluye valores estimados: actualízalos con el valor real cuando lo tengas.',
                        style: context.text.bodySmall?.copyWith(color: p.warning),
                      ),
                    ),
                  if (wealth.excludedCurrencies.isNotEmpty)
                    Text(
                      'No incluye ${wealth.excludedCurrencies.join(', ')} (sin conversión).',
                      style: context.text.bodySmall,
                    ),
                ],
              ),
            ),
          if (assets.isNotEmpty) ...[
            const SizedBox(height: FinovaSpacing.sm),
            FinovaCard(
              child: Row(
                children: [
                  Expanded(child: _kv(context, 'Invertido', invested, null)),
                  Expanded(child: _kv(context, 'Valor actual', current, null)),
                  Expanded(child: _kv(context, 'Ganancia', gain, gain.isNegative ? p.negative : p.positive)),
                ],
              ),
            ),
          ],
          const SizedBox(height: FinovaSpacing.md),
          if (assets.isEmpty)
            const FinovaEmptyState(
              icon: Icons.show_chart_rounded,
              title: 'Sin inversiones',
              message: 'Registra acciones, ETF, fondos, cripto o CDT con su capital invertido y actualiza su valor cuando quieras.',
            )
          else
            for (final a in assets) _AssetTile(asset: a),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, String label, Money v) => Row(
    children: [
      Expanded(child: Text(label, style: context.text.bodyMedium)),
      MoneyText(v, style: context.text.bodyMedium),
    ],
  );

  Widget _kv(BuildContext context, String label, Money v, Color? color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.text.labelMedium),
      FittedBox(
        child: MoneyText(v, style: context.text.titleMedium?.copyWith(color: color)),
      ),
    ],
  );
}

class _AssetTile extends ConsumerWidget {
  const _AssetTile({required this.asset});
  final Asset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final a = asset;
    final rate = a.returnRate;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => _valuationForm(context, ref, a),
      leading: const Icon(Icons.show_chart_rounded),
      title: Text(a.symbol == null ? a.name : '${a.name} (${a.symbol})'),
      subtitle: Text(
        [
          a.type.label,
          if (a.quantity > Decimal.zero) '${a.quantity} unidades',
          a.valuedAt == null
              ? 'Sin valorar'
              : '${a.estimated ? 'Estimado' : 'Valor real'} al ${DateFormat('d MMM', 'es_CO').format(a.valuedAt!)}',
        ].join(' · '),
        style: context.text.bodySmall,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          MoneyText(a.currentValue, style: context.text.titleMedium),
          if (rate != null)
            Text(
              '${rate >= 0 ? '+' : ''}${(rate * 100).toStringAsFixed(1)} %',
              style: context.text.bodySmall?.copyWith(color: rate < 0 ? p.negative : p.positive),
            ),
        ],
      ),
    );
  }
}

Future<void> _assetForm(BuildContext context, WidgetRef ref) async {
  final name = TextEditingController();
  final symbol = TextEditingController();
  final qty = TextEditingController();
  final invested = TextEditingController();
  var type = AssetType.stock;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: const Text('Nueva inversión'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<AssetType>(
                isExpanded: true,
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [for (final t in AssetType.values) DropdownMenuItem(value: t, child: Text(t.label))],
                onChanged: (t) => setState(() => type = t ?? type),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              TextField(
                key: const Key('asset.name'),
                controller: name,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              TextField(
                controller: symbol,
                decoration: const InputDecoration(labelText: 'Símbolo (opcional)'),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              TextField(
                controller: qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Cantidad (opcional)'),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              TextField(
                key: const Key('asset.invested'),
                controller: invested,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Capital invertido'),
              ),
              if (error != null) Text(error!, style: TextStyle(color: context.palette.negative)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
            key: const Key('asset.save'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              final v = MoneyFormatter.parse(invested.text);
              final q = qty.text.trim().isEmpty ? null : Decimal.tryParse(qty.text.trim().replaceAll(',', '.'));
              if (v == null || v < Decimal.zero) return setState(() => error = 'Capital no válido');
              if (qty.text.trim().isNotEmpty && q == null) return setState(() => error = 'Cantidad no válida');
              final r = await ref
                  .read(wealthRepositoryProvider)
                  .saveAsset(
                    AssetDraft(
                      name: name.text,
                      type: type,
                      symbol: symbol.text,
                      quantity: q,
                      invested: Money(v, ref.read(baseCurrencyProvider)),
                    ),
                  );
              if (!d.mounted) return;
              switch (r) {
                case Ok():
                  Navigator.pop(d);
                case Err(:final failure):
                  setState(() => error = failure.message);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  for (final c in [name, symbol, qty, invested]) {
    c.dispose();
  }
}

Future<void> _valuationForm(BuildContext context, WidgetRef ref, Asset a) async {
  final value = TextEditingController();
  var estimated = false;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text('Valor de ${a.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: value,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Valor actual', errorText: error),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Es una estimación'),
              value: estimated,
              onChanged: (v) => setState(() => estimated = v ?? false),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final ok = await confirmDestructive(
                d,
                title: 'Archivar inversión',
                message: '"${a.name}" dejará de sumar a tu patrimonio.',
                confirmLabel: 'Archivar',
              );
              if (!ok) return;
              await ref.read(wealthRepositoryProvider).archiveAsset(a.id);
              if (d.mounted) Navigator.pop(d);
            },
            child: const Text('Archivar'),
          ),
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              final v = MoneyFormatter.parse(value.text);
              if (v == null || v < Decimal.zero) return setState(() => error = 'Valor no válido');
              final r = await ref
                  .read(wealthRepositoryProvider)
                  .addValuation(a.id, Money(v, a.invested.currency), estimated: estimated);
              if (!d.mounted) return;
              switch (r) {
                case Ok():
                  Navigator.pop(d);
                case Err(:final failure):
                  setState(() => error = failure.message);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  value.dispose();
}
