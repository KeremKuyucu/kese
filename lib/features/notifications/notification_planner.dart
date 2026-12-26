import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/subscription.dart';
import '../budgets/budgets_providers.dart';

@immutable
class ScheduledReminder {
  const ScheduledReminder({
    required this.title,
    required this.body,
    required this.when,
  });

  final String title;
  final String body;
  final DateTime when;
}

@immutable
class BudgetAlert {
  const BudgetAlert({
    required this.key,
    required this.title,
    required this.body,
  });

  /// Identifies the budget, period and threshold so each alert fires once.
  final String key;
  final String title;
  final String body;
}

/// Hour of day at which renewal reminders are delivered.
const int reminderHour = 10;

/// Reminders for the next renewals of every active subscription.
///
/// Several cycles are planned ahead because reminders are only recalculated
/// while the app is open.
List<ScheduledReminder> planRenewalReminders({
  required List<Subscription> subscriptions,
  required int daysBefore,
  required DateTime now,
  int cyclesAhead = 3,
}) {
  final reminders = <ScheduledReminder>[];
  for (final sub in subscriptions) {
    if (sub.status != SubscriptionStatus.active) continue;
    var renewal = sub.renewalDate;
    var planned = 0;
    while (planned < cyclesAhead) {
      final when = DateTime(
        renewal.year,
        renewal.month,
        renewal.day - daysBefore,
        reminderHour,
      );
      if (when.isAfter(now)) {
        final timing = switch (daysBefore) {
          0 => 'bugün',
          1 => 'yarın',
          _ => '$daysBefore gün sonra',
        };
        reminders.add(
          ScheduledReminder(
            title: '${sub.name} $timing yenileniyor',
            body:
                '${AppFormatters.currency(sub.price, currency: sub.currency)} • ${AppFormatters.fullDate(renewal)}',
            when: when,
          ),
        );
        planned++;
      }
      renewal = sub.nextRenewalDate(fromDate: renewal);
    }
  }
  reminders.sort((a, b) => a.when.compareTo(b.when));
  return reminders;
}

/// Alerts for expense budgets that reached 80% or 100% of their limit.
/// Only the highest reached threshold is returned for each budget.
List<BudgetAlert> planBudgetAlerts(List<BudgetWithProgress> budgets) {
  final alerts = <BudgetAlert>[];
  for (final item in budgets) {
    final budget = item.budget;
    if (budget.isSavings || item.rawPercent < 80) continue;
    final isFull = item.rawPercent >= 100;
    final period = item.periodStart.toIso8601String().substring(0, 10);
    final spent = AppFormatters.currency(
      item.currentAmount,
      currency: budget.currency,
    );
    final limit = AppFormatters.currency(
      budget.limitAmount,
      currency: budget.currency,
    );
    alerts.add(
      BudgetAlert(
        key: '${budget.id}|$period|${isFull ? 100 : 80}',
        title: isFull
            ? '${budget.name} bütçesi doldu'
            : '${budget.name} bütçesinin %${item.rawPercent.floor()} kadarı doldu',
        body: '$spent / $limit',
      ),
    );
  }
  return alerts;
}
