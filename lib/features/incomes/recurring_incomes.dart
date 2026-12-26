import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../data/providers/repository_providers.dart';
import '../../data/sync/sync_service.dart';
import '../../domain/models/income.dart';
import '../auth/auth_providers.dart';

/// First occurrence after [date], falling back to the last day of shorter
/// months (a salary on the 31st arrives on 28 February).
DateTime nextRepeatDate(DateTime date, int repeatDay) {
  final lastDay = DateTime(date.year, date.month + 2, 0).day;
  return DateTime(
    date.year,
    date.month + 1,
    repeatDay > lastDay ? lastDay : repeatDay,
  );
}

/// Same id on every device, so two phones never add the same month twice.
@visibleForTesting
String nextOccurrenceId(String incomeId) =>
    const Uuid().v5(Namespace.url.value, 'kese-income:$incomeId:next');

/// Records to save so that every repeating income is up to date on [today].
///
/// Only the newest record of a series carries [Income.repeatDay]. Adding the
/// next month hands it over, so later months copy the latest amount and
/// deleting a past month never brings it back.
List<Income> planRecurringIncomes(List<Income> incomes, DateTime today) {
  final known = {for (final income in incomes) income.id: income};
  final changed = <String, Income>{};

  void put(Income income) {
    known[income.id] = income;
    changed[income.id] = income;
  }

  for (final id in [
    for (final income in incomes)
      if (income.repeatDay != null) income.id,
  ]) {
    var current = known[id]!;
    while (current.repeatDay != null) {
      final day = current.repeatDay!;
      final date = nextRepeatDate(current.date, day);
      if (date.isAfter(today)) break;

      final nextId = nextOccurrenceId(current.id);
      final existing = known[nextId];
      put(current.copyWith(clearRepeatDay: true));
      if (existing == null) {
        put(
          Income(
            id: nextId,
            date: date,
            description: current.description,
            amount: current.amount,
            currency: current.currency,
            category: current.category,
            repeatDay: day,
            accountId: current.accountId,
            createdAt: today,
            updatedAt: today,
          ),
        );
      } else if (existing.repeatDay == null) {
        put(existing.copyWith(repeatDay: day));
      }
      current = known[nextId]!;
    }
  }
  return changed.values.toList();
}

/// Adds due monthly incomes. Watched once from the app root.
///
/// Waits for the first sync attempt, so records another device already added or
/// edited are known before anything is created.
final recurringIncomesRunnerProvider = Provider<void>((ref) {
  var isRunning = false;

  Future<void> run() async {
    final phase = ref.read(syncControllerProvider).phase;
    final isReady = phase == SyncPhase.synced || phase == SyncPhase.error;
    if (isRunning || !isReady || ref.read(currentUserProvider) == null) {
      return;
    }
    isRunning = true;
    try {
      final repository = ref.read(incomeRepositoryProvider);
      final today = ref.read(nowProvider);
      final due = planRecurringIncomes(await repository.getIncomes(), today);
      if (due.isNotEmpty) {
        await repository.saveIncomes(due);
      }
    } catch (error) {
      debugPrint('Aylık gelirler eklenemedi: $error');
    } finally {
      isRunning = false;
    }
  }

  ref.listen(syncControllerProvider, (_, _) => run());
  ref.listen(incomesStreamProvider, (_, _) => run());
  ref.listen(nowProvider, (_, _) => run());
});
