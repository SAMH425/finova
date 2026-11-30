import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../../finance/domain/finance_models.dart';
import '../domain/planning_models.dart';

IconData reminderIcon(ReminderKind k) => switch (k) {
  ReminderKind.payment => Icons.bolt_outlined,
  ReminderKind.installment || ReminderKind.card => Icons.credit_card_outlined,
  ReminderKind.subscription => Icons.autorenew_rounded,
  ReminderKind.transfer => Icons.swap_horiz_rounded,
  ReminderKind.collection => Icons.call_received_rounded,
  ReminderKind.event => Icons.event_outlined,
  ReminderKind.task => Icons.check_box_outlined,
  ReminderKind.personal => Icons.sticky_note_2_outlined,
  ReminderKind.goal => Icons.flag_outlined,
};

/// Una ocurrencia concreta de un recordatorio en una fecha.
typedef Occurrence = ({Reminder reminder, DateTime at});

List<Occurrence> occurrencesInMonth(List<Reminder> reminders, DateTime month) {
  final from = DateTime(month.year, month.month);
  final to = DateTime(month.year, month.month + 1);
  return [
    for (final r in reminders)
      for (final at in occurrencesBetween(r.dueAt, r.repeat, r.repeatInterval, from, to)) (reminder: r, at: at),
  ]..sort((a, b) => a.at.compareTo(b.at));
}

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _month;
  late DateTime _day;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _month = DateTime(now.year, now.month);
    _day = DateTime(now.year, now.month, now.day);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reminders = ref.watch(pendingRemindersProvider).value ?? const <Reminder>[];
    final occ = occurrencesInMonth(reminders, _month);
    final byDay = <int, List<Occurrence>>{};
    for (final o in occ) {
      byDay.putIfAbsent(o.at.day, () => []).add(o);
    }
    final today = ref.watch(clockProvider)();
    final firstWeekday = DateTime(_month.year, _month.month).weekday; // 1 = lunes
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final selected = _day.month == _month.month ? (byDay[_day.day] ?? const <Occurrence>[]) : const <Occurrence>[];
    final overdue = reminders.where((r) => r.dueAt.isBefore(DateTime(today.year, today.month, today.day))).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Calendario')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('reminder.add'),
        onPressed: () => openReminderForm(context, initialDate: _day),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Recordatorio'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
        children: [
          if (overdue.isNotEmpty) ...[
            Text('VENCIDOS', style: context.text.labelSmall?.copyWith(color: p.negative)),
            for (final r in overdue) ReminderTile(reminder: r, at: r.dueAt, overdue: true),
            const SizedBox(height: FinovaSpacing.md),
          ],
          Row(
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              ),
              Expanded(
                child: Text(
                  toBeginningOfSentenceCase(DateFormat('MMMM y', 'es_CO').format(_month)),
                  textAlign: TextAlign.center,
                  style: context.text.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Mes siguiente',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              ),
            ],
          ),
          Row(
            children: [
              for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                Expanded(
                  child: Center(child: Text(d, style: context.text.labelSmall)),
                ),
            ],
          ),
          const SizedBox(height: FinovaSpacing.xs),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 1; i < firstWeekday; i++) const SizedBox.shrink(),
              for (var d = 1; d <= daysInMonth; d++)
                _DayCell(
                  day: d,
                  selected: _day == DateTime(_month.year, _month.month, d),
                  today: today.year == _month.year && today.month == _month.month && today.day == d,
                  count: byDay[d]?.length ?? 0,
                  onTap: () => setState(() => _day = DateTime(_month.year, _month.month, d)),
                ),
            ],
          ),
          const SizedBox(height: FinovaSpacing.md),
          Text(
            toBeginningOfSentenceCase(DateFormat("EEEE d 'de' MMMM", 'es_CO').format(_day)),
            style: context.text.titleMedium,
          ),
          if (selected.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: FinovaSpacing.md),
              child: Text(
                'Nada programado este día.',
                style: context.text.bodyMedium?.copyWith(color: p.textSecondary),
              ),
            )
          else
            for (final o in selected) ReminderTile(reminder: o.reminder, at: o.at),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.selected,
    required this.today,
    required this.count,
    required this.onTap,
  });
  final int day;
  final bool selected;
  final bool today;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Día $day${count > 0 ? ', $count recordatorios' : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(FinovaRadius.md),
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: selected ? p.accent : null,
            borderRadius: BorderRadius.circular(FinovaRadius.md),
            border: today && !selected ? Border.all(color: p.accent) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$day', style: context.text.bodyMedium?.copyWith(color: selected ? p.onAccent : null)),
              const SizedBox(height: 2),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: count == 0 ? Colors.transparent : (selected ? p.onAccent : p.accent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila de recordatorio con acción de completar.
class ReminderTile extends ConsumerWidget {
  const ReminderTile({super.key, required this.reminder, required this.at, this.overdue = false});
  final Reminder reminder;
  final DateTime at;
  final bool overdue;

  Future<void> _complete(BuildContext context, WidgetRef ref) async {
    final r = reminder;
    String? accountId;
    if (r.kind.isPayment && r.amount != null) {
      final accounts = (ref.read(accountsProvider).value ?? const <Account>[])
          .where((a) => a.currency == r.amount!.currency)
          .toList();
      if (accounts.isNotEmpty) {
        final choice = await showDialog<String>(
          context: context,
          builder: (c) => SimpleDialog(
            title: Text('¿Registrar el pago de ${MoneyFormatter.format(r.amount!)}?'),
            children: [
              for (final a in accounts)
                SimpleDialogOption(onPressed: () => Navigator.pop(c, a.id), child: Text('Sí, desde ${a.name}')),
              SimpleDialogOption(onPressed: () => Navigator.pop(c, ''), child: const Text('Solo marcar como hecho')),
            ],
          ),
        );
        if (choice == null) return;
        accountId = choice.isEmpty ? null : choice;
      }
    }
    final res = await ref.read(planningRepositoryProvider).completeReminder(r.id, registerFromAccountId: accountId);
    if (!context.mounted) return;
    showFinovaMessage(context, switch (res) {
      Ok() =>
        r.repeat == Repeat.none
            ? 'Hecho'
            : 'Hecho. Próximo: ${DateFormat('d MMM', 'es_CO').format(nextOccurrence(r.dueAt, r.dueAt, r.repeat, r.repeatInterval))}',
      Err(:final failure) => failure.message,
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final r = reminder;
    final isNext = at == r.dueAt; // solo la ocurrencia pendiente actual se puede completar
    final when = r.allDay ? DateFormat('d MMM', 'es_CO').format(at) : DateFormat('d MMM, h:mm a', 'es_CO').format(at);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => openReminderForm(context, existing: r),
      leading: Icon(
        reminderIcon(r.kind),
        color: overdue ? p.negative : (r.priority == Priority.high ? p.warning : p.accent),
      ),
      title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          when,
          r.kind.label,
          if (r.repeat != Repeat.none) r.repeat.label,
          if (r.amount != null) MoneyFormatter.format(r.amount!),
        ].join(' · '),
        style: context.text.bodySmall?.copyWith(color: overdue ? p.negative : null),
      ),
      trailing: isNext
          ? IconButton(
              tooltip: 'Marcar como hecho',
              icon: const Icon(Icons.check_circle_outline_rounded),
              onPressed: () => _complete(context, ref),
            )
          : null,
    );
  }
}

Future<void> openReminderForm(BuildContext context, {Reminder? existing, DateTime? initialDate, ReminderKind? kind}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    backgroundColor: context.palette.surface,
    builder: (_) => ReminderForm(existing: existing, initialDate: initialDate, kind: kind),
  );
}

class ReminderForm extends ConsumerStatefulWidget {
  const ReminderForm({super.key, this.existing, this.initialDate, this.kind});
  final Reminder? existing;
  final DateTime? initialDate;
  final ReminderKind? kind;

  @override
  ConsumerState<ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends ConsumerState<ReminderForm> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late ReminderKind _kind;
  late DateTime _date;
  TimeOfDay? _time;
  Repeat _repeat = Repeat.none;
  Set<int> _offsets = {1440};
  Priority _priority = Priority.normal;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _kind = e?.kind ?? widget.kind ?? ReminderKind.payment;
    final now = DateTime.now();
    _date = e?.dueAt ?? widget.initialDate ?? DateTime(now.year, now.month, now.day);
    if (e != null) {
      _title.text = e.title;
      if (e.amount != null) _amount.text = MoneyFormatter.format(e.amount!).replaceAll(RegExp(r'^[^\d]+'), '');
      if (!e.allDay) _time = TimeOfDay.fromDateTime(e.dueAt);
      _repeat = e.repeat;
      _offsets = e.notifyOffsets.toSet();
      _priority = e.priority;
    } else if (_kind == ReminderKind.subscription) {
      _repeat = Repeat.monthly;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amountText = _amount.text.trim();
    final parsed = amountText.isEmpty ? null : MoneyFormatter.parse(amountText);
    if (amountText.isNotEmpty && parsed == null) {
      setState(() => _error = 'Importe no válido');
      return;
    }
    final t = _time;
    final due = t == null ? _date : DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ref
        .read(planningRepositoryProvider)
        .saveReminder(
          ReminderDraft(
            title: _title.text,
            kind: _kind,
            dueAt: due,
            allDay: t == null,
            repeat: _repeat,
            notifyOffsets: _offsets.toList(),
            priority: _priority,
            amount: parsed == null ? null : Money(parsed, ref.read(baseCurrencyProvider)),
          ),
          id: widget.existing?.id,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (res) {
      case Ok():
        Navigator.pop(context);
      case Err(:final failure):
        setState(() => _error = failure.message);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDestructive(
      context,
      title: 'Eliminar recordatorio',
      message: 'Se eliminará "${widget.existing!.title}" y sus avisos.',
      confirmLabel: 'Eliminar',
    );
    if (!ok || !mounted) return;
    await ref.read(planningRepositoryProvider).deleteReminder(widget.existing!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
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
                  child: Text(
                    widget.existing == null ? 'Nuevo recordatorio' : 'Editar recordatorio',
                    style: context.text.titleLarge,
                  ),
                ),
                if (widget.existing != null)
                  IconButton(tooltip: 'Eliminar', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
              ],
            ),
            const SizedBox(height: FinovaSpacing.md),
            DropdownButtonFormField<ReminderKind>(
              isExpanded: true,
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: [for (final k in ReminderKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
              onChanged: (k) => setState(() => _kind = k ?? _kind),
            ),
            const SizedBox(height: FinovaSpacing.md),
            FinovaTextField(key: const Key('reminder.title'), label: 'Título', controller: _title),
            const SizedBox(height: FinovaSpacing.md),
            FinovaTextField(
              key: const Key('reminder.amount'),
              label: 'Importe (opcional)',
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: FinovaSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text(DateFormat('d MMM y', 'es_CO').format(_date)),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setState(() => _date = d);
                    },
                  ),
                ),
                const SizedBox(width: FinovaSpacing.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(_time == null ? 'Todo el día' : _time!.format(context)),
                    onPressed: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0),
                      );
                      setState(() => _time = t);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: FinovaSpacing.md),
            DropdownButtonFormField<Repeat>(
              isExpanded: true,
              initialValue: _repeat,
              decoration: const InputDecoration(labelText: 'Repetición'),
              items: [for (final r in Repeat.values) DropdownMenuItem(value: r, child: Text(r.label))],
              onChanged: (r) => setState(() => _repeat = r ?? _repeat),
            ),
            const SizedBox(height: FinovaSpacing.md),
            Text('Avisarme', style: context.text.labelMedium),
            Wrap(
              spacing: FinovaSpacing.xs,
              children: [
                for (final e in notifyOptions.entries)
                  FilterChip(
                    label: Text(e.value),
                    selected: _offsets.contains(e.key),
                    onSelected: (s) => setState(() => s ? _offsets.add(e.key) : _offsets.remove(e.key)),
                  ),
              ],
            ),
            const SizedBox(height: FinovaSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Prioridad alta'),
              value: _priority == Priority.high,
              onChanged: (v) => setState(() => _priority = v ? Priority.high : Priority.normal),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: context.palette.negative)),
            const SizedBox(height: FinovaSpacing.sm),
            FinovaButton(key: const Key('reminder.save'), label: 'Guardar', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subs = (ref.watch(pendingRemindersProvider).value ?? const <Reminder>[])
        .where((r) => r.kind == ReminderKind.subscription)
        .toList();
    final base = ref.watch(baseCurrencyProvider);
    final total = subs.fold<Money>(
      Money.zero(base),
      (sum, r) => r.monthlyEquivalent?.currency == base ? sum + r.monthlyEquivalent! : sum,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Suscripciones')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openReminderForm(context, kind: ReminderKind.subscription),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Suscripción'),
      ),
      body: subs.isEmpty
          ? const FinovaEmptyState(
              icon: Icons.autorenew_rounded,
              title: 'Sin suscripciones',
              message: 'Agrega Netflix, Spotify, gimnasio… y te avisamos antes de cada cobro.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
              children: [
                FinovaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total al mes', style: context.text.labelMedium),
                      MoneyText(total, style: context.text.displayMedium),
                      Text(
                        'Al año: ${MoneyFormatter.format(Money.fromMinor(total.minor * 12, base))}',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: FinovaSpacing.sm),
                for (final r in subs) ReminderTile(reminder: r, at: r.dueAt),
              ],
            ),
    );
  }
}
