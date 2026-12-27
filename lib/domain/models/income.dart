import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'sync_record.dart';

/// Immutable income domain model matching `public.incomes` plus offline-first
/// sync metadata (`updatedAt`, `deletedAt`, `isSynced`).
@immutable
class Income implements SyncRecord {
  const Income({
    required this.id,
    required this.date,
    required this.description,
    required this.amount,
    this.currency = 'TRY',
    required this.category,
    this.bankDescription,
    this.repeatDay,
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

  /// What the bank wrote on the statement; [description] is what is shown.
  final String? bankDescription;

  /// Day of the month on which this income repeats, or `null` when it does not.
  final int? repeatDay;

  /// Account this was paid into, for records entered by hand.
  final String? accountId;
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;
  @override
  final bool isSynced;

  bool get isDeleted => deletedAt != null;

  /// Id of the record the next month adds. It is the same on every device, so
  /// two phones never add the same month twice.
  String get nextOccurrenceId =>
      const Uuid().v5(Namespace.url.value, 'kese-income:$id:next');

  /// Whether the app added this for a repeating income and nobody has changed
  /// it since. Such a record is as old as the one it was copied from.
  bool get isUntouchedRepeat => updatedAt.isBefore(createdAt);

  Income copyWith({
    DateTime? date,
    String? description,
    double? amount,
    String? currency,
    String? category,
    String? bankDescription,
    int? repeatDay,
    bool clearRepeatDay = false,
    String? accountId,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isSynced,
  }) {
    return Income(
      id: id,
      date: date ?? this.date,
      description: description ?? this.description,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      category: category ?? this.category,
      bankDescription: bankDescription ?? this.bankDescription,
      repeatDay: clearRepeatDay ? null : (repeatDay ?? this.repeatDay),
      accountId: accountId ?? this.accountId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isSynced: isSynced ?? this.isSynced,
    );
  }

  factory Income.fromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.parse(json['created_at'] as String);
    return Income(
      id: json['id'] as String,
      date: DateTime.parse(json['date'] as String),
      description: json['description'] as String,
      amount: double.parse(json['amount'].toString()),
      currency: (json['currency'] as String?) ?? 'TRY',
      category: json['category'] as String,
      bankDescription: json['bank_description'] as String?,
      repeatDay: json['repeat_day'] as int?,
      accountId: json['account_id'] as String?,
      createdAt: createdAt,
      updatedAt: DateTime.parse(json['updated_at'] as String),
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String)
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Income &&
            other.id == id &&
            other.date == date &&
            other.description == description &&
            other.amount == amount &&
            other.currency == currency &&
            other.category == category &&
            other.bankDescription == bankDescription &&
            other.repeatDay == repeatDay &&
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
    bankDescription,
    repeatDay,
    accountId,
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
