import 'package:intl/intl.dart';

/// Unified `tr_TR` currency, number, count, and date formatters used across
/// every screen in the application.
abstract final class AppFormatters {
  static final NumberFormat _decimalTwo = NumberFormat('#,##0.00', 'tr_TR');
  static final NumberFormat _decimalZero = NumberFormat('#,##0', 'tr_TR');
  static final NumberFormat _units = NumberFormat('#,##0.####', 'tr_TR');

  static const List<String> _monthsFull = [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  static const List<String> _monthsShort = [
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  static const List<String> _weekdaysFull = [
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
    'Cumartesi',
    'Pazar',
  ];

  /// Returns currency symbol for ISO code.
  static String currencySymbol(String currencyCode) {
    return switch (currencyCode.toUpperCase()) {
      'TRY' || 'TL' => '₺',
      'USD' => r'$',
      'EUR' => '€',
      'GBP' => '£',
      _ => '$currencyCode ',
    };
  }

  /// Standard uniform `tr_TR` currency output, e.g. `₺1.250,50` or `-₺50,25`.
  static String currency(double amount, {String currency = 'TRY'}) {
    final formatted = _decimalTwo.format(amount.abs());
    final symbol = currencySymbol(currency);
    // What rounds to zero has no sign.
    final sign = amount < 0 && formatted != _decimalTwo.format(0) ? '-' : '';
    return '$sign$symbol$formatted';
  }

  /// Units of a fund, e.g. `7.245` or `1.029,2851`.
  static String units(double units) => _units.format(units);

  /// Full integer currency format for consistent chart Y-axis labels,
  /// e.g. `₺0`, `₺3.000`, `₺12.000` (no mixed `B`/`M` abbreviations).
  static String wholeCurrency(double amount, {String currency = 'TRY'}) {
    final rounded = amount.abs().round();
    final symbol = currencySymbol(currency);
    final sign = amount < 0 && rounded > 0 ? '-' : '';
    return '$sign$symbol${_decimalZero.format(rounded)}';
  }

  /// Compact currency label suited for chart Y-axes, e.g. `₺0`, `₺1.500`, `₺25B`.
  static String compactCurrency(double amount, {String currency = 'TRY'}) {
    final symbol = currencySymbol(currency);
    final abs = amount.abs();
    final sign = amount < 0 && abs.round() > 0 ? '-' : '';
    if (abs >= 1000000) {
      final value = (abs / 1000000).toStringAsFixed(1).replaceAll('.', ',');
      return '$sign$symbol${value}M';
    }
    if (abs >= 10000) {
      final value = _decimalZero.format((abs / 1000).round());
      return '$sign$symbol${value}B';
    }
    return '$sign$symbol${_decimalZero.format(abs.round())}';
  }

  /// Full Turkish date, e.g. `21 Aralık 2026`.
  static String fullDate(DateTime date) {
    return '${date.day} ${monthName(date.month)} ${date.year}';
  }

  /// Day group header, e.g. `21 Aralık 2026, Pazartesi`.
  static String dayGroupHeader(DateTime date) {
    final weekday = _weekdaysFull[date.weekday - 1];
    return '${fullDate(date)}, $weekday';
  }

  /// Short day and month, e.g. `21 Ara`.
  static String shortDayMonth(DateTime date) {
    return '${date.day} ${shortMonthName(date.month)}';
  }

  /// Turkish month name (`1`..`12`).
  static String monthName(int month) {
    final clamped = month.clamp(1, 12);
    return _monthsFull[clamped - 1];
  }

  /// Abbreviated Turkish month name (`1`..`12`).
  static String shortMonthName(int month) {
    final clamped = month.clamp(1, 12);
    return _monthsShort[clamped - 1];
  }

  /// Month and year, e.g. `Aralık 2026`.
  static String monthYear(DateTime date) {
    return '${monthName(date.month)} ${date.year}';
  }

  /// Short date range, e.g. `1 Ara – 31 Ara`.
  static String dateRangeShort(DateTime start, DateTime end) {
    return '${shortDayMonth(start)} – ${shortDayMonth(end)}';
  }

  /// Grammatically correct Turkish counted label (always singular noun).
  /// Example: `itemCount(0, 'işlem')` -> `'0 işlem'`.
  static String itemCount(int count, String singularNoun) {
    return '$count $singularNoun';
  }

  /// Parses user-entered Turkish or standard decimal strings into a `double`.
  /// Accepts `'1.250,50'`, `'1250,50'`, `'1250.50'`, `'₺1.250,50'`. With both
  /// separators the first one has to split the thousands: `'15.5,0'` is a slip,
  /// not 155.
  static double? parseAmount(String input) {
    var cleaned = input
        .replaceAll('₺', '')
        .replaceAll(r'$', '')
        .replaceAll('€', '')
        .replaceAll('£', '')
        .replaceAll(' ', '')
        .trim();
    if (cleaned.isEmpty) {
      return null;
    }

    final hasComma = cleaned.contains(',');
    final hasDot = cleaned.contains('.');

    if (hasComma && hasDot) {
      // Determine which separator is the decimal separator (the rightmost one).
      if (RegExp(r'^[+-]?[1-9]\d{0,2}(\.\d{3})+,\d*$').hasMatch(cleaned)) {
        cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
      } else if (RegExp(r'^[+-]?[1-9]\d{0,2}(,\d{3})+\.\d*$').hasMatch(cleaned)) {
        cleaned = cleaned.replaceAll(',', '');
      } else {
        return null;
      }

    } else if (hasComma) {
      cleaned = cleaned.replaceAll(',', '.');
    } else if (RegExp(r'^-?[1-9]\d{0,2}(\.\d{3})+$').hasMatch(cleaned)) {
      // `12.500` is twelve thousand five hundred in Turkish.
      cleaned = cleaned.replaceAll('.', '');
    }

    final value = double.tryParse(cleaned);
    if (value == null || value.isNaN || value.isInfinite) {
      return null;
    }
    return value;
  }
}
