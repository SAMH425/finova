import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../../profile/domain/profile.dart';
import '../domain/finance_models.dart';
import 'finance_widgets.dart';

/// Crear (accountId == null) o editar una cuenta.
class AccountFormScreen extends ConsumerStatefulWidget {
  const AccountFormScreen({super.key, this.accountId});
  final String? accountId;

  @override
  ConsumerState<AccountFormScreen> createState() => _AccountFormScreenState();
}

class _AccountFormScreenState extends ConsumerState<AccountFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _institution = TextEditingController();
  final _balance = TextEditingController();
  final _limit = TextEditingController();
  final _statement = TextEditingController();
  final _due = TextEditingController();
  AccountType _type = AccountType.bank;
  String? _currency;
  int _color = accountColors.first;
  bool _loaded = false;
  bool _saving = false;
  Account? _existing;

  bool get _isCard => _type == AccountType.creditCard;

  @override
  void dispose() {
    for (final c in [_name, _institution, _balance, _limit, _statement, _due]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _plain(Money m) => MoneyFormatter.format(m).replaceAll(RegExp(r'^[^\d]+'), '');

  void _load(List<Account> all) {
    if (_loaded) return;
    _loaded = true;
    if (widget.accountId == null) return;
    final a = all.where((x) => x.id == widget.accountId).firstOrNull;
    if (a == null) return;
    _existing = a;
    _name.text = a.name;
    _institution.text = a.institution ?? '';
    _type = a.type;
    _currency = a.currency;
    _color = a.color ?? _color;
    // Para tarjetas se edita la deuda inicial como número positivo.
    _balance.text = _plain(a.isCreditCard ? -a.openingBalance : a.openingBalance);
    if (a.openingBalance.isZero) _balance.text = '';
    if (a.creditLimit != null) _limit.text = _plain(a.creditLimit!);
    _statement.text = a.statementDay?.toString() ?? '';
    _due.text = a.paymentDueDay?.toString() ?? '';
  }

  String? _moneyValidator(String? v, {bool required = false}) {
    if (v == null || v.trim().isEmpty) return required ? 'Requerido' : null;
    return MoneyFormatter.parse(v) == null ? 'Importe no válido' : null;
  }

  String? _dayValidator(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final d = int.tryParse(v.trim());
    return d == null || d < 1 || d > 31 ? 'Día entre 1 y 31' : null;
  }

  Future<void> _save(String currency) async {
    if (!_form.currentState!.validate()) return;
    final balance = MoneyFormatter.parse(_balance.text) ?? Money.zero().amount;
    final limit = MoneyFormatter.parse(_limit.text);
    final draft = AccountDraft(
      name: _name.text,
      type: _type,
      currency: currency,
      institution: _institution.text,
      color: _color,
      // Deuda inicial de tarjeta se guarda como saldo negativo.
      openingBalance: Money(_isCard ? -balance : balance, currency),
      creditLimit: _isCard && limit != null ? Money(limit, currency) : null,
      statementDay: _isCard ? int.tryParse(_statement.text.trim()) : null,
      paymentDueDay: _isCard ? int.tryParse(_due.text.trim()) : null,
    );
    setState(() => _saving = true);
    final repo = ref.read(financeRepositoryProvider);
    final Result<Object?> result = _existing == null
        ? await repo.createAccount(draft)
        : await repo.updateAccount(_existing!.id, draft);
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Ok():
        context.pop();
        showFinovaMessage(context, _existing == null ? 'Cuenta creada' : 'Cuenta actualizada');
      case Err(:final failure):
        showFinovaMessage(context, failure.message);
    }
  }

  Future<void> _archive() async {
    final ok = await confirmDestructive(
      context,
      title: 'Archivar cuenta',
      message: 'La cuenta dejará de aparecer y de sumar a tu patrimonio. Sus movimientos se conservan.',
      confirmLabel: 'Archivar',
    );
    if (!ok || !mounted) return;
    final r = await ref.read(financeRepositoryProvider).setAccountArchived(_existing!.id, true);
    if (!mounted) return;
    if (r is Ok) {
      context.pop();
      showFinovaMessage(context, 'Cuenta archivada');
    } else {
      showFinovaMessage(context, (r as Err).failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final base = ref.watch(baseCurrencyProvider);
    return accounts.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => const Scaffold(body: FinovaErrorView(message: 'No pudimos cargar la cuenta.')),
      data: (all) {
        _load(all);
        if (widget.accountId != null && _existing == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const FinovaErrorView(message: 'La cuenta no existe o fue archivada.'),
          );
        }
        final currency = _currency ?? base;
        return Scaffold(
          appBar: AppBar(
            title: Text(_existing == null ? 'Nueva cuenta' : 'Editar cuenta'),
            actions: [
              if (_existing != null)
                IconButton(tooltip: 'Archivar', icon: const Icon(Icons.archive_outlined), onPressed: _archive),
            ],
          ),
          body: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(FinovaSpacing.md),
              children: [
                DropdownButtonFormField<AccountType>(
                  isExpanded: true,
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: 'Tipo'),
                  items: [
                    for (final t in AccountType.values)
                      DropdownMenuItem(
                        value: t,
                        child: Row(children: [Icon(accountIcon(t), size: 18), const SizedBox(width: 8), Text(t.label)]),
                      ),
                  ],
                  onChanged: (t) => setState(() => _type = t ?? _type),
                ),
                const SizedBox(height: FinovaSpacing.md),
                FinovaTextField(
                  key: const Key('account.name'),
                  label: 'Nombre',
                  controller: _name,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Escribe un nombre'
                      : (v.trim().length > 60 ? 'Máximo 60' : null),
                ),
                const SizedBox(height: FinovaSpacing.md),
                FinovaTextField(label: 'Entidad (opcional)', controller: _institution),
                const SizedBox(height: FinovaSpacing.md),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: currency,
                  decoration: const InputDecoration(labelText: 'Moneda'),
                  items: [
                    for (final e in supportedCurrencies.entries)
                      DropdownMenuItem(value: e.key, child: Text('${e.key} · ${e.value}')),
                  ],
                  onChanged: (c) => setState(() => _currency = c),
                ),
                const SizedBox(height: FinovaSpacing.md),
                FinovaTextField(
                  key: const Key('account.balance'),
                  label: _isCard ? 'Deuda actual (opcional)' : 'Saldo actual',
                  controller: _balance,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  validator: _moneyValidator,
                ),
                if (_isCard) ...[
                  const SizedBox(height: FinovaSpacing.md),
                  FinovaTextField(
                    key: const Key('account.limit'),
                    label: 'Cupo total',
                    controller: _limit,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) => _moneyValidator(v, required: true),
                  ),
                  const SizedBox(height: FinovaSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: FinovaTextField(
                          label: 'Día de corte',
                          controller: _statement,
                          keyboardType: TextInputType.number,
                          validator: _dayValidator,
                        ),
                      ),
                      const SizedBox(width: FinovaSpacing.sm),
                      Expanded(
                        child: FinovaTextField(
                          label: 'Día de pago',
                          controller: _due,
                          keyboardType: TextInputType.number,
                          validator: _dayValidator,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: FinovaSpacing.lg),
                Text('Color', style: context.text.labelMedium),
                const SizedBox(height: FinovaSpacing.xs),
                Wrap(
                  spacing: FinovaSpacing.sm,
                  children: [
                    for (final c in accountColors)
                      Semantics(
                        label: 'Color',
                        selected: c == _color,
                        button: true,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => setState(() => _color = c),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: c == _color ? Border.all(color: context.palette.textPrimary, width: 2.5) : null,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: FinovaSpacing.xl),
                FinovaButton(
                  key: const Key('account.save'),
                  label: 'Guardar',
                  loading: _saving,
                  onPressed: () => _save(currency),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
