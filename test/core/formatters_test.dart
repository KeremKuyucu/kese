import 'package:flutter_finance_tracker/core/constants/categories.dart';
import 'package:flutter_finance_tracker/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AppFormatters.currency', () {
    test('formats TRY amounts using uniform tr_TR style', () {
      expect(AppFormatters.currency(1250.5), '₺1.250,50');
      expect(AppFormatters.currency(0), '₺0,00');
      expect(AppFormatters.currency(-50.25), '-₺50,25');
      expect(AppFormatters.currency(87210.59), '₺87.210,59');
      expect(AppFormatters.currency(60), '₺60,00');
    });

    test('formats wholeCurrency uniformly for chart Y-axis ticks', () {
      expect(AppFormatters.wholeCurrency(0), '₺0');
      expect(AppFormatters.wholeCurrency(3000), '₺3.000');
      expect(AppFormatters.wholeCurrency(6000), '₺6.000');
      expect(AppFormatters.wholeCurrency(9000), '₺9.000');
      expect(AppFormatters.wholeCurrency(12000), '₺12.000');
      expect(AppFormatters.wholeCurrency(-0.4), '₺0');
      expect(AppFormatters.wholeCurrency(-0.6), '-₺1');
      expect(AppFormatters.compactCurrency(-0.4), '₺0');
      expect(AppFormatters.compactCurrency(-1500), '-₺1.500');
      expect(AppFormatters.currency(-0.004), '₺0,00');
    });

    test('resolves Turkish category aliases to dedicated icons', () {
      expect(
        ExpenseCategories.fromKey('Giyim').icon,
        Icons.checkroom_rounded,
      );
      expect(
        ExpenseCategories.fromKey('Kıyafet').icon,
        Icons.checkroom_rounded,
      );
      expect(
        ExpenseCategories.fromKey('Market').icon,
        Icons.shopping_basket_rounded,
      );
      expect(
        ExpenseCategories.fromKey('Kafe').icon,
        Icons.restaurant_rounded,
      );
    });

    test('normalizes negative zero to positive zero', () {
      expect(AppFormatters.currency(-0.000001), '₺0,00');
    });

    test('formats foreign currency symbols', () {
      expect(AppFormatters.currency(9.99, currency: 'USD'), r'$9,99');
      expect(AppFormatters.currency(19.5, currency: 'EUR'), '€19,50');
    });
  });

  group('AppFormatters.dates and counts', () {
    test('formats Turkish full date, day header, short date, and range', () {
      final date = DateTime(2026, 12, 21);
      expect(AppFormatters.fullDate(date), '21 Aralık 2026');
      expect(
        AppFormatters.dayGroupHeader(date),
        '21 Aralık 2026, Pazartesi',
      );
      expect(AppFormatters.shortDayMonth(date), '21 Ara');
      expect(AppFormatters.monthYear(date), 'Aralık 2026');
      expect(
        AppFormatters.dateRangeShort(DateTime(2026, 12, 1), DateTime(2026, 12, 31)),
        '1 Ara – 31 Ara',
      );
    });

    test('always uses singular noun for Turkish counted labels', () {
      expect(AppFormatters.itemCount(0, 'işlem'), '0 işlem');
      expect(AppFormatters.itemCount(1, 'işlem'), '1 işlem');
      expect(AppFormatters.itemCount(12, 'işlem'), '12 işlem');
      expect(AppFormatters.itemCount(2, 'servis'), '2 servis');
      expect(AppFormatters.itemCount(0, 'kayıt'), '0 kayıt');
    });

    test('parses Turkish and standard decimal input', () {
      expect(AppFormatters.parseAmount('1.250,50'), 1250.5);
      expect(AppFormatters.parseAmount('1250,50'), 1250.5);
      expect(AppFormatters.parseAmount('1250.50'), 1250.5);
      expect(AppFormatters.parseAmount('₺1.250,50'), 1250.5);
      expect(AppFormatters.parseAmount(''), isNull);
      expect(AppFormatters.parseAmount('abc'), isNull);
      expect(AppFormatters.parseAmount('1,250.50'), 1250.5);
      expect(AppFormatters.parseAmount('-1.250.000,75'), -1250000.75);
      expect(AppFormatters.parseAmount('0,50'), 0.5);
    });

    test('refuses amounts whose separators make no sense', () {
      // A digit too many or too few must not become another amount.
      for (final text in [
        '15.5,0',
        '12.50,00',
        '1.2500,00',
        '1250.000,50',
        '0.125,50',
        '1,25.50',
        '1.250,50,0',
        '1,250.50.0',
        '.250,50',
      ]) {
        expect(AppFormatters.parseAmount(text), isNull, reason: text);
      }
    });
  });
}
