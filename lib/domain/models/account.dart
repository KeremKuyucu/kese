import 'package:flutter/foundation.dart';

import 'sync_record.dart';

enum AccountKind {
  bank('bank', 'Banka Hesabı'),
  savings('savings', 'Birikim'),
  investment('investment', 'Yatırım');

  const AccountKind(this.dbValue, this.labelTr);

  final String dbValue;
  final String labelTr;

  static AccountKind fromDbValue(String value) =>
      values.firstWhere((kind) => kind.dbValue == value, orElse: () => bank);
}

/// Where the user keeps money, with the last balance known for certain.
///
/// [balance] is what the bank or the user said on [balanceDate]. Records added
/// since then are counted on top of it and never written into it, so nothing
/// adds up twice.
@immutable
class Account implements SyncRecord {
  const Account({
    required this.id,
    required this.name,
    this.kind = AccountKind.bank,
    this.bank,
    this.ibanLast4,
    required this.balance,
    required this.balanceDate,
    required this.balanceSetAt,
    this.isFromStatement = false,
    this.countedDayMoves,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isSynced = false,
  });

  @override
  final String id;
  final String name;
  final AccountKind kind;

  /// Bank whose statements update this account.
  final String? bank;

  /// Tells two accounts at one bank apart without storing the whole number.
  final String? ibanLast4;
  final double balance;
  final DateTime balanceDate;
  final DateTime balanceSetAt;
  final bool isFromStatement;

  /// Transfers on [balanceDate] that are already part of [balance]. A later
  /// statement may list more of that day. `null` means all of them are.
  final double? countedDayMoves;
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;
  @override
  final bool isSynced;

  bool get isDeleted => deletedAt != null;

  Account copyWith({
    String? name,
    AccountKind? kind,
    String? ibanLast4,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isSynced,
  }) {
    return Account(
      id: id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      bank: bank,
      ibanLast4: ibanLast4 ?? this.ibanLast4,
      balance: balance,
      balanceDate: balanceDate,
      balanceSetAt: balanceSetAt,
      isFromStatement: isFromStatement,
      countedDayMoves: countedDayMoves,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isSynced: isSynced ?? this.isSynced,
    );
  }

  /// Replaces the known balance.
  Account withBalance(
    double balance, {
    required DateTime date,
    required DateTime setAt,
    required bool isFromStatement,
    double? countedDayMoves,
  }) {
    return Account(
      id: id,
      name: name,
      kind: kind,
      bank: bank,
      ibanLast4: ibanLast4,
      balance: balance,
      balanceDate: DateTime(date.year, date.month, date.day),
      balanceSetAt: setAt,
      isFromStatement: isFromStatement,
      countedDayMoves: countedDayMoves,
      createdAt: createdAt,
      updatedAt: setAt,
      isSynced: isSynced,
    );
  }

  factory Account.fromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.parse(json['created_at'] as String);
    final dayMoves = json['counted_day_moves'];
    return Account(
      id: json['id'] as String,
      name: json['name'] as String,
      kind: AccountKind.fromDbValue(json['kind'] as String),
      bank: json['bank'] as String?,
      ibanLast4: json['iban_last4'] as String?,
      balance: double.parse(json['balance'].toString()),
      balanceDate: DateTime.parse(json['balance_date'] as String),
      balanceSetAt: DateTime.parse(json['balance_set_at'] as String),
      isFromStatement: json['is_from_statement'] as bool,
      countedDayMoves: dayMoves == null
          ? null
          : double.parse(dayMoves.toString()),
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
        (other is Account &&
            other.id == id &&
            other.name == name &&
            other.kind == kind &&
            other.bank == bank &&
            other.ibanLast4 == ibanLast4 &&
            other.balance == balance &&
            other.balanceDate == balanceDate &&
            other.balanceSetAt == balanceSetAt &&
            other.isFromStatement == isFromStatement &&
            other.countedDayMoves == countedDayMoves &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.deletedAt == deletedAt &&
            other.isSynced == isSynced);
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    kind,
    bank,
    ibanLast4,
    balance,
    balanceDate,
    balanceSetAt,
    isFromStatement,
    countedDayMoves,
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
