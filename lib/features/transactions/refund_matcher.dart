import '../../core/utils/merchant_normalizer.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';

/// Finds the purchase each refund or cashback belongs to, by refund id.
///
/// Nothing is stored: a purchase imported later still finds its cashback.
/// A refund that could belong to several purchases is left out rather than
/// shown on the wrong one.
Map<String, Expense> matchRefunds(
  List<Expense> expenses,
  List<Income> refunds,
) {
  final result = <String, Expense>{};
  final left = {for (final e in expenses) e.id: e.amount};

  void link(Income refund, Expense expense) {
    result[refund.id] = expense;
    left[expense.id] = left[expense.id]! - refund.amount;
  }

  Iterable<Expense> candidates(Income refund, _Cashback? cashback) =>
      expenses.where((e) {
        final days = _daysBetween(e.date, refund.date);
        return e.currency == refund.currency &&
            days >= 0 &&
            // The wallet pays its cashback within seconds.
            days <= (cashback == null ? 90 : 1) &&
            refund.amount <= left[e.id]! + 0.005 &&
            (cashback == null || cashback.fits(e, refund.amount));
      });

  final open = <(Income, _Cashback)>[];
  for (final refund in refunds) {
    final cashback = _Cashback.parse(refund.bankDescription);
    Expense? best;
    var bestScore = 0.0;
    var isUnclear = false;
    for (final expense in candidates(refund, cashback)) {
      final isNamed = cashback == null
          ? _isNamedIn(expense, refund)
          : cashback.names(expense);
      final isExact = cashback == null
          ? isNamed && (expense.amount - refund.amount).abs() < 0.005
          : cashback.isExact(expense.amount, refund.amount);
      if (!isNamed && !isExact) continue;
      final score =
          (isExact ? 4 : 0) +
          (isNamed ? 2 : 0) +
          1 -
          _daysBetween(expense.date, refund.date) / 100;
      if ((score - bestScore).abs() < 1e-9) {
        isUnclear = isUnclear || !_isSamePurchase(expense, best!);
      } else if (score > bestScore) {
        best = expense;
        bestScore = score;
        isUnclear = false;
      }
    }
    if (isUnclear) continue;
    if (best != null) {
      link(refund, best);
    } else if (cashback?.percent != null) {
      open.add((refund, cashback!));
    }
  }

  // Cut off at the campaign's limit, so the percentage proves nothing. It is
  // still certain when only one purchase of that day can have earned it.
  for (final (refund, cashback) in open) {
    final sameDay = candidates(
      refund,
      cashback,
    ).where((e) => _daysBetween(e.date, refund.date) == 0).toList();
    if (sameDay.length == 1) link(refund, sameDay.single);
  }
  return result;
}

/// Whether nothing tells [a] and [b] apart, so that either may be taken.
bool _isSamePurchase(Expense a, Expense b) =>
    a.amount == b.amount &&
    a.description == b.description &&
    a.bankDescription == b.bankDescription &&
    a.category == b.category &&
    a.subcategory == b.subcategory &&
    a.accountId == b.accountId &&
    _daysBetween(a.date, b.date) == 0;

/// Papara's `Play Store-Cashback ile anında %25 nakit kazandın.`
class _Cashback {
  const _Cashback(this.title, this.percent);

  static _Cashback? parse(String? bankText) {
    if (bankText == null) return null;
    final match = RegExp(
      r'^(.+?)\s*-\s*cashback ile an[ıi]nda\s*(?:%\s*(\d+(?:[.,]\d+)?))?',
      caseSensitive: false,
    ).firstMatch(bankText);
    if (match == null) return null;
    final percent = match.group(2)?.replaceAll(',', '.');
    return _Cashback(
      _fold(match.group(1)!),
      percent == null ? null : double.parse(percent),
    );
  }

  /// A shop, or a campaign such as `Platform Cashback` that names none.
  final String title;
  final double? percent;

  bool get _isCampaign => title.endsWith('cashback');

  bool names(Expense expense) =>
      !_isCampaign &&
      _fold(expense.bankDescription ?? expense.description).startsWith(title);

  /// Whether [expense] can have earned [amount].
  bool fits(Expense expense, double amount) {
    final bankText = expense.bankDescription;
    if (bankText != null) {
      // Other banks end with digits of the card; the wallet does not.
      if (RegExp(r'\s\d{4}$').hasMatch(bankText)) return false;
      if (!_isCampaign && !names(expense)) return false;
    }
    final rate = percent;
    return rate == null || amount <= expense.amount * rate / 100 + 0.005;
  }

  /// The wallet drops what is below a kuruş: 25% of 61,99 pays 15,49.
  bool isExact(double paid, double amount) {
    final rate = percent;
    if (rate == null) return false;
    final difference = paid * rate / 100 - amount;
    return difference > -0.005 && difference < 0.0101;
  }
}

/// Whether the shop of [expense] is written in [refund].
bool _isNamedIn(Expense expense, Income refund) {
  final shop = _fold(expense.description);
  if (shop.length < 3) return false;
  final text = _fold('${refund.description} ${refund.bankDescription ?? ''}');
  return ' $text '.contains(' $shop ');
}

String _fold(String value) =>
    MerchantNormalizer.foldTurkish(value)
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .trim();

int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
