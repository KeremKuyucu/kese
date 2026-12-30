import 'package:flutter/foundation.dart';

import 'sync_record.dart';

enum FundKind {
  fund('fund', 'Fon'),
  gold('gold', 'Altın');

  const FundKind(this.dbValue, this.labelTr);

  final String dbValue;
  final String labelTr;

  static FundKind fromDbValue(String value) =>
      values.firstWhere((kind) => kind.dbValue == value, orElse: () => fund);
}

/// One purchase of a fund, kept in a savings or investment account.
///
/// Gold is a gold fund, priced by its own [fundCode] like any other fund and
/// never by the price of a gram.
@immutable
class FundLot implements SyncRecord {
  const FundLot({
    required this.id,
    required this.accountId,
    this.kind = FundKind.fund,
    required this.fundCode,
    required this.units,
    required this.cost,
    required this.boughtOn,
    this.paidFromBalance = false,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isSynced = false,
  });

  @override
  final String id;
  final String accountId;
  final FundKind kind;
  final String fundCode;
  final double units;

  /// What was paid for all [units], in lira.
  final double cost;
  final DateTime boughtOn;

  /// Whether [cost] is still part of the account's own balance, which
  /// statements keep up to date. Then it is not counted as cash any more.
  final bool paidFromBalance;
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;
  @override
  final bool isSynced;

  FundLot copyWith({
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isSynced,
  }) {
    return FundLot(
      id: id,
      accountId: accountId,
      kind: kind,
      fundCode: fundCode,
      units: units,
      cost: cost,
      boughtOn: boughtOn,
      paidFromBalance: paidFromBalance,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isSynced: isSynced ?? this.isSynced,
    );
  }

  factory FundLot.fromJson(Map<String, dynamic> json) {
    final deletedAt = json['deleted_at'] as String?;
    return FundLot(
      id: json['id'] as String,
      accountId: json['account_id'] as String,
      kind: FundKind.fromDbValue(json['kind'] as String),
      fundCode: json['fund_code'] as String,
      units: double.parse(json['units'].toString()),
      cost: double.parse(json['cost'].toString()),
      boughtOn: DateTime.parse(json['bought_on'] as String),
      paidFromBalance: json['paid_from_balance'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is FundLot &&
            other.id == id &&
            other.accountId == accountId &&
            other.kind == kind &&
            other.fundCode == fundCode &&
            other.units == units &&
            other.cost == cost &&
            other.boughtOn == boughtOn &&
            other.paidFromBalance == paidFromBalance &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.deletedAt == deletedAt &&
            other.isSynced == isSynced);
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    kind,
    fundCode,
    units,
    cost,
    boughtOn,
    paidFromBalance,
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
