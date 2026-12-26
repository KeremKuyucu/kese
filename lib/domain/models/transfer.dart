import 'package:flutter/foundation.dart';

import 'sync_record.dart';

/// Money moved between the user's own accounts. It is neither spent nor earned.
@immutable
class Transfer implements SyncRecord {
  const Transfer({
    required this.id,
    required this.date,
    required this.amount,
    this.fromAccountId,
    this.toAccountId,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isSynced = false,
  });

  @override
  final String id;
  final DateTime date;
  final double amount;

  /// `null` when the money came from an account that is not kept in the app.
  final String? fromAccountId;

  /// `null` when the money went to an account that is not kept in the app.
  final String? toAccountId;
  final String? note;
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;
  @override
  final bool isSynced;

  Transfer copyWith({
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isSynced,
  }) {
    return Transfer(
      id: id,
      date: date,
      amount: amount,
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      note: note,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isSynced: isSynced ?? this.isSynced,
    );
  }

  factory Transfer.fromJson(Map<String, dynamic> json) {
    final deletedAt = json['deleted_at'] as String?;
    return Transfer(
      id: json['id'] as String,
      date: DateTime.parse(json['date'] as String),
      amount: double.parse(json['amount'].toString()),
      fromAccountId: json['from_account_id'] as String?,
      toAccountId: json['to_account_id'] as String?,
      note: json['note'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Transfer &&
            other.id == id &&
            other.date == date &&
            other.amount == amount &&
            other.fromAccountId == fromAccountId &&
            other.toAccountId == toAccountId &&
            other.note == note &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.deletedAt == deletedAt &&
            other.isSynced == isSynced);
  }

  @override
  int get hashCode => Object.hash(
    id,
    date,
    amount,
    fromAccountId,
    toAccountId,
    note,
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
