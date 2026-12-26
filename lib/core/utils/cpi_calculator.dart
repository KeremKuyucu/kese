import '../../domain/models/cpi_index.dart';

/// Converts nominal amounts into inflation-adjusted (real) amounts indexed to
/// a target month using `cpi_indices`.
class CpiCalculator {
  CpiCalculator(List<CpiIndex> indices)
    : _byPeriod = {
        for (final entry in indices)
          if (entry.indexValue > 0 && entry.indexValue.isFinite)
            entry.period: entry.indexValue,
      } {
    _sortedPeriods = _byPeriod.keys.toList()..sort();
  }

  final Map<String, double> _byPeriod;
  late final List<String> _sortedPeriods;

  /// Formats a [DateTime] into `'YYYY-MM'` period key.
  static String periodKey(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$year-$month';
  }

  /// Most recent available CPI period key, or `null` when empty.
  String? get latestPeriod =>
      _sortedPeriods.isEmpty ? null : _sortedPeriods.last;

  /// Whether an official index exists for the month of [date], as opposed to
  /// falling back to a neighbouring month.
  bool hasPeriod(DateTime date) => _byPeriod.containsKey(periodKey(date));

  /// Resolves the CPI value for [period], falling back to the closest prior
  /// period, or the earliest available period if [period] precedes all data.
  double? _resolveCpi(String period) {
    final exact = _byPeriod[period];
    if (exact != null) {
      return exact;
    }
    if (_sortedPeriods.isEmpty) {
      return null;
    }

    String? closestPrior;
    for (final key in _sortedPeriods) {
      if (key.compareTo(period) <= 0) {
        closestPrior = key;
      } else {
        break;
      }
    }

    final fallbackKey = closestPrior ?? _sortedPeriods.first;
    return _byPeriod[fallbackKey];
  }

  /// Returns the multiplicative factor `targetCpi / expenseCpi`, or `null`
  /// when CPI data is unavailable.
  double? inflationMultiplier({
    required DateTime expenseDate,
    String? targetPeriod,
  }) {
    if (_sortedPeriods.isEmpty) {
      return null;
    }
    final resolvedTargetPeriod = targetPeriod ?? _sortedPeriods.last;
    final targetCpi = _resolveCpi(resolvedTargetPeriod);
    final expenseCpi = _resolveCpi(periodKey(expenseDate));
    if (targetCpi == null || expenseCpi == null || expenseCpi <= 0) {
      return null;
    }
    final multiplier = targetCpi / expenseCpi;
    if (multiplier.isNaN || multiplier.isInfinite || multiplier <= 0) {
      return null;
    }
    return multiplier;
  }

  /// Converts [nominalAmount] spent on [expenseDate] to purchasing power in
  /// [targetPeriod] (defaults to [latestPeriod]).
  double toRealAmount({
    required double nominalAmount,
    required DateTime expenseDate,
    String? targetPeriod,
  }) {
    final multiplier = inflationMultiplier(
      expenseDate: expenseDate,
      targetPeriod: targetPeriod,
    );
    if (multiplier == null) {
      return nominalAmount;
    }
    final result = nominalAmount * multiplier;
    if (result.isNaN || result.isInfinite) {
      return nominalAmount;
    }
    return result;
  }
}
