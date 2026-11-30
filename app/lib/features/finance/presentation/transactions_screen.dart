import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design_system/design_system.dart';
import '../domain/finance_models.dart';
import 'finance_widgets.dart';
import 'transaction_sheet.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(transactionFilterProvider).query;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(transactionFilterProvider);
    final txs = ref.watch(transactionsProvider);
    final setFilter = ref.read(transactionFilterProvider.notifier).set;

    return Scaffold(
      appBar: AppBar(title: const Text('Movimientos')),
      body: Column(
        children: [
          Padding(
            padding: FinovaSpacing.screen,
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(hintText: 'Buscar', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (q) => setFilter(filter.copyWith(query: q)),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: FinovaSpacing.md, vertical: FinovaSpacing.xs),
              children: [
                for (final t in <TxType?>[null, TxType.expense, TxType.income, TxType.transfer])
                  Padding(
                    padding: const EdgeInsets.only(right: FinovaSpacing.xs),
                    child: ChoiceChip(
                      label: Text(t?.label ?? 'Todos'),
                      selected: filter.type == t,
                      onSelected: (_) =>
                          setFilter(t == null ? filter.copyWith(clearType: true) : filter.copyWith(type: t)),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: txs.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => FinovaErrorView(
                message: 'No pudimos cargar los movimientos.',
                onRetry: () => ref.invalidate(transactionsProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  final filtered = filter.query.isNotEmpty || filter.type != null;
                  return FinovaEmptyState(
                    icon: filtered ? Icons.search_off_rounded : Icons.receipt_long_outlined,
                    title: filtered ? 'Sin resultados' : 'Sin movimientos',
                    message: filtered
                        ? 'Prueba con otra búsqueda o filtro.'
                        : 'Toca + para registrar tu primer gasto o ingreso.',
                  );
                }
                final groups = <DateTime, List<FinTransaction>>{};
                for (final t in list) {
                  groups
                      .putIfAbsent(DateTime(t.occurredAt.year, t.occurredAt.month, t.occurredAt.day), () => [])
                      .add(t);
                }
                return ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    for (final e in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          FinovaSpacing.md,
                          FinovaSpacing.md,
                          FinovaSpacing.md,
                          FinovaSpacing.xxs,
                        ),
                        child: Text(_dayLabel(e.key), style: context.text.labelMedium),
                      ),
                      for (final t in e.value)
                        TransactionTile(
                          tx: t,
                          onTap: () => openTransactionSheet(context, existing: t),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _dayLabel(DateTime d) {
    final today = DateTime.now();
    final t = DateTime(today.year, today.month, today.day);
    if (d == t) return 'Hoy';
    if (d == t.subtract(const Duration(days: 1))) return 'Ayer';
    return toBeginningOfSentenceCase(DateFormat("EEEE d 'de' MMMM", 'es_CO').format(d));
  }
}
