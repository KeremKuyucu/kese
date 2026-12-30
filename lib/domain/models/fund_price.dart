import 'package:flutter/foundation.dart';

/// What one unit of a fund was worth on [date], in lira.
@immutable
class FundPrice {
  const FundPrice({
    required this.code,
    required this.date,
    required this.price,
  });

  final String code;
  final DateTime date;
  final double price;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is FundPrice &&
            other.code == code &&
            other.date == date &&
            other.price == price);
  }

  @override
  int get hashCode => Object.hash(code, date, price);

  @override
  String toString() => 'FundPrice($code, $date, $price)';
}
