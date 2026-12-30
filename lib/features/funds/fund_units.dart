import 'package:collection/collection.dart';

import '../../domain/models/fund_price.dart';

/// What is missing to tell how many units an amount bought.
enum UnitsGap {
  amount('Yatırılan TL eksik.'),
  code('Fon kodu eksik.'),
  date('Alış tarihi eksik.'),
  price(
    'Bu tarihte fiyat yok, tatil olabilir. Tarihi düzelt ya da adedi elle gir.',
  );

  const UnitsGap(this.messageTr);

  final String messageTr;
}

/// Units that [invested] lira bought: the amount divided by the price of that
/// very day. Nothing is guessed, so either `units` or `gaps` is given.
({double? units, List<UnitsGap> gaps}) unitsBought({
  required double? invested,
  required String? code,
  required DateTime? date,
  required List<FundPrice> prices,
}) {
  final hasCode = code != null && code.isNotEmpty;
  final gaps = [
    if (invested == null || invested <= 0) UnitsGap.amount,
    if (!hasCode) UnitsGap.code,
    if (date == null) UnitsGap.date,
  ];
  if (gaps.isNotEmpty) return (units: null, gaps: gaps);

  final day = DateTime(date!.year, date.month, date.day);
  final price = prices
      .firstWhereOrNull((p) => p.code == code && p.date == day)
      ?.price;
  return price == null || price <= 0
      ? (units: null, gaps: const [UnitsGap.price])
      : (units: invested! / price, gaps: const []);
}
