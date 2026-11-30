import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/router/routes.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../domain/finance_models.dart';
import 'finance_widgets.dart';

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cuentas'),
        actions: [
          IconButton(
            tooltip: 'Agregar cuenta',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.push(Routes.accountNew),
          ),
        ],
      ),
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            FinovaErrorView(message: 'No pudimos cargar tus cuentas.', onRetry: () => ref.invalidate(accountsProvider)),
        data: (list) {
          if (list.isEmpty) {
            return FinovaEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Sin cuentas',
              message: 'Agrega efectivo, cuentas bancarias, billeteras digitales o tarjetas de crédito.',
              action: FilledButton(
                onPressed: () => context.push(Routes.accountNew),
                child: const Text('Agregar cuenta'),
              ),
            );
          }
          final assets = list.where((a) => !a.isCreditCard).toList();
          final cards = list.where((a) => a.isCreditCard).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
            children: [
              if (assets.isNotEmpty) ..._group(context, 'Cuentas', assets),
              if (cards.isNotEmpty) ..._group(context, 'Tarjetas de crédito', cards),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _group(BuildContext context, String title, List<Account> items) => [
    Padding(
      padding: const EdgeInsets.only(top: FinovaSpacing.md, bottom: FinovaSpacing.xs),
      child: Text(title.toUpperCase(), style: context.text.labelSmall),
    ),
    for (final a in items) ...[
      AccountCard(account: a, onTap: () => context.push(Routes.accountEdit(a.id))),
      const SizedBox(height: FinovaSpacing.sm),
    ],
  ];
}

class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.account, this.onTap});
  final Account account;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = account;
    final color = a.color == null ? p.accent : Color(a.color!);
    return FinovaCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon: accountIcon(a.type), color: color),
              const SizedBox(width: FinovaSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.name, style: context.text.titleMedium),
                    Text(
                      [a.type.label, if (a.institution != null) a.institution!].join(' · '),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              if (!a.isCreditCard) MoneyText(a.balance, style: context.text.titleMedium, colored: a.balance.isNegative),
            ],
          ),
          if (a.isCreditCard) ...[
            const SizedBox(height: FinovaSpacing.md),
            Row(
              children: [
                Expanded(child: _kv(context, 'Deuda', a.usedCredit, p.negative)),
                if (a.availableCredit != null)
                  Expanded(child: _kv(context, 'Cupo disponible', a.availableCredit!, null)),
              ],
            ),
            if (a.creditLimit != null && !a.creditLimit!.isZero) ...[
              const SizedBox(height: FinovaSpacing.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(FinovaRadius.pill),
                child: LinearProgressIndicator(
                  value: (a.usedCredit.amount / a.creditLimit!.amount)
                      .toDecimal(scaleOnInfinitePrecision: 4)
                      .toDouble()
                      .clamp(0, 1),
                  minHeight: 6,
                  backgroundColor: p.border,
                  color: color,
                ),
              ),
            ],
            if (a.statementDay != null || a.paymentDueDay != null) ...[
              const SizedBox(height: FinovaSpacing.sm),
              Text(
                [
                  if (a.statementDay != null) 'Corte: día ${a.statementDay}',
                  if (a.paymentDueDay != null) 'Pago: día ${a.paymentDueDay}',
                ].join(' · '),
                style: context.text.bodySmall,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _kv(BuildContext context, String label, Money value, Color? color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.text.labelMedium),
      MoneyText(value, style: context.text.titleMedium?.copyWith(color: color)),
    ],
  );
}
