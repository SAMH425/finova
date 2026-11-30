import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../domain/finance_models.dart';
import 'finance_widgets.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgets = ref.watch(budgetsProvider);
    final month = toBeginningOfSentenceCase(DateFormat('MMMM y', 'es_CO').format(ref.watch(clockProvider)()));
    return Scaffold(
      appBar: AppBar(title: const Text('Presupuestos')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('budget.add'),
        onPressed: () => openBudgetForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo'),
      ),
      body: budgets.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const FinovaErrorView(message: 'No pudimos cargar tus presupuestos.'),
        data: (list) => list.isEmpty
            ? const FinovaEmptyState(
                icon: Icons.donut_large_rounded,
                title: 'Sin presupuestos',
                message:
                    'Define cuánto quieres gastar al mes, en total o por categoría. Te avisamos al 50, 75, 90 y 100 %.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: FinovaSpacing.sm),
                    child: Text(month, style: context.text.labelMedium),
                  ),
                  for (final b in list) ...[
                    BudgetCard(
                      budget: b,
                      onTap: () => openBudgetForm(context, ref, existing: b),
                    ),
                    const SizedBox(height: FinovaSpacing.sm),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Color según el umbral alcanzado: normal, advertencia (≥75 %) o excedido (≥100 %).
Color budgetColor(BuildContext context, Budget b) {
  final p = context.palette;
  final t = b.reachedThreshold ?? 0;
  return t >= 100 ? p.negative : (t >= 75 ? p.warning : p.accent);
}

class BudgetCard extends StatelessWidget {
  const BudgetCard({super.key, required this.budget, this.onTap, this.compact = false});
  final Budget budget;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final b = budget;
    final color = budgetColor(context, b);
    final over = b.remaining.isNegative;
    return FinovaCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: b.categoryId == null ? Icons.donut_large_rounded : categoryIcon(b.categoryIcon),
                size: 32,
              ),
              const SizedBox(width: FinovaSpacing.sm),
              Expanded(child: Text(b.name, style: context.text.titleMedium)),
              Text('${b.percent} %', style: context.text.titleMedium?.copyWith(color: color)),
            ],
          ),
          const SizedBox(height: FinovaSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(FinovaRadius.pill),
            child: LinearProgressIndicator(
              value: (b.percent / 100).clamp(0, 1).toDouble(),
              minHeight: 8,
              backgroundColor: context.palette.border,
              color: color,
            ),
          ),
          const SizedBox(height: FinovaSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${MoneyFormatter.format(b.spent)} de ${MoneyFormatter.format(b.limit)}',
                  style: context.text.bodySmall,
                ),
              ),
              Text(
                over
                    ? 'Excedido ${MoneyFormatter.format(-b.remaining)}'
                    : 'Quedan ${MoneyFormatter.format(b.remaining)}',
                style: context.text.bodySmall?.copyWith(color: over ? context.palette.negative : null),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> openBudgetForm(BuildContext context, WidgetRef ref, {Budget? existing}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _BudgetForm(existing: existing),
  );
}

class _BudgetForm extends ConsumerStatefulWidget {
  const _BudgetForm({this.existing});
  final Budget? existing;

  @override
  ConsumerState<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<_BudgetForm> {
  final _limit = TextEditingController();
  String? _categoryId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _categoryId = e.categoryId;
      _limit.text = MoneyFormatter.format(e.limit).replaceAll(RegExp(r'^[^\d]+'), '');
    }
  }

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = MoneyFormatter.parse(_limit.text);
    if (v == null || v <= Decimal.zero) {
      setState(() => _error = 'Escribe un límite mayor que cero');
      return;
    }
    setState(() => _saving = true);
    final r = await ref
        .read(financeRepositoryProvider)
        .saveBudget(
          BudgetDraft(categoryId: _categoryId, limit: Money(v, ref.read(baseCurrencyProvider))),
          id: widget.existing?.id,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (r) {
      case Ok():
        Navigator.pop(context);
      case Err(:final failure):
        setState(() => _error = failure.message);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDestructive(
      context,
      title: 'Eliminar presupuesto',
      message: 'Se eliminará "${widget.existing!.name}". Tus movimientos no cambian.',
      confirmLabel: 'Eliminar',
    );
    if (!ok || !mounted) return;
    await ref.read(financeRepositoryProvider).archiveBudget(widget.existing!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cats = (ref.watch(categoriesProvider).value ?? const <Category>[])
        .where((c) => c.kind == CategoryKind.expense)
        .toList();
    return AlertDialog(
      title: Text(widget.existing == null ? 'Nuevo presupuesto mensual' : 'Editar presupuesto'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: _categoryId,
            decoration: const InputDecoration(labelText: 'Aplica a'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Todos los gastos')),
              for (final c in cats) DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: widget.existing == null ? (v) => setState(() => _categoryId = v) : null,
          ),
          const SizedBox(height: FinovaSpacing.md),
          TextField(
            key: const Key('budget.limit'),
            controller: _limit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Límite al mes', errorText: _error),
          ),
        ],
      ),
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(foregroundColor: context.palette.negative),
            child: const Text('Eliminar'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          key: const Key('budget.save'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
