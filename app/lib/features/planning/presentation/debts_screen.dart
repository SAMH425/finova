import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/router/routes.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../../finance/domain/finance_models.dart';
import '../domain/loan_math.dart';
import '../domain/planning_models.dart';

String pct(double v) => '${NumberFormat.decimalPatternDigits(locale: 'es_CO', decimalDigits: 2).format(v * 100)} %';

/// "24,5" → 0.245 (acepta coma o punto decimal).
double? parsePercent(String s) {
  final v = double.tryParse(s.trim().replaceAll('%', '').replaceAll(',', '.'));
  return v == null || v < 0 || v > 1000 ? null : v / 100;
}

class DebtsScreen extends ConsumerWidget {
  const DebtsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debts = ref.watch(debtsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deudas y créditos'),
        actions: [
          IconButton(
            tooltip: 'Simulador de crédito',
            icon: const Icon(Icons.calculate_outlined),
            onPressed: () => context.push(Routes.simulator),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('debt.add'),
        onPressed: () => openDebtForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Deuda'),
      ),
      body: debts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const FinovaErrorView(message: 'No pudimos cargar tus deudas.'),
        data: (list) {
          if (list.isEmpty) {
            return const FinovaEmptyState(
              icon: Icons.account_balance_outlined,
              title: 'Sin deudas registradas',
              message:
                  'Registra créditos, préstamos o dinero que prestaste para ver saldos, intereses y plan de pagos.',
            );
          }
          final owe = list.where((d) => !d.kind.owedToMe).toList();
          final owed = list.where((d) => d.kind.owedToMe).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
            children: [
              if (owe.isNotEmpty) ...[
                Text('DEBO', style: context.text.labelSmall),
                for (final d in owe) _DebtCard(debt: d),
              ],
              if (owed.isNotEmpty) ...[
                const SizedBox(height: FinovaSpacing.md),
                Text('ME DEBEN', style: context.text.labelSmall),
                for (final d in owed) _DebtCard(debt: d),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({required this.debt});
  final Debt debt;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = debt;
    return Padding(
      padding: const EdgeInsets.only(top: FinovaSpacing.sm),
      child: FinovaCard(
        onTap: () => context.push(Routes.debt(d.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(d.name, style: context.text.titleMedium)),
                MoneyText(
                  d.outstanding,
                  style: context.text.titleMedium?.copyWith(color: d.kind.owedToMe ? p.positive : p.negative),
                ),
              ],
            ),
            Text(
              [
                d.kind.label,
                if (d.rateEa > 0) '${pct(d.rateEa)} E.A.',
                if (d.plannedPayment != null) 'Cuota ${MoneyFormatter.format(d.plannedPayment!)}',
              ].join(' · '),
              style: context.text.bodySmall,
            ),
            const SizedBox(height: FinovaSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(FinovaRadius.pill),
              child: LinearProgressIndicator(
                value: d.progress,
                minHeight: 6,
                backgroundColor: p.border,
                color: p.positive,
              ),
            ),
            const SizedBox(height: FinovaSpacing.xxs),
            Text(
              '${(d.progress * 100).round()} % pagado de ${MoneyFormatter.format(d.principal)}',
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class DebtDetailScreen extends ConsumerWidget {
  const DebtDetailScreen({super.key, required this.debtId});
  final String debtId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debt = (ref.watch(debtsProvider).value ?? const <Debt>[]).where((d) => d.id == debtId).firstOrNull;
    if (debt == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const FinovaErrorView(message: 'La deuda no existe o fue cerrada.'),
      );
    }
    final payments = ref.watch(_paymentsProvider(debtId)).value ?? const <DebtPayment>[];
    final p = context.palette;
    final remainingMonths = debt.termMonths == null
        ? null
        : (debt.termMonths! - payments.where((x) => !x.extra).length).clamp(1, 600);
    final projection = debt.settled || remainingMonths == null
        ? null
        : amortize(
            principalMinor: debt.outstanding.minor,
            rateEa: debt.rateEa,
            months: remainingMonths,
            system: debt.system,
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(debt.name),
        actions: [
          IconButton(
            tooltip: 'Editar',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => openDebtForm(context, existing: debt),
          ),
          IconButton(
            tooltip: 'Cerrar deuda',
            icon: const Icon(Icons.archive_outlined),
            onPressed: () async {
              final ok = await confirmDestructive(
                context,
                title: 'Cerrar deuda',
                message: 'Dejará de aparecer en tu lista. Los pagos registrados se conservan.',
                confirmLabel: 'Cerrar',
              );
              if (!ok) return;
              await ref.read(planningRepositoryProvider).archiveDebt(debt.id);
              if (context.mounted) context.pop();
            },
          ),
        ],
      ),
      floatingActionButton: debt.settled
          ? null
          : FloatingActionButton.extended(
              key: const Key('debt.pay'),
              onPressed: () => _payDialog(context, ref, debt, projection),
              icon: const Icon(Icons.payments_outlined),
              label: Text(debt.kind.owedToMe ? 'Registrar cobro' : 'Registrar pago'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
        children: [
          FinovaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatBlockMoney(label: debt.settled ? 'Saldada' : 'Saldo pendiente', value: debt.outstanding),
                const SizedBox(height: FinovaSpacing.sm),
                Text(
                  'Capital ${MoneyFormatter.format(debt.principal)} · Pagado a capital ${MoneyFormatter.format(debt.paidPrincipal)} · Intereses pagados ${MoneyFormatter.format(debt.paidInterest)}',
                  style: context.text.bodySmall,
                ),
                if (debt.rateEa > 0)
                  Text(
                    'Tasa ${pct(debt.rateEa)} E.A. = ${pct(Rates.eaToPeriodic(debt.rateEa))} mensual (${pct(Rates.eaToNominal(debt.rateEa))} N.M.V.)',
                    style: context.text.bodySmall,
                  ),
              ],
            ),
          ),
          if (projection != null) ...[
            const SizedBox(height: FinovaSpacing.md),
            Text('Plan de pagos restante', style: context.text.titleMedium),
            Text(
              '${projection.months} cuotas · Intereses por pagar ${MoneyFormatter.format(Money.fromMinor(projection.totalInterestMinor, debt.principal.currency))}',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: FinovaSpacing.xs),
            AmortizationTable(result: projection, currency: debt.principal.currency, maxRows: 12),
          ],
          const SizedBox(height: FinovaSpacing.md),
          Text('Pagos registrados', style: context.text.titleMedium),
          if (payments.isEmpty)
            Text('Aún no hay pagos.', style: context.text.bodyMedium?.copyWith(color: p.textSecondary))
          else
            for (final x in payments)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: MoneyText(x.amount),
                subtitle: Text(
                  '${DateFormat('d MMM y', 'es_CO').format(x.paidAt)} · Capital ${MoneyFormatter.format(x.principal)} · Interés ${MoneyFormatter.format(x.interest)}${x.extra ? ' · Abono extra' : ''}',
                  style: context.text.bodySmall,
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _payDialog(BuildContext context, WidgetRef ref, Debt debt, AmortizationResult? projection) async {
    final amount = TextEditingController(
      text: projection == null
          ? ''
          : MoneyFormatter.format(Money.fromMinor(projection.firstPaymentMinor, debt.principal.currency))
                .replaceAll(RegExp(r'^[^\d]+'), ''),
    );
    var extra = false;
    String? accountId = debt.accountId;
    final accounts = (ref.read(accountsProvider).value ?? const <Account>[])
        .where((a) => a.currency == debt.principal.currency)
        .toList();
    if (accountId != null && !accounts.any((a) => a.id == accountId)) accountId = null;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: Text(debt.kind.owedToMe ? 'Registrar cobro' : 'Registrar pago'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('debt.payAmount'),
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Importe', errorText: error),
              ),
              if (!debt.kind.owedToMe)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Abono extraordinario a capital'),
                  value: extra,
                  onChanged: (v) => setState(() => extra = v ?? false),
                ),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: accountId,
                decoration: InputDecoration(labelText: debt.kind.owedToMe ? 'Entra a' : 'Sale de'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('No registrar movimiento')),
                  for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (v) => setState(() => accountId = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              key: const Key('debt.paySave'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () async {
                final v = MoneyFormatter.parse(amount.text);
                if (v == null || v <= Decimal.zero) {
                  setState(() => error = 'Importe no válido');
                  return;
                }
                final r = await ref
                    .read(planningRepositoryProvider)
                    .registerDebtPayment(
                      debt.id,
                      amount: Money(v, debt.principal.currency),
                      paidAt: DateTime.now(),
                      extra: extra,
                      fromAccountId: accountId,
                    );
                if (!c.mounted) return;
                switch (r) {
                  case Ok():
                    Navigator.pop(c);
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
    amount.dispose();
  }
}

final _paymentsProvider = StreamProvider.family<List<DebtPayment>, String>(
  (ref, id) => ref.watch(planningRepositoryProvider).watchDebtPayments(id),
);

class StatBlockMoney extends StatelessWidget {
  const StatBlockMoney({super.key, required this.label, required this.value});
  final String label;
  final Money value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.text.labelMedium),
      FittedBox(child: MoneyText(value, style: context.text.displayMedium)),
    ],
  );
}

class AmortizationTable extends StatelessWidget {
  const AmortizationTable({super.key, required this.result, required this.currency, this.maxRows});
  final AmortizationResult result;
  final String currency;
  final int? maxRows;

  @override
  Widget build(BuildContext context) {
    String m(int minor) => MoneyFormatter.format(Money.fromMinor(minor, currency));
    final rows = maxRows == null ? result.rows : result.rows.take(maxRows!).toList();
    final style = context.text.bodySmall?.copyWith(color: context.palette.textPrimary);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingTextStyle: context.text.labelMedium,
        dataTextStyle: style,
        columnSpacing: 18,
        headingRowHeight: 36,
        dataRowMinHeight: 32,
        dataRowMaxHeight: 36,
        columns: const [
          DataColumn(label: Text('#'), numeric: true),
          DataColumn(label: Text('Cuota'), numeric: true),
          DataColumn(label: Text('Interés'), numeric: true),
          DataColumn(label: Text('Capital'), numeric: true),
          DataColumn(label: Text('Saldo'), numeric: true),
        ],
        rows: [
          for (final r in rows)
            DataRow(
              cells: [
                DataCell(Text('${r.period}')),
                DataCell(Text(m(r.paymentMinor + r.extraMinor))),
                DataCell(Text(m(r.interestMinor))),
                DataCell(Text(m(r.principalMinor + r.extraMinor))),
                DataCell(Text(m(r.balanceMinor))),
              ],
            ),
        ],
      ),
    );
  }
}

Future<void> openDebtForm(BuildContext context, {Debt? existing}) => showDialog<void>(
  context: context,
  builder: (_) => _DebtForm(existing: existing),
);

class _DebtForm extends ConsumerStatefulWidget {
  const _DebtForm({this.existing});
  final Debt? existing;

  @override
  ConsumerState<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends ConsumerState<_DebtForm> {
  final _name = TextEditingController();
  final _principal = TextEditingController();
  final _rate = TextEditingController();
  final _term = TextEditingController();
  DebtKind _kind = DebtKind.bankLoan;
  AmortizationSystem _system = AmortizationSystem.french;
  bool _nominal = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = e.name;
      _principal.text = MoneyFormatter.format(e.principal).replaceAll(RegExp(r'^[^\d]+'), '');
      _rate.text = e.rateEa == 0 ? '' : (e.rateEa * 100).toStringAsFixed(2).replaceAll('.', ',');
      _term.text = e.termMonths?.toString() ?? '';
      _kind = e.kind;
      _system = e.system;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _principal, _rate, _term]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final p = MoneyFormatter.parse(_principal.text);
    final rateIn = _rate.text.trim().isEmpty ? 0.0 : parsePercent(_rate.text);
    final term = _term.text.trim().isEmpty ? null : int.tryParse(_term.text.trim());
    if (p == null || p <= Decimal.zero) return setState(() => _error = 'Capital no válido');
    if (rateIn == null) return setState(() => _error = 'Tasa no válida');
    if (_term.text.trim().isNotEmpty && term == null) return setState(() => _error = 'Plazo no válido');
    final ea = _nominal ? Rates.nominalToEa(rateIn) : rateIn;
    final r = await ref
        .read(planningRepositoryProvider)
        .saveDebt(
          DebtDraft(
            name: _name.text,
            kind: _kind,
            principal: Money(p, ref.read(baseCurrencyProvider)),
            rateEa: ea,
            termMonths: term,
            system: _system,
            startDate: widget.existing?.startDate ?? DateTime.now(),
          ),
          id: widget.existing?.id,
        );
    if (!mounted) return;
    switch (r) {
      case Ok():
        Navigator.pop(context);
      case Err(:final failure):
        setState(() => _error = failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Nueva deuda' : 'Editar deuda'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<DebtKind>(
              isExpanded: true,
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: [for (final k in DebtKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
              onChanged: (k) => setState(() => _kind = k ?? _kind),
            ),
            const SizedBox(height: FinovaSpacing.sm),
            TextField(
              key: const Key('debt.name'),
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: FinovaSpacing.sm),
            TextField(
              key: const Key('debt.principal'),
              controller: _principal,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Capital inicial'),
            ),
            const SizedBox(height: FinovaSpacing.sm),
            TextField(
              key: const Key('debt.rate'),
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: _nominal ? 'Tasa N.M.V. % (opcional)' : 'Tasa E.A. % (opcional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('La tasa es nominal mes vencido'),
              subtitle: const Text('Se convierte a E.A. automáticamente'),
              value: _nominal,
              onChanged: (v) => setState(() => _nominal = v),
            ),
            TextField(
              key: const Key('debt.term'),
              controller: _term,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Plazo en meses (opcional)'),
            ),
            const SizedBox(height: FinovaSpacing.sm),
            DropdownButtonFormField<AmortizationSystem>(
              isExpanded: true,
              initialValue: _system,
              decoration: const InputDecoration(labelText: 'Sistema de amortización'),
              items: [for (final s in AmortizationSystem.values) DropdownMenuItem(value: s, child: Text(s.label))],
              onChanged: (s) => setState(() => _system = s ?? _system),
            ),
            if (_error != null) ...[
              const SizedBox(height: FinovaSpacing.sm),
              Text(_error!, style: TextStyle(color: context.palette.negative)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          key: const Key('debt.save'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

/// Simulador: compara dos alternativas (p. ej. sin y con abono extraordinario).
class SimulatorScreen extends StatefulWidget {
  const SimulatorScreen({super.key});

  @override
  State<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends State<SimulatorScreen> {
  final _principal = TextEditingController(text: '20.000.000');
  final _rate = TextEditingController(text: '24');
  final _term = TextEditingController(text: '36');
  final _extra = TextEditingController();
  final _extraMonth = TextEditingController(text: '12');
  AmortizationSystem _system = AmortizationSystem.french;
  ExtraMode _mode = ExtraMode.reduceTerm;
  bool _nominal = false;

  @override
  void dispose() {
    for (final c in [_principal, _rate, _term, _extra, _extraMonth]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = MoneyFormatter.parse(_principal.text);
    final rateIn = parsePercent(_rate.text);
    final n = int.tryParse(_term.text.trim());
    final extra = MoneyFormatter.parse(_extra.text);
    final extraMonth = int.tryParse(_extraMonth.text.trim());
    String? error;
    AmortizationResult? a, b;
    final ea = rateIn == null ? null : (_nominal ? Rates.nominalToEa(rateIn) : rateIn);
    if (p == null || p <= Decimal.zero) {
      error = 'Escribe el valor del crédito';
    } else if (ea == null) {
      error = 'Tasa no válida';
    } else if (n == null || n < 1 || n > 600) {
      error = 'Plazo entre 1 y 600 meses';
    } else {
      final minor = Money(p, 'COP').minor;
      try {
        a = amortize(principalMinor: minor, rateEa: ea, months: n, system: _system);
        if (extra != null && extra > Decimal.zero && extraMonth != null && extraMonth >= 1 && extraMonth < n) {
          b = amortize(
            principalMinor: minor,
            rateEa: ea,
            months: n,
            system: _system,
            extras: [ExtraPayment(period: extraMonth, amountMinor: Money(extra, 'COP').minor, mode: _mode)],
          );
        }
      } on ArgumentError catch (e) {
        error = e.message.toString();
      } on StateError catch (e) {
        error = e.message;
      }
    }
    String m(int minor) => MoneyFormatter.format(Money.fromMinor(minor, 'COP'));
    void rebuild(String _) => setState(() {});

    Widget summary(String title, AmortizationResult r) => Expanded(
      child: FinovaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.text.labelMedium),
            const SizedBox(height: FinovaSpacing.xxs),
            Text(
              _system == AmortizationSystem.french
                  ? 'Cuota ${m(r.firstPaymentMinor)}'
                  : '1.ª cuota ${m(r.firstPaymentMinor)}',
              style: context.text.titleMedium,
            ),
            Text('${r.months} meses', style: context.text.bodySmall),
            Text('Intereses ${m(r.totalInterestMinor)}', style: context.text.bodySmall),
            Text('Total ${m(r.totalPaidMinor)}', style: context.text.bodySmall),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Simulador de crédito')),
      body: ListView(
        padding: const EdgeInsets.all(FinovaSpacing.md),
        children: [
          TextField(
            controller: _principal,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Valor del crédito'),
            onChanged: rebuild,
          ),
          const SizedBox(height: FinovaSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('sim.rate'),
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: _nominal ? 'Tasa N.M.V. %' : 'Tasa E.A. %'),
                  onChanged: rebuild,
                ),
              ),
              const SizedBox(width: FinovaSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _term,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Plazo (meses)'),
                  onChanged: rebuild,
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('La tasa es nominal mes vencido (N.M.V.)'),
            value: _nominal,
            onChanged: (v) => setState(() => _nominal = v),
          ),
          if (ea != null)
            Text('Equivale a ${pct(ea)} E.A. · ${pct(Rates.eaToPeriodic(ea))} mensual', style: context.text.bodySmall),
          const SizedBox(height: FinovaSpacing.sm),
          SegmentedButton<AmortizationSystem>(
            segments: const [
              ButtonSegment(value: AmortizationSystem.french, label: Text('Cuota fija')),
              ButtonSegment(value: AmortizationSystem.german, label: Text('Capital fijo')),
            ],
            selected: {_system},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _system = s.first),
          ),
          const SizedBox(height: FinovaSpacing.md),
          Text('Comparar con un abono extraordinario', style: context.text.titleMedium),
          const SizedBox(height: FinovaSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _extra,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Abono'),
                  onChanged: rebuild,
                ),
              ),
              const SizedBox(width: FinovaSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _extraMonth,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'En el mes'),
                  onChanged: rebuild,
                ),
              ),
            ],
          ),
          const SizedBox(height: FinovaSpacing.xs),
          SegmentedButton<ExtraMode>(
            segments: [for (final e in ExtraMode.values) ButtonSegment(value: e, label: Text(e.label))],
            selected: {_mode},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: FinovaSpacing.md),
          if (error != null)
            Text(error, style: TextStyle(color: context.palette.negative))
          else if (a != null) ...[
            Row(
              children: [
                summary('Sin abono', a),
                if (b != null) ...[const SizedBox(width: FinovaSpacing.sm), summary('Con abono', b)],
              ],
            ),
            if (b != null) ...[
              const SizedBox(height: FinovaSpacing.sm),
              Text(
                'Ahorras ${m(a.totalInterestMinor - b.totalInterestMinor)} en intereses'
                '${a.months > b.months ? ' y ${a.months - b.months} meses' : ''}.',
                style: context.text.bodyLarge?.copyWith(color: context.palette.positive),
              ),
            ],
            const SizedBox(height: FinovaSpacing.md),
            Text('Tabla de amortización', style: context.text.titleMedium),
            AmortizationTable(result: b ?? a, currency: 'COP'),
          ],
        ],
      ),
    );
  }
}
