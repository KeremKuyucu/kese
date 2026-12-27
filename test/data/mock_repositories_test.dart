import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_fixtures.dart';

void main() {
  final refDate = DateTime(2026, 12, 21, 10, 0);

  group('Domain models JSON round-trip', () {
    test('Expense serializes with exact PostgreSQL snake_case keys', () {
      final original = Expense(
        id: 'abc-123',
        date: DateTime(2026, 12, 20),
        description: 'Migros',
        amount: 450.50,
        currency: 'TRY',
        category: 'Market',
        installment: '2/6',
        createdAt: DateTime.utc(2026, 12, 20, 12),
        updatedAt: DateTime.utc(2026, 12, 20, 12),
      );
      final json = original.toJson();
      expect(json['date'], '2026-12-20');
      expect(json['installment'], '2/6');
      expect(json['is_synced'], false);
      expect(json['deleted_at'], isNull);

      final decoded = Expense.fromJson(json);
      expect(decoded, original);
    });

    test('Subscription serializes with exact PostgreSQL snake_case keys', () {
      final original = Subscription(
        id: 'sub-1',
        name: 'Spotify',
        category: 'Medya & Eğlence',
        price: 59.99,
        currency: 'TRY',
        billingCycle: BillingCycle.monthly,
        renewalDate: DateTime(2026, 12, 22),
        status: SubscriptionStatus.active,
        paymentMethod: 'Papara',
        autoRenew: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      final json = original.toJson();
      expect(json['billing_cycle'], 'monthly');
      expect(json['renewal_date'], '2026-12-22');
      expect(json['payment_method'], 'Papara');
      expect(json['auto_renew'], true);

      final decoded = Subscription.fromJson(json);
      expect(decoded, original);
    });

    test('Budget matches categories, period ranges, and CHECK invariants', () {
      final utcNow = DateTime.utc(2026, 12, 21, 10, 0);
      final includeBudget = Budget(
        id: 'b-1',
        name: 'Gıda',
        budgetType: BudgetType.expense,
        amountLimit: 5000,
        currency: 'TRY',
        periodType: BudgetPeriodType.monthly,
        startDate: DateTime(2026, 12, 1),
        categoryFilterMode: CategoryFilterMode.include,
        categories: const ['Yeme-İçme', 'Market'],
        createdAt: utcNow,
        updatedAt: utcNow,
      );
      expect(includeBudget.matchesCategory('Yeme-İçme'), isTrue);
      expect(includeBudget.matchesCategory('Teknoloji'), isFalse);

      final (start, end) = includeBudget.currentPeriodRange(
        DateTime(2026, 12, 21),
      );
      expect(start, DateTime(2026, 12, 1));
      expect(end, DateTime(2026, 12, 31));

      final remoteJson = includeBudget.toRemoteJson();
      expect(remoteJson['budget_type'], 'expense');
      expect(remoteJson['amount_limit'], 5000.0);
      expect(remoteJson['period_type'], 'monthly');
      expect(remoteJson['category_filter_mode'], 'include');
      expect(remoteJson['categories'], ['Yeme-İçme', 'Market']);
      expect(remoteJson.containsKey('is_synced'), isFalse);
      expect(Budget.fromJson(remoteJson), includeBudget);

      final excludeBudget = Budget(
        id: 'b-2',
        name: 'Haftalık Limit',
        budgetType: BudgetType.expense,
        amountLimit: 2000,
        periodType: BudgetPeriodType.weekly,
        startDate: DateTime(2026, 12, 14),
        categoryFilterMode: CategoryFilterMode.exclude,
        categories: const ['Fatura'],
        createdAt: refDate,
        updatedAt: refDate,
      );
      expect(excludeBudget.matchesCategory('Fatura'), isFalse);
      expect(excludeBudget.matchesCategory('Yeme-İçme'), isTrue);
      final (wStart, wEnd) = excludeBudget.currentPeriodRange(
        DateTime(2026, 12, 21),
      );
      expect(wStart, DateTime(2026, 12, 21));
      expect(wEnd, DateTime(2026, 12, 27));

      final invalidAllWithCats = Budget(
        id: 'b-3',
        name: 'Tüm',
        amountLimit: 1000,
        periodType: BudgetPeriodType.custom,
        startDate: DateTime(2026, 12, 10),
        endDate: DateTime(2026, 12, 5), // before startDate -> clamped
        categoryFilterMode: CategoryFilterMode.all,
        categories: const ['ShouldBeCleared'],
        createdAt: refDate,
        updatedAt: refDate,
      );
      final safeJson = invalidAllWithCats.toRemoteJson();
      expect(safeJson['category_filter_mode'], 'all');
      expect(safeJson['categories'], isEmpty);
      expect(safeJson['end_date'], '2026-12-10');
    });
  });

  group('Subscription date and equivalent math', () {
    test('clamps month-end and leap-day renewal dates accurately', () {
      final jan31 = Subscription(
        id: 's1',
        name: 'Aylık',
        price: 100,
        billingCycle: BillingCycle.monthly,
        renewalDate: DateTime(2026, 1, 31),
        createdAt: refDate,
        updatedAt: refDate,
      );
      expect(jan31.nextRenewalDate(), DateTime(2026, 2, 28));

      final leap = Subscription(
        id: 's2',
        name: 'Yıllık',
        price: 1200,
        billingCycle: BillingCycle.yearly,
        renewalDate: DateTime(2024, 2, 29),
        createdAt: refDate,
        updatedAt: refDate,
      );
      expect(leap.nextRenewalDate(), DateTime(2025, 2, 28));

      final weekly = Subscription(
        id: 's3',
        name: 'Haftalık',
        price: 50,
        billingCycle: BillingCycle.weekly,
        renewalDate: DateTime(2026, 12, 21),
        createdAt: refDate,
        updatedAt: refDate,
      );
      expect(weekly.nextRenewalDate(), DateTime(2026, 12, 28));
    });

    test('a renewal moved to a shorter month keeps its day', () {
      final jan31 = Subscription(
        id: 's1',
        name: 'Aylık',
        renewalDate: DateTime(2026, 1, 31),
        createdAt: refDate,
        updatedAt: refDate,
      );
      final feb = jan31.renewingOn(jan31.nextRenewalDate());
      expect((feb.renewalDate, feb.billingDay), (DateTime(2026, 2, 28), 31));
      expect(Subscription.fromJson(feb.toJson()).billingDay, 31);
      expect(feb.copyWith(price: 5).nextRenewalDate(), DateTime(2026, 3, 31));
      final mar = feb.renewingOn(feb.nextRenewalDate());
      expect((mar.renewalDate, mar.renewalDay), (DateTime(2026, 3, 31), null));
      // Counting ahead, as reminders do.
      expect(
        jan31.nextRenewalDate(fromDate: DateTime(2026, 2, 28)),
        DateTime(2026, 3, 31),
      );

      // A date picked by the user wins, also when an app that does not know
      // the day changed it.
      final picked = feb.copyWith(renewalDate: DateTime(2026, 4, 30));
      expect(picked.nextRenewalDate(), DateTime(2026, 5, 30));
      final moved = mar.copyWith(
        renewalDate: DateTime(2026, 3, 28),
        renewalDay: 31,
      );
      expect(moved.nextRenewalDate(), DateTime(2026, 4, 28));

      final leap = jan31.copyWith(
        billingCycle: BillingCycle.yearly,
        renewalDate: DateTime(2027, 2, 28),
        renewalDay: 29,
      );
      expect(leap.nextRenewalDate(), DateTime(2028, 2, 29));
    });

    test('budget periods starting on the 31st stay at the month end', () {
      final budget = Budget(
        id: 'b',
        name: 'Aylık',
        amountLimit: 1000,
        startDate: DateTime(2026, 1, 31),
        createdAt: refDate,
        updatedAt: refDate,
      );
      expect(budget.currentPeriodRange(DateTime(2026, 2, 10)), (
        DateTime(2026, 1, 31),
        DateTime(2026, 2, 27),
      ));
      expect(budget.currentPeriodRange(DateTime(2026, 3, 30)), (
        DateTime(2026, 2, 28),
        DateTime(2026, 3, 30),
      ));
      expect(budget.currentPeriodRange(DateTime(2026, 4, 5)), (
        DateTime(2026, 3, 31),
        DateTime(2026, 4, 29),
      ));
    });

    test('computes unrounded raw monthly and yearly equivalents', () {
      final yearly = Subscription(
        id: 'y1',
        name: 'Proton',
        price: 1366,
        billingCycle: BillingCycle.yearly,
        renewalDate: refDate,
        createdAt: refDate,
        updatedAt: refDate,
      );
      expect(yearly.rawMonthlyEquivalent * 12, closeTo(1366.0, 0.0001));
      expect(yearly.rawYearlyEquivalent, 1366.0);
    });
  });

  group('In-memory repositories reactivity and soft deletes', () {
    test('InMemoryExpenseRepository filters soft-deleted and emits updates', () async {
      final repo = InMemoryExpenseRepository(
        initialExpenses: TestFixtures.expenses(refDate),
        clock: () => refDate,
      );
      addTearDown(repo.dispose);

      final initial = await repo.watchExpenses().first;
      expect(
        initial.any((e) => e.description == 'Silinmiş Test Harcaması'),
        isFalse,
      );

      final futureEmission = repo.watchExpenses().skip(1).first;
      final added = Expense(
        id: 'new-exp-1',
        date: refDate,
        description: 'Yeni Kahve',
        amount: 145.0,
        category: 'Yeme-İçme',
        createdAt: refDate,
        updatedAt: refDate,
      );
      await repo.addExpense(added);

      final updated = await futureEmission;
      expect(updated.any((e) => e.id == 'new-exp-1'), isTrue);

      await repo.softDeleteExpense('new-exp-1');
      final afterDelete = await repo.getExpenses();
      expect(afterDelete.any((e) => e.id == 'new-exp-1'), isFalse);
    });

    test('InMemorySubscriptionRepository handles markAsPaid and reactivate', () async {
      final repo = InMemorySubscriptionRepository(
        initialSubscriptions: TestFixtures.subscriptions(refDate),
        clock: () => refDate,
      );
      addTearDown(repo.dispose);

      final initial = await repo.getSubscriptions();
      expect(
        initial.any((s) => s.name == 'Silinmiş Test Aboneliği'),
        isFalse,
      );

      // Spotify is monthly, renewing 2026-12-22
      const spotifyId = '22222222-2222-4222-8222-000000000001';
      await repo.markAsPaid(spotifyId);
      final spotifyAfter = await repo.getSubscriptionById(spotifyId);
      expect(spotifyAfter?.renewalDate, DateTime(2027, 1, 22));

      // Amazon Prime is cancelled
      const amazonId = '22222222-2222-4222-8222-000000000002';
      await repo.reactivateSubscription(amazonId);
      final amazonAfter = await repo.getSubscriptionById(amazonId);
      expect(amazonAfter?.status, SubscriptionStatus.active);
      expect(amazonAfter?.autoRenew, isTrue);
    });

    test('InMemoryBudgetRepository handles add, update, and softDelete', () async {
      final repo = InMemoryBudgetRepository(
        initialBudgets: TestFixtures.budgets(refDate),
        clock: () => refDate,
      );
      addTearDown(repo.dispose);

      final added = Budget(
        id: 'budget-new',
        name: 'Tatil Fonu',
        budgetType: BudgetType.savings,
        amountLimit: 15000,
        startDate: DateTime(2026, 12, 1),
        createdAt: refDate,
        updatedAt: refDate,
      );
      await repo.addBudget(added);
      expect((await repo.getBudgets()).any((b) => b.id == 'budget-new'), isTrue);

      await repo.updateBudget(added.copyWith(amountLimit: 20000));
      final updated = (await repo.getBudgets()).firstWhere(
        (b) => b.id == 'budget-new',
      );
      expect(updated.amountLimit, 20000);

      await repo.softDeleteBudget('budget-new');
      expect((await repo.getBudgets()).any((b) => b.id == 'budget-new'), isFalse);
    });
  });
}
