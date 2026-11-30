import 'package:decimal/decimal.dart';
import 'package:finova/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Money cop(String v) => Money(Decimal.parse(v), 'COP');

void main() {
  setUpAll(() => initializeDateFormatting('es_CO'));

  group('MoneyFormatter.format', () {
    test('COP sin decimales con separador de miles es-CO', () {
      expect(MoneyFormatter.format(cop('1234567')), r'$ 1.234.567');
      expect(MoneyFormatter.format(cop('300000')), r'$ 300.000');
    });

    test('redondea half-up a 0 decimales para COP', () {
      expect(MoneyFormatter.format(cop('999.5')), r'$ 1.000');
      expect(MoneyFormatter.format(cop('999.4')), r'$ 999');
    });

    test('USD con 2 decimales y coma decimal', () {
      expect(MoneyFormatter.format(Money(Decimal.parse('1234.5'), 'USD')), r'US$ 1.234,50');
    });

    test('signos', () {
      expect(MoneyFormatter.format(cop('-120000')), r'−$ 120.000');
      expect(MoneyFormatter.format(cop('120000'), showSign: true), r'+$ 120.000');
      expect(MoneyFormatter.format(cop('0'), showSign: true), r'$ 0');
    });
  });

  group('MoneyFormatter.parse', () {
    final cases = <String, String?>{
      '300000': '300000',
      '300.000': '300000',
      r'$ 300.000': '300000',
      '1.234.567': '1234567',
      '1.234,50': '1234.5',
      '0,1': '0.1',
      '-5.000': '-5000',
      '': null,
      'abc': null,
      '1.23': null, // ambiguo en es-CO: se rechaza
      '1,2,3': null,
      '1.2345.678': null,
    };
    cases.forEach((input, expected) {
      test('"$input" → $expected', () {
        final r = MoneyFormatter.parse(input);
        expect(r?.toString(), expected == null ? null : Decimal.parse(expected).toString());
      });
    });
  });

  group('Money aritmética exacta', () {
    test('0.1 + 0.2 = 0.3 exacto (sin coma flotante)', () {
      expect(cop('0.1') + cop('0.2'), cop('0.3'));
    });

    test('no mezcla monedas', () {
      expect(() => cop('1') + Money(Decimal.one, 'USD'), throwsArgumentError);
    });

    test('fromDb acepta NUMERIC como string', () {
      expect(Money.fromDb('4200000.0000', 'COP'), cop('4200000'));
      expect(Money.fromDb('4200000.0000', 'COP').toDb(), '4200000');
    });
  });
}
