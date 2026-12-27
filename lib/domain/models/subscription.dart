import 'package:flutter/foundation.dart';

import 'sync_record.dart';

/// Billing cycle values matching `public.subscriptions.billing_cycle`.
enum BillingCycle {
  monthly('monthly', 'Aylık'),
  yearly('yearly', 'Yıllık'),
  weekly('weekly', 'Haftalık');

  const BillingCycle(this.dbValue, this.labelTr);

  final String dbValue;
  final String labelTr;

  static BillingCycle fromDbValue(String value) {
    return BillingCycle.values.firstWhere(
      (cycle) => cycle.dbValue == value.toLowerCase(),
      orElse: () => BillingCycle.monthly,
    );
  }
}

/// Subscription lifecycle status matching `public.subscriptions.status`.
enum SubscriptionStatus {
  active('active', 'Aktif'),
  paused('paused', 'Duraklatıldı'),
  cancelled('cancelled', 'İptal Edildi');

  const SubscriptionStatus(this.dbValue, this.labelTr);

  final String dbValue;
  final String labelTr;

  static SubscriptionStatus fromDbValue(String value) {
    return SubscriptionStatus.values.firstWhere(
      (status) => status.dbValue == value.toLowerCase(),
      orElse: () => SubscriptionStatus.active,
    );
  }
}

/// Immutable subscription domain model matching `public.subscriptions` plus
/// offline-first sync metadata (`deletedAt`, `isSynced`).
@immutable
class Subscription implements SyncRecord {
  const Subscription({
    required this.id,
    required this.name,
    this.category = 'other',
    this.price = 0.0,
    this.currency = 'TRY',
    this.billingCycle = BillingCycle.monthly,
    required this.renewalDate,
    this.renewalDay,
    this.status = SubscriptionStatus.active,
    this.paymentMethod,
    this.autoRenew = true,
    this.url,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isSynced = false,
  });

  @override
  final String id;
  final String name;
  final String category;
  final double price;
  final String currency;
  final BillingCycle billingCycle;
  final DateTime renewalDate;

  /// Day of the month the bank charges, kept while [renewalDate] is earlier only
  /// because its month is shorter (Jan 31 -> Feb 28). Use [billingDay] to read it.
  final int? renewalDay;
  final SubscriptionStatus status;
  final String? paymentMethod;
  final bool autoRenew;
  final String? url;
  final String? notes;
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;
  @override
  final bool isSynced;

  bool get isDeleted => deletedAt != null;

  /// Raw unrounded monthly equivalent to prevent compounding rounding error.
  double get rawMonthlyEquivalent {
    return switch (billingCycle) {
      BillingCycle.monthly => price,
      BillingCycle.yearly => price / 12.0,
      BillingCycle.weekly => price * 52.0 / 12.0,
    };
  }

  /// Raw unrounded yearly equivalent derived directly from the base price.
  double get rawYearlyEquivalent {
    return switch (billingCycle) {
      BillingCycle.monthly => price * 12.0,
      BillingCycle.yearly => price,
      BillingCycle.weekly => price * 52.0,
    };
  }

  /// Returns the calendar-day difference between [renewalDate] and
  /// [referenceDate] (date-only comparison, ignoring time-of-day).
  int daysUntilRenewal(DateTime referenceDate) {
    final renewalDay = DateTime(
      renewalDate.year,
      renewalDate.month,
      renewalDate.day,
    );
    final refDay = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );
    return renewalDay.difference(refDay).inDays;
  }

  /// The day of the month renewals fall on, e.g. 31 while [renewalDate] is
  /// Feb 28.
  int get billingDay {
    final day = renewalDay;
    final lastDay = _lastDayOf(renewalDate.year, renewalDate.month);
    // On any other date, someone has picked a new one since.
    final isClamped =
        day != null && day > lastDay && renewalDate.day == lastDay;
    return isClamped ? day : renewalDate.day;
  }

  /// The renewal after [fromDate], which is [renewalDate] or a later renewal.
  ///
  /// Months without the [billingDay] use their last day (Jan 31 -> Feb 28 ->
  /// Mar 31), and so do leap-day renewals (Feb 29 -> Feb 28).
  DateTime nextRenewalDate({DateTime? fromDate}) {
    final base = fromDate ?? renewalDate;
    return switch (billingCycle) {
      BillingCycle.weekly => DateTime(base.year, base.month, base.day + 7),
      BillingCycle.monthly => _billingDateIn(base.year, base.month + 1),
      BillingCycle.yearly => _billingDateIn(base.year + 1, base.month),
    };
  }

  DateTime _billingDateIn(int year, int month) {
    final lastDay = _lastDayOf(year, month);
    return DateTime(year, month, billingDay > lastDay ? lastDay : billingDay);
  }

  static int _lastDayOf(int year, int month) => DateTime(year, month + 1, 0).day;

  /// This subscription with [date], one of its own renewals, as the next one.
  Subscription renewingOn(DateTime date) {
    final isClamped =
        billingCycle != BillingCycle.weekly && billingDay > date.day;
    return copyWith(
      renewalDate: date,
      renewalDay: isClamped ? billingDay : null,
    );
  }

  /// A new [renewalDate] brings its own day unless [renewalDay] is given too.
  Subscription copyWith({
    String? id,
    String? name,
    String? category,
    double? price,
    String? currency,
    BillingCycle? billingCycle,
    DateTime? renewalDate,
    int? renewalDay,
    SubscriptionStatus? status,
    String? paymentMethod,
    bool clearPaymentMethod = false,
    bool? autoRenew,
    String? url,
    bool clearUrl = false,
    String? notes,
    bool clearNotes = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isSynced,
  }) {
    return Subscription(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      currency: currency ?? this.currency,
      billingCycle: billingCycle ?? this.billingCycle,
      renewalDate: renewalDate ?? this.renewalDate,
      renewalDay:
          renewalDay ??
          (renewalDate == null || renewalDate == this.renewalDate
              ? this.renewalDay
              : null),
      status: status ?? this.status,
      paymentMethod: clearPaymentMethod
          ? null
          : (paymentMethod ?? this.paymentMethod),
      autoRenew: autoRenew ?? this.autoRenew,
      url: clearUrl ? null : (url ?? this.url),
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isSynced: isSynced ?? this.isSynced,
    );
  }

  factory Subscription.fromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.parse(json['created_at'] as String);
    final rawPrice = json['price'];
    final price = rawPrice == null
        ? 0.0
        : rawPrice is num
        ? rawPrice.toDouble()
        : double.parse(rawPrice.toString());
    return Subscription(
      id: json['id'] as String,
      name: json['name'] as String,
      category: (json['category'] as String?) ?? 'other',
      price: price,
      currency: (json['currency'] as String?) ?? 'TRY',
      billingCycle: BillingCycle.fromDbValue(
        (json['billing_cycle'] as String?) ?? 'monthly',
      ),
      renewalDate: DateTime.parse(json['renewal_date'] as String),
      renewalDay: json['renewal_day'] as int?,
      status: SubscriptionStatus.fromDbValue(
        (json['status'] as String?) ?? 'active',
      ),
      paymentMethod: json['payment_method'] as String?,
      autoRenew: (json['auto_renew'] as bool?) ?? true,
      url: json['url'] as String?,
      notes: json['notes'] as String?,
      createdAt: createdAt,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : createdAt,
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String)
          : null,
      isSynced: (json['is_synced'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    final year = renewalDate.year.toString().padLeft(4, '0');
    final month = renewalDate.month.toString().padLeft(2, '0');
    final day = renewalDate.day.toString().padLeft(2, '0');
    return {
      'id': id,
      'name': name,
      'category': category,
      'price': price,
      'currency': currency,
      'billing_cycle': billingCycle.dbValue,
      'renewal_date': '$year-$month-$day',
      'renewal_day': renewalDay,
      'status': status.dbValue,
      'payment_method': paymentMethod,
      'auto_renew': autoRenew,
      'url': url,
      'notes': notes,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
      'is_synced': isSynced,
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Subscription &&
            other.id == id &&
            other.name == name &&
            other.category == category &&
            other.price == price &&
            other.currency == currency &&
            other.billingCycle == billingCycle &&
            other.renewalDate == renewalDate &&
            other.renewalDay == renewalDay &&
            other.status == status &&
            other.paymentMethod == paymentMethod &&
            other.autoRenew == autoRenew &&
            other.url == url &&
            other.notes == notes &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.deletedAt == deletedAt &&
            other.isSynced == isSynced);
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    category,
    price,
    currency,
    billingCycle,
    renewalDate,
    renewalDay,
    status,
    paymentMethod,
    autoRenew,
    url,
    notes,
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
