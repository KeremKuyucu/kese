import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/models/subscription.dart';

enum SubscriptionSort {
  renewalAsc('Yenileme Tarihi'),
  priceDesc('Tutar: Yüksek → Düşük'),
  priceAsc('Tutar: Düşük → Yüksek'),
  nameAsc('İsim (A → Z)');

  const SubscriptionSort(this.labelTr);

  final String labelTr;
}

@immutable
class SubscriptionsFilterState {
  const SubscriptionsFilterState({
    this.searchQuery = '',
    this.statusFilter,
    this.categoryFilter,
    this.sort = SubscriptionSort.renewalAsc,
  });

  final String searchQuery;
  final SubscriptionStatus? statusFilter;
  final String? categoryFilter;
  final SubscriptionSort sort;

  bool get hasActiveFilter =>
      searchQuery.trim().isNotEmpty ||
      statusFilter != null ||
      categoryFilter != null;

  SubscriptionsFilterState copyWith({
    String? searchQuery,
    SubscriptionStatus? statusFilter,
    bool clearStatus = false,
    String? categoryFilter,
    bool clearCategory = false,
    SubscriptionSort? sort,
  }) {
    return SubscriptionsFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      statusFilter: clearStatus ? null : (statusFilter ?? this.statusFilter),
      categoryFilter: clearCategory
          ? null
          : (categoryFilter ?? this.categoryFilter),
      sort: sort ?? this.sort,
    );
  }
}

class SubscriptionsFilterNotifier extends Notifier<SubscriptionsFilterState> {
  @override
  SubscriptionsFilterState build() => const SubscriptionsFilterState();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setStatus(SubscriptionStatus? status) {
    if (status == null) {
      state = state.copyWith(clearStatus: true);
    } else {
      state = state.copyWith(statusFilter: status);
    }
  }

  void setCategory(String? category) {
    if (category == null) {
      state = state.copyWith(clearCategory: true);
    } else {
      state = state.copyWith(categoryFilter: category);
    }
  }

  void setSort(SubscriptionSort sort) {
    state = state.copyWith(sort: sort);
  }

  void clearFilters() {
    state = state.copyWith(
      searchQuery: '',
      clearStatus: true,
      clearCategory: true,
    );
  }
}

final subscriptionsFilterProvider =
    NotifierProvider<SubscriptionsFilterNotifier, SubscriptionsFilterState>(
      SubscriptionsFilterNotifier.new,
    );

@immutable
class SubscriptionsMetrics {
  const SubscriptionsMetrics({
    required this.monthlyFixedCost,
    required this.yearlyEstimate,
    required this.dueIn7DaysCount,
    required this.dueIn30DaysCount,
    required this.activeCount,
    required this.totalCount,
  });

  final double monthlyFixedCost;
  final double yearlyEstimate;
  final int dueIn7DaysCount;
  final int dueIn30DaysCount;
  final int activeCount;
  final int totalCount;

  int get inactiveCount => totalCount - activeCount;
}

@immutable
class SubscriptionsViewData {
  const SubscriptionsViewData({required this.metrics, required this.items});

  final SubscriptionsMetrics metrics;
  final List<Subscription> items;
}

final subscriptionsViewDataProvider =
    Provider<AsyncValue<SubscriptionsViewData>>((ref) {
      final subsAsync = ref.watch(subscriptionsStreamProvider);
      final filter = ref.watch(subscriptionsFilterProvider);
      final now = ref.watch(nowProvider);

      return subsAsync.whenData((allSubs) {
        var monthlyFixed = 0.0;
        var yearlyEstimate = 0.0;
        var due7 = 0;
        var due30 = 0;
        var activeCount = 0;

        for (final sub in allSubs) {
          if (sub.status == SubscriptionStatus.active) {
            activeCount += 1;
            // Sum raw unrounded equivalents to prevent rounding drift.
            monthlyFixed += sub.rawMonthlyEquivalent;
            yearlyEstimate += sub.rawYearlyEquivalent;
            final daysLeft = sub.daysUntilRenewal(now);
            if (daysLeft >= 0 && daysLeft <= 7) {
              due7 += 1;
            }
            if (daysLeft >= 0 && daysLeft <= 30) {
              due30 += 1;
            }
          }
        }

        final query = filter.searchQuery.trim().toLowerCase();
        final filtered = allSubs.where((sub) {
          if (filter.statusFilter != null &&
              sub.status != filter.statusFilter) {
            return false;
          }
          if (filter.categoryFilter != null &&
              sub.category != filter.categoryFilter) {
            return false;
          }
          if (query.isNotEmpty) {
            final inName = sub.name.toLowerCase().contains(query);
            final inMethod =
                sub.paymentMethod?.toLowerCase().contains(query) ?? false;
            final inNotes = sub.notes?.toLowerCase().contains(query) ?? false;
            final inCat = sub.category.toLowerCase().contains(query);
            if (!inName && !inMethod && !inNotes && !inCat) {
              return false;
            }
          }
          return true;
        }).toList();

        filtered.sort((a, b) {
          return switch (filter.sort) {
            SubscriptionSort.renewalAsc => a.renewalDate.compareTo(
              b.renewalDate,
            ),
            SubscriptionSort.priceDesc => b.price.compareTo(a.price),
            SubscriptionSort.priceAsc => a.price.compareTo(b.price),
            SubscriptionSort.nameAsc => a.name.toLowerCase().compareTo(
              b.name.toLowerCase(),
            ),
          };
        });

        return SubscriptionsViewData(
          metrics: SubscriptionsMetrics(
            monthlyFixedCost: monthlyFixed,
            yearlyEstimate: yearlyEstimate,
            dueIn7DaysCount: due7,
            dueIn30DaysCount: due30,
            activeCount: activeCount,
            totalCount: allSubs.length,
          ),
          items: filtered,
        );
      });
    });

/// Handles taps on "Ödendi".
class SubscriptionPayer {
  SubscriptionPayer(this._ref);

  final Ref _ref;
  DateTime? _lastTap;

  static const Duration _doubleTap = Duration(milliseconds: 600);

  /// Moves the renewal of [id] one period on. Returns false when nothing was
  /// done, because the tap is the second half of a double tap: by then the list
  /// has moved, and it would pay another period or even another subscription.
  Future<bool> markAsPaid(String id) async {
    final now = _ref.read(clockProvider)();
    final last = _lastTap;
    if (last != null && now.difference(last).abs() < _doubleTap) return false;
    _lastTap = now;
    await _ref.read(subscriptionRepositoryProvider).markAsPaid(id);
    return true;
  }
}

final subscriptionPayerProvider = Provider<SubscriptionPayer>(
  SubscriptionPayer.new,
);
