import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/router/routes.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../domain/finance_models.dart';
import 'finance_widgets.dart';
import '../../importing/presentation/import_screen.dart';
import '../../planning/presentation/calendar_screen.dart';
import 'budgets_screen.dart';
import 'transaction_sheet.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static String greetingFor(DateTime t) => switch (t.hour) {
    < 12 => 'Buenos días',
    < 19 => 'Buenas tardes',
    _ => 'Buenas noches',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final name = ref.watch(profileProvider).value?.displayName ?? '';
    final summary = ref.watch(monthSummaryProvider);
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final recent = ref.watch(recentTransactionsProvider).value ?? const [];
    final budgets = ref.watch(budgetsProvider).value ?? const [];
    final alerts = budgets.where((b) => (b.reachedThreshold ?? 0) >= 90).toList();
    final today = DateTime(now.year, now.month, now.day);
    final upcoming = (ref.watch(pendingRemindersProvider).value ?? const [])
        .where((r) => r.dueAt.isBefore(today.add(const Duration(days: 8))))
        .take(5)
        .toList();
    final p = context.palette;
    final month = toBeginningOfSentenceCase(DateFormat('MMMM', 'es_CO').format(now));

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 88,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name.isEmpty ? greetingFor(now) : '${greetingFor(now)}, $name', style: context.text.headlineMedium),
            const SizedBox(height: FinovaSpacing.xxs),
            Text(
              toBeginningOfSentenceCase(DateFormat("EEEE d 'de' MMMM", 'es_CO').format(now)),
              style: context.text.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      body: summary.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => FinovaErrorView(
          message: 'No pudimos calcular tu resumen.',
          onRetry: () => ref.invalidate(monthSummaryProvider),
        ),
        data: (s) {
          if (accounts.isEmpty) {
            return FinovaEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Empieza con tu primera cuenta',
              message: 'Agrega tu efectivo, cuenta bancaria o tarjeta para ver tu patrimonio y tus gastos.',
              action: FilledButton(
                onPressed: () => context.push(Routes.accountNew),
                child: const Text('Agregar cuenta'),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
            children: [
              FinovaCard(
                padding: const EdgeInsets.all(FinovaSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatBlock(
                      label: 'Patrimonio neto',
                      value: ref.watch(wealthProvider).value?.netWorth ?? s.netWorth,
                      large: true,
                    ),
                    const SizedBox(height: FinovaSpacing.md),
                    StatBlock(label: 'Dinero disponible', value: s.available),
                    if (s.excludedCurrencies.isNotEmpty) ...[
                      const SizedBox(height: FinovaSpacing.sm),
                      Text(
                        'No incluye cuentas en ${s.excludedCurrencies.join(', ')} (conversión de monedas pendiente).',
                        style: context.text.bodySmall?.copyWith(color: p.warning),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FinovaCard(
                      child: StatBlock(label: 'Ingresos de $month', value: s.income, color: p.positive),
                    ),
                  ),
                  const SizedBox(width: FinovaSpacing.sm),
                  Expanded(
                    child: FinovaCard(
                      child: StatBlock(label: 'Gastos de $month', value: s.expenses, color: p.negative),
                    ),
                  ),
                ],
              ),
              for (final b in alerts) ...[const SizedBox(height: FinovaSpacing.sm), _BudgetAlert(budget: b)],
              const SizedBox(height: FinovaSpacing.md),
              const _ToolsRow(),
              _SectionTitle(
                'Próximos compromisos',
                action: TextButton(onPressed: () => context.push(Routes.calendar), child: const Text('Calendario')),
              ),
              if (upcoming.isEmpty)
                Text('Nada en los próximos 7 días.', style: context.text.bodySmall)
              else
                FinovaCard(
                  padding: const EdgeInsets.symmetric(horizontal: FinovaSpacing.md),
                  child: Column(
                    children: [
                      for (final r in upcoming)
                        ReminderTile(reminder: r, at: r.dueAt, overdue: r.dueAt.isBefore(today)),
                    ],
                  ),
                ),
              _SectionTitle(
                'Presupuestos',
                action: TextButton(
                  onPressed: () => context.push(Routes.budgets),
                  child: Text(budgets.isEmpty ? 'Crear' : 'Ver todos'),
                ),
              ),
              if (budgets.isEmpty)
                Text('Pon un límite mensual y te avisamos al 50, 75, 90 y 100 %.', style: context.text.bodySmall)
              else
                for (final b in budgets.take(3)) ...[
                  BudgetCard(budget: b, onTap: () => context.push(Routes.budgets)),
                  const SizedBox(height: FinovaSpacing.sm),
                ],
              if (s.topCategories.isNotEmpty) ...[
                _SectionTitle('Dónde se va el dinero'),
                FinovaCard(
                  child: Column(
                    children: [
                      for (final (name, icon, amount) in s.topCategories)
                        _CategoryBar(
                          name: name,
                          icon: icon,
                          amount: amount,
                          fraction: s.expenses.isZero
                              ? 0
                              : (amount.amount / s.expenses.amount).toDecimal(scaleOnInfinitePrecision: 4).toDouble(),
                        ),
                    ],
                  ),
                ),
              ],
              _SectionTitle(
                'Últimos movimientos',
                action: TextButton(onPressed: () => context.go(Routes.transactions), child: const Text('Ver todos')),
              ),
              if (recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: FinovaSpacing.lg),
                  child: Text(
                    'Aún no registras movimientos. Toca + para empezar.',
                    style: context.text.bodyMedium?.copyWith(color: p.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                FinovaCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final t in recent)
                        TransactionTile(
                          tx: t,
                          onTap: () => openTransactionSheet(context, existing: t),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.action});
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: FinovaSpacing.lg, bottom: FinovaSpacing.xs),
    child: Row(
      children: [
        Expanded(child: Text(title, style: context.text.titleMedium)),
        ?action,
      ],
    ),
  );
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({required this.name, required this.icon, required this.amount, required this.fraction});
  final String name;
  final String icon;
  final Money amount;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: FinovaSpacing.xs),
      child: Row(
        children: [
          IconBadge(icon: categoryIcon(icon), size: 32),
          const SizedBox(width: FinovaSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(name, style: context.text.bodyMedium)),
                    MoneyText(amount, style: context.text.bodyMedium),
                  ],
                ),
                const SizedBox(height: FinovaSpacing.xxs),
                ClipRRect(
                  borderRadius: BorderRadius.circular(FinovaRadius.pill),
                  child: LinearProgressIndicator(
                    value: fraction.clamp(0, 1),
                    minHeight: 6,
                    backgroundColor: p.border,
                    color: p.accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetAlert extends StatelessWidget {
  const _BudgetAlert({required this.budget});
  final Budget budget;

  @override
  Widget build(BuildContext context) {
    final color = budgetColor(context, budget);
    final over = budget.percent >= 100;
    final target = budget.categoryId == null ? 'general' : 'de ${budget.name}';
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(FinovaSpacing.sm),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(FinovaRadius.md),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(over ? Icons.error_outline_rounded : Icons.warning_amber_rounded, color: color),
            const SizedBox(width: FinovaSpacing.sm),
            Expanded(
              child: Text(
                over
                    ? 'Superaste el presupuesto $target (${budget.percent} %).'
                    : 'Llevas el ${budget.percent} % del presupuesto $target.',
                style: context.text.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Accesos a los módulos secundarios (spec §20).
class _ToolsRow extends ConsumerWidget {
  const _ToolsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final tools = <(IconData, String, VoidCallback)>[
      if (scannerSupported) (Icons.document_scanner_outlined, 'Escanear', () => _scanChoice(context, ref)),
      (Icons.calendar_month_outlined, 'Calendario', () => context.push(Routes.calendar)),
      (Icons.donut_large_rounded, 'Presupuestos', () => context.push(Routes.budgets)),
      (Icons.account_balance_outlined, 'Deudas', () => context.push(Routes.debts)),
      (Icons.flag_outlined, 'Metas', () => context.push(Routes.goals)),
      (Icons.show_chart_rounded, 'Inversiones', () => context.push(Routes.investments)),
      (Icons.autorenew_rounded, 'Suscripciones', () => context.push(Routes.subscriptions)),
      (Icons.calculate_outlined, 'Simulador', () => context.push(Routes.simulator)),
      (Icons.summarize_outlined, 'Reportes', () => context.push(Routes.reports)),
      (Icons.upload_file_outlined, 'Importar', () => context.push(Routes.importCsv)),
    ];
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tools.length,
        separatorBuilder: (_, _) => const SizedBox(width: FinovaSpacing.sm),
        itemBuilder: (context, i) {
          final (icon, label, onTap) = tools[i];
          return SizedBox(
            width: 84,
            child: Material(
              color: p.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(FinovaRadius.lg),
                side: BorderSide(color: p.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(FinovaRadius.lg),
                onTap: onTap,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: p.accent),
                    const SizedBox(height: FinovaSpacing.xxs),
                    Text(label, style: context.text.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _scanChoice(BuildContext context, WidgetRef ref) async {
    final camera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tomar foto de la factura'),
              onTap: () => Navigator.pop(c, true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.pop(c, false),
            ),
          ],
        ),
      ),
    );
    if (camera == null || !context.mounted) return;
    await scanReceipt(context, ref, camera: camera);
  }
}
