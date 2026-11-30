import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../../design_system/design_system.dart';
import '../finance/domain/finance_models.dart';

final _seriesProvider = StreamProvider<List<MonthPoint>>((ref) {
  return ref
      .watch(financeRepositoryProvider)
      .watchMonthlySeries(ref.watch(clockProvider)(), ref.watch(baseCurrencyProvider), months: 12);
});

/// Valor en unidades para dibujar (los gráficos usan double; los totales siguen siendo exactos).
double _units(Money m) => m.minor / 100;

String _short(double v) => NumberFormat.compact(locale: 'es_CO').format(v);

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final series = ref.watch(_seriesProvider);
    final summary = ref.watch(monthSummaryProvider).value;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('Análisis')),
      body: series.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const FinovaErrorView(message: 'No pudimos calcular tus reportes.'),
        data: (points) {
          final hasData = points.any((x) => !x.income.isZero || !x.expenses.isZero);
          if (!hasData) {
            return const FinovaEmptyState(
              icon: Icons.insights_outlined,
              title: 'Aún no hay datos',
              message: 'Cuando registres movimientos verás aquí tus tendencias mes a mes.',
            );
          }
          final last6 = points.sublist(points.length - 6);
          final cur = points.last;
          final prev = points[points.length - 2];
          final change = prev.expenses.isZero ? null : (cur.expenses.minor - prev.expenses.minor) / prev.expenses.minor;
          final savingsRate = cur.income.isZero ? null : (cur.income.minor - cur.expenses.minor) / cur.income.minor;
          return ListView(
            padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
            children: [
              Row(
                children: [
                  Expanded(
                    child: FinovaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Gastos vs mes anterior', style: context.text.labelMedium),
                          Text(
                            change == null ? '—' : '${change >= 0 ? '+' : ''}${(change * 100).toStringAsFixed(0)} %',
                            style: context.text.titleLarge?.copyWith(
                              color: change == null ? null : (change > 0 ? p.negative : p.positive),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: FinovaSpacing.sm),
                  Expanded(
                    child: FinovaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tasa de ahorro', style: context.text.labelMedium),
                          Text(
                            savingsRate == null ? '—' : '${(savingsRate * 100).toStringAsFixed(0)} %',
                            style: context.text.titleLarge?.copyWith(
                              color: savingsRate == null ? null : (savingsRate < 0 ? p.negative : p.positive),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              _Title('Ingresos vs gastos · 6 meses'),
              FinovaCard(
                child: SizedBox(height: 220, child: _IncomeExpenseChart(points: last6)),
              ),
              _Legend(items: [('Ingresos', p.positive), ('Gastos', p.negative)]),
              _Title('Evolución del patrimonio · 12 meses'),
              FinovaCard(
                child: SizedBox(height: 200, child: _NetWorthChart(points: points)),
              ),
              if (summary != null && summary.topCategories.isNotEmpty) ...[
                _Title('Gastos por categoría · este mes'),
                FinovaCard(child: _CategoryPie(summary: summary)),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: FinovaSpacing.lg, bottom: FinovaSpacing.xs),
    child: Text(text, style: context.text.titleMedium),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.items});
  final List<(String, Color)> items;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: FinovaSpacing.xs),
    child: Wrap(
      spacing: FinovaSpacing.md,
      children: [
        for (final (label, color) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(label, style: context.text.bodySmall),
            ],
          ),
      ],
    ),
  );
}

FlTitlesData _titles(BuildContext context, List<MonthPoint> pts) => FlTitlesData(
  topTitles: const AxisTitles(),
  rightTitles: const AxisTitles(),
  leftTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 44,
      getTitlesWidget: (v, meta) => SideTitleWidget(
        meta: meta,
        child: Text(_short(v), style: context.text.labelSmall),
      ),
    ),
  ),
  bottomTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      interval: 1,
      getTitlesWidget: (v, meta) {
        final i = v.toInt();
        if (i < 0 || i >= pts.length || v != i) return const SizedBox.shrink();
        return SideTitleWidget(
          meta: meta,
          child: Text(DateFormat('MMM', 'es_CO').format(pts[i].month), style: context.text.labelSmall),
        );
      },
    ),
  ),
);

class _IncomeExpenseChart extends StatelessWidget {
  const _IncomeExpenseChart({required this.points});
  final List<MonthPoint> points;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: points
          .map(
            (x) =>
                '${DateFormat('MMMM', 'es_CO').format(x.month)}: ingresos ${MoneyFormatter.format(x.income)}, gastos ${MoneyFormatter.format(x.expenses)}',
          )
          .join('. '),
      child: BarChart(
        BarChartData(
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: p.border, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: _titles(context, points),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => p.card,
              getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
                MoneyFormatter.format(rodIndex == 0 ? points[group.x].income : points[group.x].expenses),
                context.text.bodySmall!,
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < points.length; i++)
              BarChartGroupData(
                x: i,
                barsSpace: 4,
                barRods: [
                  BarChartRodData(
                    toY: _units(points[i].income),
                    color: p.positive,
                    width: 10,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  BarChartRodData(
                    toY: _units(points[i].expenses),
                    color: p.negative,
                    width: 10,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _NetWorthChart extends StatelessWidget {
  const _NetWorthChart({required this.points});
  final List<MonthPoint> points;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'Patrimonio actual ${MoneyFormatter.format(points.last.netWorth)}',
      child: LineChart(
        LineChartData(
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: p.border, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: _titles(context, points).copyWith(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 3,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= points.length || v != i) return const SizedBox.shrink();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(DateFormat('MMM', 'es_CO').format(points[i].month), style: context.text.labelSmall),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => p.card,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(MoneyFormatter.format(points[s.x.toInt()].netWorth), context.text.bodySmall!),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), _units(points[i].netWorth))],
              isCurved: true,
              preventCurveOverShooting: true,
              color: p.accent,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: p.accent.withValues(alpha: 0.12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryPie extends StatelessWidget {
  const _CategoryPie({required this.summary});
  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final colors = [p.accent, p.positive, p.warning, p.negative, p.textSecondary];
    final cats = summary.topCategories;
    final total = cats.fold<int>(0, (a, c) => a + c.$3.minor);
    return Row(
      children: [
        SizedBox(
          width: 140,
          height: 140,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 36,
              sections: [
                for (var i = 0; i < cats.length; i++)
                  PieChartSectionData(
                    value: cats[i].$3.minor.toDouble(),
                    color: colors[i % colors.length],
                    radius: 28,
                    showTitle: false,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: FinovaSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cats.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: colors[i % colors.length], shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(cats[i].$1, style: context.text.bodySmall, overflow: TextOverflow.ellipsis),
                      ),
                      Text('${(cats[i].$3.minor * 100 / total).round()} %', style: context.text.bodySmall),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
