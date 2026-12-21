import 'package:flutter/foundation.dart';

/// Monthly Consumer Price Index (TÜFE) record matching `public.cpi_indices`.
@immutable
class CpiIndex {
  const CpiIndex({required this.period, required this.indexValue});

  /// Format `'YYYY-MM'` (e.g. `'2026-12'`).
  final String period;

  /// Numeric CPI index level (e.g. `2684.50`).
  final double indexValue;

  CpiIndex copyWith({String? period, double? indexValue}) {
    return CpiIndex(
      period: period ?? this.period,
      indexValue: indexValue ?? this.indexValue,
    );
  }

  factory CpiIndex.fromJson(Map<String, dynamic> json) {
    final rawValue = json['index_value'];
    final indexValue = rawValue is num
        ? rawValue.toDouble()
        : double.parse(rawValue.toString());
    return CpiIndex(period: json['period'] as String, indexValue: indexValue);
  }

  Map<String, dynamic> toJson() {
    return {'period': period, 'index_value': indexValue};
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CpiIndex &&
            other.period == period &&
            other.indexValue == indexValue);
  }

  @override
  int get hashCode => Object.hash(period, indexValue);

  @override
  String toString() => 'CpiIndex(period: $period, indexValue: $indexValue)';
}
