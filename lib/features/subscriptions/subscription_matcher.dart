import '../../core/constants/popular_brands.dart';
import '../../core/utils/merchant_normalizer.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/subscription.dart';

/// Recognizes which card charges pay for which subscription.
///
/// A charge matches when its merchant text names the subscription and either
/// the amount is the same or the date falls near a billing date. The recorded
/// price may legitimately differ from the charge (price changes, or only the
/// user's own share is recorded), so amounts are compared loosely.
class SubscriptionMatcher {
  SubscriptionMatcher({
    required List<Subscription> subscriptions,
    List<Expense> expenses = const [],
  }) : _subscriptions = [
         for (final sub in subscriptions)
           if (sub.status == SubscriptionStatus.active) sub,
       ] {
    // Charges the user already linked teach the matcher how a subscription is
    // spelled on statements.
    for (final expense in expenses) {
      final subId = expense.subscriptionId;
      if (subId == null) continue;
      for (final name in [expense.description, ?expense.bankDescription]) {
        final key = _MerchantText.of(name).key;
        if (key.isNotEmpty) {
          _learnedKeys.putIfAbsent(subId, () => {}).add(key);
        }
      }
    }
  }

  final List<Subscription> _subscriptions;
  final Map<String, Set<String>> _learnedKeys = {};

  /// Statement names that share no words with the product name.
  static const Map<String, List<String>> _billedAs = {
    'google ai pro': ['google one'],
    'google ai ultra': ['google one'],
    'chatgpt': ['openai'],
    'icloud': ['apple'],
  };

  /// Brands that sell many unrelated things, so the brand alone proves nothing.
  static const Set<String> _multiProductBrands = {
    'google',
    'google_play',
    'apple',
    'amazon',
    'microsoft',
    'iyzico',
    'paypal',
    'proton',
  };

  Subscription? match({
    required String description,
    required double amount,
    required DateTime date,
    String currency = 'TRY',
    String? installment,
  }) {
    if (installment != null) {
      return null;
    }
    Subscription? best;
    var bestDifference = double.infinity;
    for (final sub in _subscriptions) {
      if (!_namesMatch(sub, description)) continue;
      final nearBilling = _daysFromBillingDate(sub, date) <= _tolerance(sub);

      double difference;
      if (sub.currency != currency || sub.price <= 0) {
        if (!nearBilling) continue;
        difference = 1;
      } else {
        difference = (amount - sub.price).abs() / sub.price;
        final sameAmount = difference <= 0.01;
        final ratio = amount / sub.price;
        if (!sameAmount && !(nearBilling && ratio >= 0.4 && ratio <= 2.5)) {
          continue;
        }
      }
      if (difference < bestDifference) {
        best = sub;
        bestDifference = difference;
      }
    }
    return best;
  }

  bool _namesMatch(Subscription sub, String description) {
    final chargeText = _MerchantText.of(description);
    final nameText = _MerchantText.of(sub.name);
    final charge = chargeText.key;
    final name = nameText.key;
    if (charge.isEmpty || name.isEmpty) {
      return false;
    }
    if (_learnedKeys[sub.id]?.contains(charge) ?? false) {
      return true;
    }

    final chargeTokens = chargeText.tokens;
    final nameTokens = nameText.tokens;
    if (chargeTokens.containsAll(nameTokens)) {
      return true;
    }
    // "Proton Pass" pays for "Proton Pass Plus"; one shared word is too weak.
    if (chargeTokens.length >= 2 && nameTokens.containsAll(chargeTokens)) {
      return true;
    }
    for (final alias in _billedAs[name] ?? const <String>[]) {
      final matches = alias.contains(' ')
          ? chargeTokens.containsAll(alias.split(' '))
          : charge == alias;
      if (matches) {
        return true;
      }
    }

    final brand = nameText.brandId;
    return brand != null &&
        !_multiProductBrands.contains(brand) &&
        brand == chargeText.brandId;
  }

  static int _tolerance(Subscription sub) =>
      sub.billingCycle == BillingCycle.weekly ? 2 : 5;

  /// Days between [date] and the closest billing date of [sub].
  static int _daysFromBillingDate(Subscription sub, DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    final renewal = sub.renewalDate;

    int distance(int year, int month) {
      final lastDay = DateTime.utc(year, month + 1, 0).day;
      final target = DateTime.utc(
        year,
        month,
        sub.billingDay > lastDay ? lastDay : sub.billingDay,
      );
      return day.difference(target).inDays.abs();
    }

    switch (sub.billingCycle) {
      case BillingCycle.weekly:
        final offset =
            day
                .difference(
                  DateTime.utc(renewal.year, renewal.month, renewal.day),
                )
                .inDays %
            7;
        return offset > 3 ? 7 - offset : offset;
      case BillingCycle.monthly:
        return [
          for (var i = -1; i <= 1; i++) distance(day.year, day.month + i),
        ].reduce((a, b) => a < b ? a : b);
      case BillingCycle.yearly:
        return [
          for (var i = -1; i <= 1; i++) distance(day.year + i, renewal.month),
        ].reduce((a, b) => a < b ? a : b);
    }
  }

  /// Renewal date after a charge on [chargeDate] has been paid. Returns the
  /// current date when that period was already settled (e.g. with "Ödendi").
  static DateTime renewalAfterCharge(Subscription sub, DateTime chargeDate) {
    final covered = DateTime(
      chargeDate.year,
      chargeDate.month,
      chargeDate.day + _tolerance(sub),
    );
    var renewal = sub.renewalDate;
    while (!renewal.isAfter(covered)) {
      renewal = sub.nextRenewalDate(fromDate: renewal);
    }
    return renewal;
  }
}

/// What the matcher needs to know about one name.
///
/// Every change of an expense asks for all of them again, and cleaning a name
/// is slow, so they are remembered while the app runs.
class _MerchantText {
  _MerchantText(String text)
    : key = MerchantNormalizer.normalize(text).normalizedKey;

  factory _MerchantText.of(String text) {
    if (_known.length >= _limit) _known.clear();
    return _known[text] ??= _MerchantText(text);
  }

  static const int _limit = 10000;
  static final Map<String, _MerchantText> _known = {};

  final String key;
  late final Set<String> tokens = key.split(' ').toSet();
  late final String? brandId = PopularBrands.match(key)?.id;
}
