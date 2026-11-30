import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/export/file_output.dart';
import '../../core/export/report_export.dart';
import '../../design_system/design_system.dart';
import '../finance/domain/finance_repository.dart';

enum ReportPeriod {
  today('Hoy'),
  week('Esta semana'),
  month('Este mes'),
  lastMonth('Mes anterior'),
  year('Este año'),
  custom('Personalizado');

  const ReportPeriod(this.label);
  final String label;
}

/// Rango [from, to) para un periodo.
(DateTime, DateTime) periodRange(ReportPeriod p, DateTime now, {DateTimeRange? custom}) {
  final d = DateTime(now.year, now.month, now.day);
  return switch (p) {
    ReportPeriod.today => (d, d.add(const Duration(days: 1))),
    ReportPeriod.week => (
      d.subtract(Duration(days: d.weekday - 1)),
      d.subtract(Duration(days: d.weekday - 1)).add(const Duration(days: 7)),
    ),
    ReportPeriod.month => (DateTime(now.year, now.month), DateTime(now.year, now.month + 1)),
    ReportPeriod.lastMonth => (DateTime(now.year, now.month - 1), DateTime(now.year, now.month)),
    ReportPeriod.year => (DateTime(now.year), DateTime(now.year + 1)),
    ReportPeriod.custom =>
      custom == null
          ? (DateTime(now.year, now.month), DateTime(now.year, now.month + 1))
          : (custom.start, DateTime(custom.end.year, custom.end.month, custom.end.day + 1)),
  };
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.month;
  DateTimeRange? _custom;
  bool _busy = false;

  Future<ReportData> _data() async {
    final (from, to) = periodRange(_period, ref.read(clockProvider)(), custom: _custom);
    final txs = await ref
        .read(financeRepositoryProvider)
        .watchTransactions(TransactionFilter(from: from, to: to))
        .first;
    return ReportData(
      title: 'Reporte · ${_period.label}',
      from: from,
      to: to,
      currency: ref.read(baseCurrencyProvider),
      transactions: txs.reversed.toList(),
    );
  }

  Future<void> _export(String kind) async {
    setState(() => _busy = true);
    try {
      final r = await _data();
      final stamp = DateFormat('yyyy-MM-dd').format(r.from);
      final ok = switch (kind) {
        'pdf' => await saveOrShareFile(
          name: 'finova-reporte-$stamp.pdf',
          bytes: await exportPdf(r),
          mime: 'application/pdf',
          label: 'PDF',
        ),
        'csv' => await saveOrShareFile(
          name: 'finova-movimientos-$stamp.csv',
          bytes: exportCsv(r),
          mime: 'text/csv',
          label: 'CSV',
        ),
        _ => await saveOrShareFile(
          name: 'finova-reporte-$stamp.xlsx',
          bytes: exportXlsx(r),
          mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          label: 'Excel',
        ),
      };
      if (ok && mounted) showFinovaMessage(context, 'Reporte listo');
    } catch (e) {
      if (mounted) showFinovaMessage(context, 'No se pudo generar el reporte.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reportes')),
      body: FutureBuilder<ReportData>(
        key: ValueKey('$_period$_custom'),
        future: _data(),
        builder: (context, snap) {
          final r = snap.data;
          return ListView(
            padding: const EdgeInsets.all(FinovaSpacing.md),
            children: [
              Wrap(
                spacing: FinovaSpacing.xs,
                runSpacing: FinovaSpacing.xs,
                children: [
                  for (final p in ReportPeriod.values)
                    ChoiceChip(
                      label: Text(p.label),
                      selected: _period == p,
                      onSelected: (_) async {
                        if (p == ReportPeriod.custom) {
                          final now = DateTime.now();
                          final range = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2000),
                            lastDate: now.add(const Duration(days: 365)),
                          );
                          if (range == null) return;
                          _custom = range;
                        }
                        setState(() => _period = p);
                      },
                    ),
                ],
              ),
              const SizedBox(height: FinovaSpacing.md),
              if (r == null)
                const Center(child: CircularProgressIndicator())
              else ...[
                Text(r.period, style: context.text.labelMedium),
                const SizedBox(height: FinovaSpacing.xs),
                FinovaCard(
                  child: Column(
                    children: [
                      _row(context, 'Ingresos', MoneyText(r.income, colored: true)),
                      _row(context, 'Gastos', MoneyText(-r.expenses, colored: true)),
                      const Divider(),
                      _row(context, 'Balance', MoneyText(r.balance, colored: true, style: context.text.titleMedium)),
                      _row(context, 'Movimientos', Text('${r.transactions.length}')),
                    ],
                  ),
                ),
                if (r.byCategory.isNotEmpty) ...[
                  const SizedBox(height: FinovaSpacing.md),
                  Text('Gastos por categoría', style: context.text.titleMedium),
                  for (final (name, v) in r.byCategory) _row(context, name, MoneyText(v)),
                ],
                const SizedBox(height: FinovaSpacing.lg),
                Text('Exportar', style: context.text.titleMedium),
                const SizedBox(height: FinovaSpacing.xs),
                Wrap(
                  spacing: FinovaSpacing.sm,
                  runSpacing: FinovaSpacing.sm,
                  children: [
                    for (final (kind, label, icon) in const [
                      ('pdf', 'PDF', Icons.picture_as_pdf_outlined),
                      ('xlsx', 'Excel', Icons.grid_on_rounded),
                      ('csv', 'CSV', Icons.table_rows_outlined),
                    ])
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(110, 48)),
                        onPressed: _busy || r.transactions.isEmpty ? null : () => _export(kind),
                        icon: Icon(icon),
                        label: Text(label),
                      ),
                  ],
                ),
                if (r.transactions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: FinovaSpacing.xs),
                    child: Text('No hay movimientos en este periodo.', style: context.text.bodySmall),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, String label, Widget value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.text.bodyMedium)),
        value,
      ],
    ),
  );
}
