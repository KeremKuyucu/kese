import 'package:flutter/foundation.dart';

import 'sync_record.dart';

/// Immutable expense domain model matching `public.expenses` plus offline-first
/// sync metadata (`updatedAt`, `deletedAt`, `isSynced`).
@immutable
class Expense implements SyncRecord {
  const Expense({
    required this.id,
    required this.date,
    required this.description,
    required this.amount,
    this.currency = 'TRY',
    required this.category,
    this.subcategory,
    this.bankDescription,
    this.installment,
    this.subscriptionId,
    this.accountId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isSynced = false,
  });

  @override
  final String id;
  final DateTime date;
  final String description;
  final double amount;
  final String currency;
  final String category;

  /// Narrower group inside [category]. `null` lets the app derive it from the
  /// name, an empty string means the user wants none.
  final String? subcategory;

  /// What the bank wrote on the statement; [description] is what is shown.
  final String? bankDescription;

  /// Optional installment badge such as `'2/6'`.
  final String? installment;

  /// Id of the subscription this card charge pays for, when matched.
  final String? subscriptionId;

  /// Account this was paid from, for records entered by hand.
  final String? accountId;

  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;
  @override
  final bool isSynced;

  bool get isDeleted => deletedAt != null;

  Expense copyWith({
    String? id,
    DateTime? date,
    String? description,
    double? amount,
    String? currency,
    String? category,
    String? subcategory,
    bool clearSubcategory = false,
    String? bankDescription,
    String? installment,
    bool clearInstallment = false,
    String? subscriptionId,
    bool clearSubscriptionId = false,
    String? accountId,
    bool clearAccountId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isSynced,
  }) {
    return Expense(
      id: id ?? this.id,
      date: date ?? this.date,
      description: description ?? this.description,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      category: category ?? this.category,
      subcategory: clearSubcategory ? null : (subcategory ?? this.subcategory),
      bankDescription: bankDescription ?? this.bankDescription,
      installment: clearInstallment ? null : (installment ?? this.installment),
      subscriptionId: clearSubscriptionId
          ? null
          : (subscriptionId ?? this.subscriptionId),
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isSynced: isSynced ?? this.isSynced,
    );
  }

  factory Expense.fromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.parse(json['created_at'] as String);
    final rawAmount = json['amount'];
    final amount = rawAmount is num
        ? rawAmount.toDouble()
        : double.parse(rawAmount.toString());
    return Expense(
      id: json['id'] as String,
      date: DateTime.parse(json['date'] as String),
      description: json['description'] as String,
      amount: amount,
      currency: (json['currency'] as String?) ?? 'TRY',
      category: json['category'] as String,
      subcategory: json['subcategory'] as String?,
      bankDescription: json['bank_description'] as String?,
      installment: json['installment'] as String?,
      subscriptionId: json['subscription_id'] as String?,
      accountId: json['account_id'] as String?,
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
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return {
      'id': id,
      'date': '$year-$month-$day',
      'description': description,
      'amount': amount,
      'currency': currency,
      'category': category,
      'subcategory': subcategory,
      'bank_description': bankDescription,
      'installment': installment,
      'subscription_id': subscriptionId,
      'account_id': accountId,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
      'is_synced': isSynced,
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Expense &&
            other.id == id &&
            other.date == date &&
            other.description == description &&
            other.amount == amount &&
            other.currency == currency &&
            other.category == category &&
            other.subcategory == subcategory &&
            other.bankDescription == bankDescription &&
            other.installment == installment &&
            other.subscriptionId == subscriptionId &&
            other.accountId == accountId &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.deletedAt == deletedAt &&
            other.isSynced == isSynced);
  }

  @override
  int get hashCode => Object.hash(
    id,
    date,
    description,
    amount,
    currency,
    category,
    subcategory,
    bankDescription,
    installment,
    subscriptionId,
    accountId,
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
