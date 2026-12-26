import 'package:flutter/foundation.dart';

import 'sync_record.dart';

/// Budget type matching `public.budgets.budget_type`.
enum BudgetType {
  expense('expense', 'Gider Bütçesi'),
  savings('savings', 'Tasarruf Bütçesi');

  const BudgetType(this.dbValue, this.labelTr);

  final String dbValue;
  final String labelTr;

  static BudgetType fromDbValue(String value) {
    return BudgetType.values.firstWhere(
      (type) => type.dbValue == value.toLowerCase(),
      orElse: () => BudgetType.expense,
    );
  }
}

/// Budget period cadence matching `public.budgets.period_type`.
enum BudgetPeriodType {
  weekly('weekly', 'Haftalık'),
  monthly('monthly', 'Aylık'),
  yearly('yearly', 'Yıllık'),
  custom('custom', 'Özel');

  const BudgetPeriodType(this.dbValue, this.labelTr);

  final String dbValue;
  final String labelTr;

  static BudgetPeriodType fromDbValue(String value) {
    return BudgetPeriodType.values.firstWhere(
      (period) => period.dbValue == value.toLowerCase(),
      orElse: () => BudgetPeriodType.monthly,
    );
  }
}

/// Category filter rule matching `public.budgets.category_filter_mode`.
enum CategoryFilterMode {
  all('all', 'Tümü'),
  include('include', 'Dahil Et'),
  exclude('exclude', 'Hariç Tut');

  const CategoryFilterMode(this.dbValue, this.labelTr);

  final String dbValue;
  final String labelTr;

  static CategoryFilterMode fromDbValue(String value) {
    return CategoryFilterMode.values.firstWhere(
      (mode) => mode.dbValue == value.toLowerCase(),
      orElse: () => CategoryFilterMode.all,
    );
  }
}

/// Immutable budget domain model matching `public.budgets` 1:1 plus offline
/// sync metadata (`isSynced`).
@immutable
class Budget implements SyncRecord {
  const Budget({
    required this.id,
    required this.name,
    this.budgetType = BudgetType.expense,
    required this.amountLimit,
    this.currency = 'TRY',
    this.periodType = BudgetPeriodType.monthly,
    required this.startDate,
    this.endDate,
    this.categoryFilterMode = CategoryFilterMode.all,
    this.categories = const [],
    this.colorHex = '#4FC3F7',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isSynced = false,
  });

  @override
  final String id;
  final String name;
  final BudgetType budgetType;
  final double amountLimit;
  final String currency;
  final BudgetPeriodType periodType;
  final DateTime startDate;
  final DateTime? endDate;
  final CategoryFilterMode categoryFilterMode;
  final List<String> categories;
  final String colorHex;
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;
  @override
  final bool isSynced;

  bool get isSavings => budgetType == BudgetType.savings;
  double get limitAmount => amountLimit;
  bool get isDeleted => deletedAt != null;

  /// Returns whether an expense category counts toward this budget.
  bool matchesCategory(String category) {
    if (categoryFilterMode == CategoryFilterMode.all || categories.isEmpty) {
      return true;
    }
    final normalized = category.trim().toLowerCase();
    final contains = categories.any(
      (item) => item.trim().toLowerCase() == normalized,
    );
    return switch (categoryFilterMode) {
      CategoryFilterMode.all => true,
      CategoryFilterMode.include => contains,
      CategoryFilterMode.exclude => !contains,
    };
  }

  /// Computes the active `[start, end]` calendar window containing
  /// [referenceDate] (or starting at [startDate] when in the future).
  (DateTime start, DateTime end) currentPeriodRange(DateTime referenceDate) {
    var windowStart = DateTime(startDate.year, startDate.month, startDate.day);
    final ref = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );

    if (periodType == BudgetPeriodType.custom) {
      final rawEnd = endDate ?? windowStart;
      final endDay = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
      return (windowStart, endDay.isBefore(windowStart) ? windowStart : endDay);
    }

    DateTime endFor(DateTime start) {
      return switch (periodType) {
        BudgetPeriodType.weekly => DateTime(
          start.year,
          start.month,
          start.day + 6,
        ),
        BudgetPeriodType.monthly => _periodEndForMonths(start, 1),
        BudgetPeriodType.yearly => _periodEndForMonths(start, 12),
        BudgetPeriodType.custom => start,
      };
    }

    DateTime nextStartAfter(DateTime start) {
      return switch (periodType) {
        BudgetPeriodType.weekly => DateTime(
          start.year,
          start.month,
          start.day + 7,
        ),
        BudgetPeriodType.monthly => _addMonthsClamped(start, 1),
        BudgetPeriodType.yearly => _addMonthsClamped(start, 12),
        BudgetPeriodType.custom => start,
      };
    }

    if (ref.isBefore(windowStart)) {
      return (windowStart, endFor(windowStart));
    }

    var windowEnd = endFor(windowStart);
    while (ref.isAfter(windowEnd)) {
      windowStart = nextStartAfter(windowStart);
      windowEnd = endFor(windowStart);
    }
    return (windowStart, windowEnd);
  }

  static DateTime _periodEndForMonths(DateTime start, int months) {
    final nextStart = _addMonthsClamped(start, months);
    return DateTime(nextStart.year, nextStart.month, nextStart.day - 1);
  }

  static DateTime _addMonthsClamped(DateTime date, int monthsToAdd) {
    final totalMonths = (date.year * 12 + (date.month - 1)) + monthsToAdd;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final lastDayOfTarget = DateTime(targetYear, targetMonth + 1, 0).day;
    final targetDay = date.day > lastDayOfTarget ? lastDayOfTarget : date.day;
    return DateTime(targetYear, targetMonth, targetDay);
  }

  static String _formatDateOnly(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static final RegExp _currencyRegex = RegExp(r'^[A-Z]{3}$');
  static final RegExp _hexColorRegex = RegExp(r'^#[0-9A-Fa-f]{6}$');

  Budget copyWith({
    String? id,
    String? name,
    BudgetType? budgetType,
    double? amountLimit,
    String? currency,
    BudgetPeriodType? periodType,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    CategoryFilterMode? categoryFilterMode,
    List<String>? categories,
    String? colorHex,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isSynced,
  }) {
    return Budget(
      id: id ?? this.id,
      name: name ?? this.name,
      budgetType: budgetType ?? this.budgetType,
      amountLimit: amountLimit ?? this.amountLimit,
      currency: currency ?? this.currency,
      periodType: periodType ?? this.periodType,
      startDate: startDate ?? this.startDate,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      categoryFilterMode: categoryFilterMode ?? this.categoryFilterMode,
      categories: categories ?? this.categories,
      colorHex: colorHex ?? this.colorHex,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isSynced: isSynced ?? this.isSynced,
    );
  }

  factory Budget.fromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.parse(json['created_at'] as String);
    final rawLimit = json['amount_limit'];
    final amountLimit = rawLimit is num
        ? rawLimit.toDouble()
        : double.parse(rawLimit.toString());
    final rawCategories = json['categories'];
    final categories = rawCategories is List
        ? rawCategories.map((e) => e.toString()).toList()
        : const <String>[];
    final mode = CategoryFilterMode.fromDbValue(
      (json['category_filter_mode'] as String?) ?? 'all',
    );
    final endRaw = json['end_date'] as String?;

    return Budget(
      id: json['id'] as String,
      name: json['name'] as String,
      budgetType: BudgetType.fromDbValue(
        (json['budget_type'] as String?) ?? 'expense',
      ),
      amountLimit: amountLimit,
      currency: (json['currency'] as String?) ?? 'TRY',
      periodType: BudgetPeriodType.fromDbValue(
        (json['period_type'] as String?) ?? 'monthly',
      ),
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: endRaw != null ? DateTime.parse(endRaw) : null,
      categoryFilterMode: categories.isEmpty ? CategoryFilterMode.all : mode,
      categories: mode == CategoryFilterMode.all ? const [] : categories,
      colorHex: (json['color_hex'] as String?) ?? '#4FC3F7',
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

  /// Exact 14-column payload matching `public.budgets` and all CHECK constraints.
  Map<String, dynamic> toRemoteJson() {
    final normalizedCurrency = currency.trim().toUpperCase();
    final safeCurrency = _currencyRegex.hasMatch(normalizedCurrency)
        ? normalizedCurrency
        : 'TRY';

    final normalizedColor = colorHex.trim();
    final safeColor = _hexColorRegex.hasMatch(normalizedColor)
        ? normalizedColor
        : '#4FC3F7';

    final cleanCategories = categories
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    final effectiveMode =
        categoryFilterMode == CategoryFilterMode.all || cleanCategories.isEmpty
        ? CategoryFilterMode.all
        : categoryFilterMode;
    final effectiveCategories = effectiveMode == CategoryFilterMode.all
        ? const <String>[]
        : cleanCategories;

    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    DateTime? effectiveEnd;
    if (periodType == BudgetPeriodType.custom) {
      final candidate = endDate ?? startDay;
      final endDay = DateTime(candidate.year, candidate.month, candidate.day);
      effectiveEnd = endDay.isBefore(startDay) ? startDay : endDay;
    } else if (endDate != null) {
      final endDay = DateTime(endDate!.year, endDate!.month, endDate!.day);
      effectiveEnd = endDay.isBefore(startDay) ? null : endDay;
    }

    return {
      'id': id,
      'name': name.trim(),
      'budget_type': budgetType.dbValue,
      'amount_limit': amountLimit,
      'currency': safeCurrency,
      'period_type': periodType.dbValue,
      'start_date': _formatDateOnly(startDay),
      'end_date': effectiveEnd != null ? _formatDateOnly(effectiveEnd) : null,
      'category_filter_mode': effectiveMode.dbValue,
      'categories': effectiveCategories,
      'color_hex': safeColor,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toJson() {
    return {...toRemoteJson(), 'is_synced': isSynced};
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Budget &&
            other.id == id &&
            other.name == name &&
            other.budgetType == budgetType &&
            other.amountLimit == amountLimit &&
            other.currency == currency &&
            other.periodType == periodType &&
            other.startDate == startDate &&
            other.endDate == endDate &&
            other.categoryFilterMode == categoryFilterMode &&
            listEquals(other.categories, categories) &&
            other.colorHex == colorHex &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.deletedAt == deletedAt &&
            other.isSynced == isSynced);
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    budgetType,
    amountLimit,
    currency,
    periodType,
    startDate,
    endDate,
    categoryFilterMode,
    Object.hashAll(categories),
    colorHex,
    createdAt,
    updatedAt,
    deletedAt,
    isSynced,
  );
}
