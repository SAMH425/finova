import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/router/routes.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../domain/finance_models.dart';
import '../../importing/presentation/import_screen.dart' show TransactionPrefill;
import 'finance_widgets.dart';

/// Abre el registro rápido (nuevo), la edición ([existing]) o una copia ([duplicateOf]).
Future<void> openTransactionSheet(
  BuildContext context, {
  FinTransaction? existing,
  FinTransaction? duplicateOf,
  TransactionPrefill? prefill,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.palette.surface,
    constraints: const BoxConstraints(maxWidth: 560), // en PC no ocupa todo el ancho
    builder: (_) => TransactionSheet(existing: existing, duplicateOf: duplicateOf, prefill: prefill),
  );
}

class TransactionSheet extends ConsumerStatefulWidget {
  const TransactionSheet({super.key, this.existing, this.duplicateOf, this.prefill});
  final FinTransaction? existing;
  final FinTransaction? duplicateOf;
  final TransactionPrefill? prefill;

  @override
  ConsumerState<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends ConsumerState<TransactionSheet> {
  final _amount = TextEditingController();
  final _destAmount = TextEditingController();
  final _description = TextEditingController();
  final _tags = TextEditingController();
  late TxType _type;
  String? _accountId;
  String? _destId;
  String? _categoryId;
  late DateTime _date;
  bool _saving = false;
  String? _amountError;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final src = widget.existing ?? widget.duplicateOf;
    _type = src?.type ?? TxType.expense;
    _accountId = src?.accountId;
    _destId = src?.destinationAccountId;
    _categoryId = src?.categoryId;
    _date = widget.existing?.occurredAt ?? DateTime.now();
    if (src != null) {
      _amount.text = _plain(src.amount);
      if (src.destinationAmount != null) _destAmount.text = _plain(src.destinationAmount!);
      _description.text = src.description;
      _tags.text = src.tags.join(', ');
    }
    final pre = widget.prefill;
    if (src == null && pre != null) {
      if (pre.amount != null) _amount.text = _plain(Money(pre.amount!, 'COP'));
      _description.text = pre.description;
      _categoryId = pre.categoryId;
      if (pre.date != null) _date = pre.date!;
    }
  }

  static String _plain(Money m) => MoneyFormatter.format(m).replaceAll(RegExp(r'^[^\d]+'), '');

  @override
  void dispose() {
    _amount.dispose();
    _destAmount.dispose();
    _description.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _save(List<Account> accounts) async {
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final parsed = MoneyFormatter.parse(_amount.text);
    setState(() => _amountError = parsed == null || parsed.sign <= 0 ? 'Escribe un importe mayor que cero' : null);
    if (_amountError != null || account == null) return;

    final dest = accounts.where((a) => a.id == _destId).firstOrNull;
    final destParsed = MoneyFormatter.parse(_destAmount.text);
    final draft = TransactionDraft(
      type: _type,
      accountId: account.id,
      destinationAccountId: _type == TxType.transfer ? _destId : null,
      amount: Money(parsed!, account.currency),
      destinationAmount:
          _type == TxType.transfer && dest != null && dest.currency != account.currency && destParsed != null
          ? Money(destParsed, dest.currency)
          : null,
      categoryId: _type.categoryKind == null ? null : _categoryId,
      description: _description.text,
      tags: _tags.text.split(','),
      occurredAt: _date,
    );

    setState(() => _saving = true);
    final repo = ref.read(financeRepositoryProvider);
    final result = _editing
        ? await repo.updateTransaction(widget.existing!.id, draft)
        : await repo.createTransaction(draft);
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Ok():
        Navigator.pop(context);
        showFinovaMessage(context, _editing ? 'Movimiento actualizado' : '${_type.label} registrado');
      case Err(:final failure):
        showFinovaMessage(context, failure.message);
    }
  }

  Future<void> _delete() async {
    final tx = widget.existing!;
    final ok = await confirmDestructive(
      context,
      title: 'Eliminar movimiento',
      message: 'Se quitará "${tx.title}" de tus saldos.',
      confirmLabel: 'Eliminar',
    );
    if (!ok || !mounted) return;
    final repo = ref.read(financeRepositoryProvider);
    final result = await repo.deleteTransaction(tx.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result is Ok ? 'Movimiento eliminado' : (result as Err).failure.message),
          action: result is Ok
              ? SnackBarAction(label: 'Deshacer', onPressed: () => repo.restoreTransaction(tx.id))
              : null,
        ),
      );
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 366)),
    );
    if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final p = context.palette;

    if (accounts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(FinovaSpacing.lg, 0, FinovaSpacing.lg, FinovaSpacing.xl),
        child: FinovaEmptyState(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Primero crea una cuenta',
          message: 'Los movimientos salen o entran de una cuenta: efectivo, banco o tarjeta.',
          action: FilledButton(
            onPressed: () {
              Navigator.pop(context);
              context.push(Routes.accountNew);
            },
            child: const Text('Crear cuenta'),
          ),
        ),
      );
    }

    _accountId ??= accounts.first.id;
    final account = accounts.firstWhere((a) => a.id == _accountId, orElse: () => accounts.first);
    _accountId = account.id;
    final destOptions = accounts.where((a) => a.id != account.id).toList();
    if (_type == TxType.transfer && (_destId == null || _destId == account.id) && destOptions.isNotEmpty) {
      _destId = destOptions.first.id;
    }
    final dest = accounts.where((a) => a.id == _destId).firstOrNull;
    final kind = _type.categoryKind;
    final cats = categories.where((c) => c.kind == kind).toList();
    if (_categoryId != null && !cats.any((c) => c.id == _categoryId)) _categoryId = null;

    final quickTypes = [TxType.expense, TxType.income, TxType.transfer];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, FinovaSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(_editing ? 'Editar movimiento' : 'Nuevo movimiento', style: context.text.titleLarge),
                ),
                if (_editing) ...[
                  IconButton(
                    tooltip: 'Duplicar',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () {
                      final tx = widget.existing!;
                      Navigator.pop(context);
                      openTransactionSheet(context, duplicateOf: tx);
                    },
                  ),
                  IconButton(
                    tooltip: 'Eliminar',
                    icon: Icon(Icons.delete_outline_rounded, color: p.negative),
                    onPressed: _delete,
                  ),
                ],
              ],
            ),
            const SizedBox(height: FinovaSpacing.md),
            if (quickTypes.contains(_type))
              SegmentedButton<TxType>(
                segments: [for (final t in quickTypes) ButtonSegment(value: t, label: Text(t.label))],
                selected: {_type},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _type = s.first),
              )
            else
              Text(_type.label, style: context.text.labelLarge),
            const SizedBox(height: FinovaSpacing.lg),
            TextField(
              key: const Key('tx.amount'),
              controller: _amount,
              autofocus: !_editing,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.center,
              style: context.text.displayMedium,
              decoration: InputDecoration(
                hintText: '0',
                prefixText: account.currency == 'COP' ? r'$ ' : '${account.currency} ',
                errorText: _amountError,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
            const SizedBox(height: FinovaSpacing.md),
            _AccountPicker(
              label: _type == TxType.transfer ? 'Desde' : (_type == TxType.income ? 'Entra a' : 'Sale de'),
              accounts: accounts,
              selected: account.id,
              onChanged: (id) => setState(() => _accountId = id),
            ),
            if (_type == TxType.transfer) ...[
              const SizedBox(height: FinovaSpacing.sm),
              if (destOptions.isEmpty)
                Text(
                  'Necesitas una segunda cuenta para transferir.',
                  style: context.text.bodySmall?.copyWith(color: p.warning),
                )
              else
                _AccountPicker(
                  label: 'Hacia',
                  accounts: destOptions,
                  selected: _destId!,
                  onChanged: (id) => setState(() => _destId = id),
                ),
              if (dest != null && dest.currency != account.currency) ...[
                const SizedBox(height: FinovaSpacing.sm),
                FinovaTextField(
                  label: 'Llega a destino (${dest.currency})',
                  controller: _destAmount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ],
            ],
            if (kind != null) ...[
              const SizedBox(height: FinovaSpacing.md),
              Text('Categoría', style: context.text.labelMedium),
              const SizedBox(height: FinovaSpacing.xs),
              Wrap(
                spacing: FinovaSpacing.xs,
                runSpacing: FinovaSpacing.xs,
                children: [
                  for (final c in cats)
                    ChoiceChip(
                      avatar: Icon(categoryIcon(c.icon), size: 18),
                      label: Text(c.name),
                      selected: c.id == _categoryId,
                      onSelected: (s) => setState(() => _categoryId = s ? c.id : null),
                    ),
                ],
              ),
            ],
            const SizedBox(height: FinovaSpacing.md),
            FinovaTextField(label: 'Descripción (opcional)', controller: _description),
            const SizedBox(height: FinovaSpacing.sm),
            FinovaTextField(
              key: const Key('tx.tags'),
              label: 'Etiquetas, separadas por coma (opcional)',
              controller: _tags,
            ),
            _TagSuggestions(controller: _tags),
            const SizedBox(height: FinovaSpacing.xs),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(DateFormat("EEEE d 'de' MMMM y", 'es_CO').format(_date)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _pickDate,
            ),
            const SizedBox(height: FinovaSpacing.md),
            FinovaButton(
              key: const Key('tx.save'),
              label: _editing ? 'Guardar cambios' : 'Registrar',
              loading: _saving,
              onPressed: _type == TxType.transfer && destOptions.isEmpty ? null : () => _save(accounts),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountPicker extends StatelessWidget {
  const _AccountPicker({required this.label, required this.accounts, required this.selected, required this.onChanged});
  final String label;
  final List<Account> accounts;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: selected,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final a in accounts)
          DropdownMenuItem(
            value: a.id,
            child: Row(
              children: [
                Icon(accountIcon(a.type), size: 18),
                const SizedBox(width: FinovaSpacing.xs),
                Flexible(child: Text(a.name, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
      ],
      onChanged: (v) => v == null ? null : onChanged(v),
    );
  }
}

/// Etiquetas usadas antes, para agregarlas con un toque.
class _TagSuggestions extends ConsumerWidget {
  const _TagSuggestions({required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(tagNamesProvider).value ?? const <String>[];
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final current = value.text.split(',').map((t) => t.trim().toLowerCase()).toSet();
        final options = all.where((t) => !current.contains(t.toLowerCase())).take(8).toList();
        if (options.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: FinovaSpacing.xs),
          child: Wrap(
            spacing: FinovaSpacing.xs,
            children: [
              for (final t in options)
                ActionChip(
                  label: Text('#$t'),
                  onPressed: () {
                    final parts = controller.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
                      ..add(t);
                    controller.text = parts.join(', ');
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
