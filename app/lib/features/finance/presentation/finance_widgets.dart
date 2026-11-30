import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../domain/finance_models.dart';

/// Icono de categoría por clave semántica (las claves vienen de la BD).
IconData categoryIcon(String? key) => switch (key) {
  'briefcase' => Icons.work_outline_rounded,
  'store' => Icons.storefront_outlined,
  'trending_up' => Icons.trending_up_rounded,
  'gift' => Icons.card_giftcard_outlined,
  'restaurant' => Icons.restaurant_outlined,
  'home' => Icons.home_outlined,
  'car' => Icons.directions_car_outlined,
  'heart' => Icons.favorite_outline_rounded,
  'school' => Icons.school_outlined,
  'movie' => Icons.movie_outlined,
  'shopping' => Icons.shopping_bag_outlined,
  'bolt' => Icons.bolt_outlined,
  'repeat' => Icons.autorenew_rounded,
  'credit' => Icons.credit_card_outlined,
  _ => Icons.label_outline_rounded,
};

IconData accountIcon(AccountType t) => switch (t) {
  AccountType.cash => Icons.payments_outlined,
  AccountType.bank || AccountType.checking => Icons.account_balance_outlined,
  AccountType.savings => Icons.savings_outlined,
  AccountType.creditCard => Icons.credit_card_outlined,
  AccountType.digitalWallet => Icons.phone_iphone_rounded,
  AccountType.investment => Icons.show_chart_rounded,
  AccountType.other => Icons.wallet_outlined,
};

IconData txIcon(FinTransaction t) => switch (t.type) {
  TxType.transfer => Icons.swap_horiz_rounded,
  TxType.adjustment => Icons.tune_rounded,
  _ => categoryIcon(t.categoryIcon),
};

/// Paleta de colores identificadores de cuentas (spec §7 "color identificador").
const accountColors = <int>[
  0xFF8B7CFF,
  0xFF35C991,
  0xFF5DA9E8,
  0xFFE8B85D,
  0xFFF16C76,
  0xFFB57CE8,
  0xFF5DD3C8,
  0xFF929AAA,
];

class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, this.color, this.size = 40});
  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(FinovaRadius.md)),
      child: Icon(icon, color: c, size: size * 0.5),
    );
  }
}

/// Fila de movimiento reutilizable.
class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.tx, this.onTap});
  final FinTransaction tx;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final subtitle = [
      if (tx.type == TxType.transfer) 'Transferencia' else tx.categoryName ?? tx.type.label,
      if (tx.type != TxType.transfer) tx.accountName,
      DateFormat('d MMM', 'es_CO').format(tx.occurredAt),
      for (final t in tx.tags) '#$t',
    ].join(' · ');
    final color = switch (tx.type) {
      TxType.income || TxType.refund => p.positive,
      TxType.transfer || TxType.adjustment => p.textSecondary,
      _ => p.textPrimary,
    };
    return ListTile(
      onTap: onTap,
      leading: IconBadge(icon: txIcon(tx), color: tx.type == TxType.transfer ? p.textSecondary : null),
      title: Text(tx.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: MoneyText(
        tx.type == TxType.transfer ? tx.amount : tx.signedAmount,
        showSign: tx.type != TxType.transfer,
        style: context.text.titleMedium?.copyWith(color: color),
      ),
    );
  }
}

/// Bloque de cifra con etiqueta (dashboard).
class StatBlock extends StatelessWidget {
  const StatBlock({super.key, required this.label, required this.value, this.color, this.large = false});
  final String label;
  final Money value;
  final Color? color;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.labelMedium),
        const SizedBox(height: FinovaSpacing.xxs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: MoneyText(
            value,
            style: (large ? context.text.displayMedium : context.text.titleLarge)?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
