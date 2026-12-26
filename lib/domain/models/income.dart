import 'package:flutter/foundation.dart';

/// Immutable income domain model matching `public.incomes` plus offline-first
/// sync metadata (`updatedAt`, `deletedAt`, `isSynced`).
@immutable
class Income {
  const Income({
    required this.id,
    required this.date,
    required this.description,
    required this.amount,
    this.currency = 'TRY',
    required this.category,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isSynced = false,
  });

  final String id;
  final DateTime date;
  final String description;
  final double amount;
  final String currency;
  final String category;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final bool isSynced;

  bool get isDeleted => deletedAt != null;

  Income copyWith({
    DateTime? date,
    String? description,
    double? amount,
    String? currency,
    String? category,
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
      createdAt: createdAt,
      updatedAt: createdAt,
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
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
