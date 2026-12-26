import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/subscription.dart';

enum ReminderKind { renewal, statement }

@immutable
class ScheduledReminder {
  const ScheduledReminder({
    required this.kind,
    required this.title,
    required this.body,
    required this.when,
  });

  final ReminderKind kind;
  final String title;
  final String body;
  final DateTime when;
}

/// Hour of day at which reminders are delivered.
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
            kind: ReminderKind.renewal,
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

/// Reminders to load a bank statement, on every Monday or first of the month.
///
/// Banks send nothing when the card is used, so budgets and the analysis are
/// only as current as the last statement.
List<ScheduledReminder> planStatementReminders({
  required bool weekly,
  required DateTime now,
  int count = 6,
}) {
  DateTime at(int index) => weekly
      ? DateTime(
          now.year,
          now.month,
          now.day - now.weekday + DateTime.monday + 7 * index,
          reminderHour,
        )
      : DateTime(now.year, now.month + index, 1, reminderHour);

  final first = at(0).isAfter(now) ? 0 : 1;
  return [
    for (var i = first; i < first + count; i++)
      ScheduledReminder(
        kind: ReminderKind.statement,
        title: 'Ekstreni yükleme zamanı',
        body: weekly
            ? 'Geçen haftanın hareketlerini ekle, bütçen güncel kalsın.'
            : '${AppFormatters.monthName(at(i - 1).month)} hareketlerini ekle, '
                  'bütçen ve analizin güncel kalsın.',
        when: at(i),
      ),
  ];
}
