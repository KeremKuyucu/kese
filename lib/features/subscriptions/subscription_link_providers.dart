import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_provider.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/subscription.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/repositories/subscription_repository.dart';
import 'subscription_matcher.dart';

final subscriptionMatcherProvider = Provider<SubscriptionMatcher>((ref) {
  return SubscriptionMatcher(
    subscriptions: ref.watch(subscriptionsStreamProvider).value ?? const [],
    expenses: ref.watch(expensesStreamProvider).value ?? const [],
  );
});

/// Ids of expenses the user said do not belong to a subscription.
class DismissedLinksNotifier extends Notifier<Set<String>> {
  static const String _key = 'subscription_link_dismissed_v1';

  @override
  Set<String> build() {
    final stored = ref.watch(sharedPreferencesProvider)?.getStringList(_key);
    return {...?stored};
  }

  void dismiss(Iterable<String> expenseIds) {
    state = {...state, ...expenseIds};
    ref.read(sharedPreferencesProvider)?.setStringList(_key, state.toList());
  }
}

final dismissedLinksProvider =
    NotifierProvider<DismissedLinksNotifier, Set<String>>(
      DismissedLinksNotifier.new,
    );

@immutable
class SubscriptionLinkSuggestion {
  const SubscriptionLinkSuggestion({
    required this.expense,
    required this.subscription,
  });

  final Expense expense;
  final Subscription subscription;
}

/// Saved expenses that look like subscription charges but are not linked yet.
final subscriptionLinkSuggestionsProvider =
    Provider<List<SubscriptionLinkSuggestion>>((ref) {
      final expenses = ref.watch(expensesStreamProvider).value ?? const [];
      final matcher = ref.watch(subscriptionMatcherProvider);
      final dismissed = ref.watch(dismissedLinksProvider);
      final suggestions = <SubscriptionLinkSuggestion>[];
      for (final expense in expenses) {
        if (expense.subscriptionId != null || dismissed.contains(expense.id)) {
          continue;
        }
        final match = matcher.match(
          description: expense.bankDescription ?? expense.description,
          amount: expense.amount,
          date: expense.date,
          currency: expense.currency,
          installment: expense.installment,
        );
        if (match != null) {
          suggestions.add(
            SubscriptionLinkSuggestion(expense: expense, subscription: match),
          );
        }
      }
      return suggestions;
    });

/// Most recent linked card charge for each subscription id.
final lastSubscriptionChargesProvider = Provider<Map<String, Expense>>((ref) {
  final expenses = ref.watch(expensesStreamProvider).value ?? const [];
  final latest = <String, Expense>{};
  for (final expense in expenses) {
    final id = expense.subscriptionId;
    if (id == null) continue;
    final current = latest[id];
    if (current == null || expense.date.isAfter(current.date)) {
      latest[id] = expense;
    }
  }
  return latest;
});

/// Links charges to subscriptions and moves renewal dates past paid periods.
class SubscriptionLinker {
  const SubscriptionLinker({
    required this.expenses,
    required this.subscriptions,
  });

  final ExpenseRepository expenses;
  final SubscriptionRepository subscriptions;

  Future<void> link(Iterable<SubscriptionLinkSuggestion> links) async {
    for (final item in links) {
      await expenses.updateExpense(
        item.expense.copyWith(subscriptionId: item.subscription.id),
      );
    }
    await settle({for (final item in links) item.subscription.id});
  }

  /// Advances each subscription past its newest linked charge. Safe to repeat.
  Future<void> settle(Set<String> subscriptionIds) async {
    final all = await expenses.getExpenses();
    for (final id in subscriptionIds) {
      final sub = await subscriptions.getSubscriptionById(id);
      final charges = all.where((e) => e.subscriptionId == id);
      if (sub == null || charges.isEmpty) continue;
      final newest = charges
          .map((e) => e.date)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      final renewal = SubscriptionMatcher.renewalAfterCharge(sub, newest);
      if (renewal != sub.renewalDate) {
        await subscriptions.updateSubscription(
          sub.copyWith(renewalDate: renewal),
        );
      }
    }
  }
}

final subscriptionLinkerProvider = Provider<SubscriptionLinker>((ref) {
  return SubscriptionLinker(
    expenses: ref.watch(expenseRepositoryProvider),
    subscriptions: ref.watch(subscriptionRepositoryProvider),
  );
});
