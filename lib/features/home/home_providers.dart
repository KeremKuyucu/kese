import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/categories.dart';
import '../../core/theme/theme_provider.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/subscription.dart';
import '../transactions/money_flow.dart';

/// Modular blocks shown on the Home screen and configurable via HomeEditScreen.
enum HomeSectionType {
  summaryCards('Özet Kartlar', Icons.dashboard_outlined),
  spendingChart('Çizgi Grafiği', Icons.show_chart_rounded),
  upcomingSubscriptions('Yaklaşan Abonelikler', Icons.event_repeat_rounded),
  budgetsOverview('Bütçeler', Icons.pie_chart_outline_rounded),
  recentTransactions('Son İşlemler', Icons.receipt_long_outlined);

  const HomeSectionType(this.labelTr, this.icon);

  final String labelTr;
  final IconData icon;
}

@immutable
class HomeSectionItem {
  const HomeSectionItem({required this.type, required this.isEnabled});

  final HomeSectionType type;
  final bool isEnabled;

  HomeSectionItem copyWith({bool? isEnabled}) {
    return HomeSectionItem(
      type: type,
      isEnabled: isEnabled ?? this.isEnabled,
    );
  }
}

class HomeLayoutNotifier extends Notifier<List<HomeSectionItem>> {
  static const String _storageKey = 'home_layout_sections_v1';

  static List<HomeSectionItem> _defaultLayout() {
    return const [
      HomeSectionItem(type: HomeSectionType.spendingChart, isEnabled: true),
      HomeSectionItem(type: HomeSectionType.summaryCards, isEnabled: true),
      HomeSectionItem(
        type: HomeSectionType.upcomingSubscriptions,
        isEnabled: true,
      ),
      HomeSectionItem(type: HomeSectionType.budgetsOverview, isEnabled: true),
      HomeSectionItem(
        type: HomeSectionType.recentTransactions,
        isEnabled: true,
      ),
    ];
  }

  @override
  List<HomeSectionItem> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs?.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      return _defaultLayout();
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return _defaultLayout();
      }
      final result = <HomeSectionItem>[];
      final seen = <HomeSectionType>{};
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final typeName = entry['type'] as String?;
        final isEnabled = entry['enabled'] as bool?;
        if (typeName == null || isEnabled == null) continue;
        HomeSectionType? matched;
        for (final candidate in HomeSectionType.values) {
          if (candidate.name == typeName) {
            matched = candidate;
            break;
          }
        }
        if (matched != null && seen.add(matched)) {
          result.add(HomeSectionItem(type: matched, isEnabled: isEnabled));
        }
      }
      // Forward compatibility: append any newly added section types.
      for (final type in HomeSectionType.values) {
        if (seen.add(type)) {
          result.add(HomeSectionItem(type: type, isEnabled: true));
        }
      }
      if (result.every((item) => !item.isEnabled)) {
        return _defaultLayout();
      }
      return result;
    } catch (_) {
      return _defaultLayout();
    }
  }

  void _persist(List<HomeSectionItem> items) {
    final payload = [
      for (final item in items)
        {'type': item.type.name, 'enabled': item.isEnabled},
    ];
    ref
        .read(sharedPreferencesProvider)
        ?.setString(_storageKey, jsonEncode(payload));
  }

  void toggleSection(HomeSectionType type) {
    final enabledCount = state.where((item) => item.isEnabled).length;
    final next = [
      for (final item in state)
        if (item.type == type)
          // Keep at least one enabled block on the home screen.
          item.isEnabled && enabledCount <= 1
              ? item
              : item.copyWith(isEnabled: !item.isEnabled)
        else
          item,
    ];
    state = next;
    _persist(next);
  }

  /// Reorders enabled home sections using the adjusted `newIndex` provided by
  /// `ReorderableListView.onReorderItem`.
  void reorderEnabled(int oldIndex, int newIndex) {
    final enabled = state.where((item) => item.isEnabled).toList();
    final disabled = state.where((item) => !item.isEnabled).toList();
    if (oldIndex < 0 || oldIndex >= enabled.length) {
      return;
    }
    final targetIndex = newIndex.clamp(0, enabled.length - 1);
    final moved = enabled.removeAt(oldIndex);
    enabled.insert(targetIndex, moved);
    final next = [...enabled, ...disabled];
    state = next;
    _persist(next);
  }
}

final homeLayoutProvider =
    NotifierProvider<HomeLayoutNotifier, List<HomeSectionItem>>(
      HomeLayoutNotifier.new,
    );

@immutable
class DailySpendingPoint {
  const DailySpendingPoint({required this.date, required this.total});

  final DateTime date;
  final double total;
}

@immutable
class HomeDashboardStats {
  const HomeDashboardStats({
    required this.monthlyExpenseTotal,
    required this.monthlyExpenseCount,
    required this.topCategory,
    required this.topCategoryAmount,
    required this.monthlyIncomeTotal,
    required this.pendingSubscriptions,
    required this.last30DaysPoints,
    required this.upcomingSubscriptions,
    required this.recentExpenses,
  });

  final double monthlyExpenseTotal;
  final int monthlyExpenseCount;
  final String? topCategory;
  final double topCategoryAmount;
  final double monthlyIncomeTotal;

  /// Renewals of active subscriptions that fall in this month and whose charge
  /// is not among the expenses yet, at their full price.
  final double pendingSubscriptions;
  final List<DailySpendingPoint> last30DaysPoints;
  final List<Subscription> upcomingSubscriptions;
  final List<Expense> recentExpenses;

  double get combinedMonthlyLoad =>
      monthlyExpenseTotal + pendingSubscriptions;

  double get monthlyBalance => monthlyIncomeTotal - monthlyExpenseTotal;
}

/// How many renewals of [sub] in the month of [now] are still to be paid.
///
/// One whose day has passed counts too: it is either late or its expense was
/// not entered. What was left unpaid in earlier months does not.
int _pendingRenewals(Subscription sub, DateTime now, DateTime? lastCharge) {
  // Banks book a charge some days off, but it pays for the renewal it is
  // closest to.
  final halfCycle = switch (sub.billingCycle) {
    BillingCycle.weekly => 3,
    BillingCycle.monthly => 15,
    BillingCycle.yearly => 182,
  };
  final paidUntil = lastCharge == null
      ? null
      : DateTime(
          lastCharge.year,
          lastCharge.month,
          lastCharge.day + halfCycle,
        );
  final monthStart = DateTime(now.year, now.month);
  final nextMonth = DateTime(now.year, now.month + 1);
  var count = 0;
  for (
    var renewal = sub.renewalDate;
    renewal.isBefore(nextMonth);
    renewal = sub.nextRenewalDate(fromDate: renewal)
  ) {
    final isPaid = paidUntil != null && !renewal.isAfter(paidUntil);
    if (!renewal.isBefore(monthStart) && !isPaid) count++;
  }
  return count;
}

final homeDashboardStatsProvider = Provider<AsyncValue<HomeDashboardStats>>((
  ref,
) {
  final flowAsync = ref.watch(moneyFlowProvider);
  final subsAsync = ref.watch(subscriptionsStreamProvider);
  final now = ref.watch(nowProvider);

  if (flowAsync.isLoading && !flowAsync.hasValue) {
    return const AsyncValue.loading();
  }
  if (flowAsync.hasError && !flowAsync.hasValue) {
    return AsyncValue.error(
      flowAsync.error!,
      flowAsync.stackTrace ?? StackTrace.current,
    );
  }

  final flow = flowAsync.requireValue;
  final expenses = flow.expenses;
  final subscriptions = subsAsync.value ?? const [];

  bool isThisMonth(DateTime date) =>
      date.year == now.year && date.month == now.month;

  var monthlyTotal = 0.0;
  var monthlyCount = 0;
  final categoryTotals = <String, double>{};
  final lastCharges = <String, DateTime>{};

  for (final expense in expenses) {
    if (isThisMonth(expense.date)) monthlyCount += 1;
    if (expense.subscriptionId case final id?) {
      lastCharges.update(
        id,
        (last) => expense.date.isAfter(last) ? expense.date : last,
        ifAbsent: () => expense.date,
      );
    }
  }
  for (final expense in flow.spending.where((e) => isThisMonth(e.date))) {
    monthlyTotal += expense.amount;
    if (expense.category == IncomeCategories.refund) continue;
    categoryTotals.update(
      expense.category,
      (existing) => existing + expense.amount,
      ifAbsent: () => expense.amount,
    );
  }

  String? topCategory;
  var topCategoryAmount = 0.0;
  for (final entry in categoryTotals.entries) {
    if (entry.value > topCategoryAmount) {
      topCategory = entry.key;
      topCategoryAmount = entry.value;
    }
  }

  var monthlyIncome = 0.0;
  for (final income in flow.earnings) {
    if (isThisMonth(income.date)) {
      monthlyIncome += income.amount;
    }
  }

  var pendingSubscriptions = 0.0;
  final upcoming = <Subscription>[];
  for (final sub in subscriptions) {
    if (sub.status == SubscriptionStatus.active) {
      pendingSubscriptions +=
          sub.price * _pendingRenewals(sub, now, lastCharges[sub.id]);

      final days = sub.daysUntilRenewal(now);
      if (days >= 0 && days <= 7) {
        upcoming.add(sub);
      }
    }
  }
  upcoming.sort((a, b) => a.renewalDate.compareTo(b.renewalDate));

  // Build cumulative spending line over the last 30 days.
  final today = DateTime(now.year, now.month, now.day);
  final dailySums = <DateTime, double>{};
  for (final expense in flow.spending) {
    final day = DateTime(
      expense.date.year,
      expense.date.month,
      expense.date.day,
    );
    dailySums.update(
      day,
      (value) => value + expense.amount,
      ifAbsent: () => expense.amount,
    );
  }

  final points = <DailySpendingPoint>[];
  var running = 0.0;
  for (var i = 29; i >= 0; i--) {
    // A day is not always 24 hours long.
    final day = DateTime(today.year, today.month, today.day - i);
    running += dailySums[day] ?? 0.0;
    // The money back may be for something bought before these days.
    points.add(DailySpendingPoint(date: day, total: math.max(0, running)));
  }

  final recent = expenses.take(4).toList();

  return AsyncValue.data(
    HomeDashboardStats(
      monthlyExpenseTotal: monthlyTotal,
      monthlyExpenseCount: monthlyCount,
      topCategory: topCategory,
      topCategoryAmount: topCategoryAmount,
      monthlyIncomeTotal: monthlyIncome,
      pendingSubscriptions: pendingSubscriptions,
      last30DaysPoints: points,
      upcomingSubscriptions: upcoming,
      recentExpenses: recent,
    ),
  );
});
