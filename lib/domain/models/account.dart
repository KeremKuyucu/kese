import 'dart:convert';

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

/// Up to which day the statements of each bank account are part of a savings or
/// investment balance. Two accounts at one bank may both move money there, and
/// their files do not end on the same day.
///
/// Kept on this device only. Without it the balance date stands for all of them.
@immutable
class CountedStatements {
  const CountedStatements({
    required this.balance,
    required this.setAt,
    required this.since,
    required this.accounts,
  });

  /// The balance this was noted for, see [isFor].
  final double balance;
  final DateTime setAt;

  /// Everything up to this day is part of the balance, whichever account it
  /// came from.
  final DateTime since;

  /// By id of the bank account: the last day its statements covered, and what
  /// they moved on that day.
  final Map<String, ({DateTime until, double dayMoves})> accounts;

  /// Whether the balance of [account] is still the one this was noted for. The
  /// user or another device may have changed it since.
  bool isFor(Account account) =>
      (account.balance - balance).abs() < 0.005 &&
      _seconds(account.balanceSetAt) == _seconds(setAt);

  /// Times are stored in whole seconds.
  static int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

  factory CountedStatements.decode(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    final accounts = json['accounts'] as Map<String, dynamic>;
    return CountedStatements(
      balance: (json['balance'] as num).toDouble(),
      setAt: DateTime.fromMillisecondsSinceEpoch(
        (json['set_at'] as int) * 1000,
      ),
      since: DateTime.parse(json['since'] as String),
      accounts: {
        for (final MapEntry(key: id, value: account) in accounts.entries)
          id: (
            until: DateTime.parse(account['until'] as String),
            dayMoves: (account['day_moves'] as num).toDouble(),
          ),
      },
    );
  }

  String encode() => jsonEncode({
    'balance': balance,
    'set_at': _seconds(setAt),
    'since': _day(since),
    'accounts': {
      for (final MapEntry(key: id, value: account) in accounts.entries)
        id: {'until': _day(account.until), 'day_moves': account.dayMoves},
    },
  });

  static String _day(DateTime date) => date.toIso8601String().substring(0, 10);

  @override
  bool operator ==(Object other) =>
      other is CountedStatements && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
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
    this.countedStatements,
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

  /// May be out of date, see [CountedStatements.isFor].
  final CountedStatements? countedStatements;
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
      countedStatements: countedStatements,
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
    CountedStatements? countedStatements,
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
      countedStatements: countedStatements,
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
            other.countedStatements == countedStatements &&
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
    countedStatements,
    createdAt,

    updatedAt,
    deletedAt,
    isSynced,
  );
}
