import 'package:material_ui/material_ui.dart';

import '../../core/money/money.dart';
import '../theme/finova_palette.dart';

/// Muestra un importe con color semántico opcional y lectura accesible.
class MoneyText extends StatelessWidget {
  const MoneyText(this.money, {super.key, this.style, this.colored = false, this.showSign = false});

  final Money money;
  final TextStyle? style;
  final bool colored;
  final bool showSign;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = !colored || money.isZero ? null : (money.isNegative ? p.negative : p.positive);
    final text = MoneyFormatter.format(money, showSign: showSign);
    return Text(
      text,
      style: (style ?? context.text.bodyLarge)?.copyWith(color: color),
      semanticsLabel:
          '${money.isNegative ? 'menos ' : ''}${MoneyFormatter.format(Money(money.amount.abs(), money.currency))}',
    );
  }
}
