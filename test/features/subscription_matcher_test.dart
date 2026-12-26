import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/subscriptions/subscription_link_providers.dart';
import 'package:flutter_finance_tracker/features/subscriptions/subscription_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/in_memory_repositories.dart';

void main() {
  final stamp = DateTime(2026, 12, 1);

  Subscription sub(
    String name,
    double price,
    DateTime renewal, {
    BillingCycle cycle = BillingCycle.monthly,
    SubscriptionStatus status = SubscriptionStatus.active,
    String currency = 'TRY',
  }) {
    return Subscription(
      id: name,
      name: name,
      price: price,
      currency: currency,
      billingCycle: cycle,
      renewalDate: renewal,
      status: status,
      createdAt: stamp,
      updatedAt: stamp,
    );
  }

  Expense charge(String id, String description, double amount, DateTime date) {
    return Expense(
      id: id,
      date: date,
      description: description,
      amount: amount,
      category: 'Abonelik',
      createdAt: stamp,
      updatedAt: stamp,
    );
  }

  final subscriptions = [
    sub(
      'Proton Pass Plus',
      1366,
      DateTime(2027, 12, 18),
      cycle: BillingCycle.yearly,
    ),
    sub('Google Ai Pro', 165, DateTime(2027, 1, 20)),
    sub(
      '.dev Domain',
      627,
      DateTime(2027, 12, 18),
      cycle: BillingCycle.yearly,
    ),
    sub('Spotify', 30, DateTime(2027, 1, 22)),
    sub('Claude', 805, DateTime(2027, 1, 26)),
  ];
  final matcher = SubscriptionMatcher(subscriptions: subscriptions);

  String? match(String description, double amount, int day) => matcher
      .match(
        description: description,
        amount: amount,
        date: DateTime(2026, 12, day),
      )
      ?.name;

  test('recognizes subscription charges as written on card statements', () {
    expect(match('Claude-Google Claude by Anth', 999.99, 25), 'Claude');
    expect(match('Spotify-Spotify P0AB12CD3E', 60, 22), 'Spotify');
    expect(match('IYZICO /SPOTIFY.COM ISTANBUL 0000', 60, 22), 'Spotify');
    expect(match('Google One-Google One', 219.99, 19), 'Google Ai Pro');
    expect(match('Proton Pass', 1362.80, 18), 'Proton Pass Plus');
  });

  test('leaves unrelated or implausible charges alone', () {
    expect(match('Google Clash of Clans', 165, 20), isNull);
    expect(match('Google YouTube', 165, 20), isNull);
    expect(match('BIM A.S.', 30, 22), isNull);
    expect(match('Bakkal', 30, 22), isNull);
    expect(match('Proton Pass', 0.90, 18), isNull);
    // Right name, but neither the amount nor the date fits.
    expect(match('Spotify', 60, 8), isNull);
  });

  test('skips installments and cancelled subscriptions', () {
    expect(
      matcher.match(
        description: 'Spotify',
        amount: 30,
        date: DateTime(2026, 12, 22),
        installment: '1/3',
      ),
      isNull,
    );
    final cancelled = SubscriptionMatcher(
      subscriptions: [
        sub(
          'Spotify',
          30,
          DateTime(2027, 1, 22),
          status: SubscriptionStatus.cancelled,
        ),
      ],
    );
    expect(
      cancelled.match(
        description: 'Spotify',
        amount: 30,
        date: DateTime(2026, 12, 22),
      ),
      isNull,
    );
  });

  test('foreign currency subscriptions need a nearby billing date', () {
    final foreign = SubscriptionMatcher(
      subscriptions: [
        sub('Netflix', 9.99, DateTime(2027, 1, 10), currency: 'USD'),
      ],
    );
    Subscription? on(int day) => foreign.match(
      description: 'NETFLIX.COM',
      amount: 430,
      date: DateTime(2026, 12, day),
    );
    expect(on(11)?.name, 'Netflix');
    expect(on(25), isNull);
  });

  test('learns statement names from charges the user linked', () {
    final description = 'Cloudflare-CLOUDFLARE';
    final date = DateTime(2027, 12, 18);
    expect(
      matcher.match(description: description, amount: 640, date: date),
      isNull,
    );
    final taught = SubscriptionMatcher(
      subscriptions: subscriptions,
      expenses: [
        charge(
          'cf',
          description,
          441.90,
          DateTime(2026, 12, 18),
        ).copyWith(subscriptionId: '.dev Domain'),
      ],
    );
    expect(
      taught
          .match(description: description, amount: 640, date: date)
          ?.name,
      '.dev Domain',
    );
  });

  test('a charge moves the renewal date once, not twice', () {
    final due = sub('Spotify', 30, DateTime(2026, 12, 22));
    final next = SubscriptionMatcher.renewalAfterCharge(
      due,
      DateTime(2026, 12, 21),
    );
    expect(next, DateTime(2027, 1, 22));
    expect(
      SubscriptionMatcher.renewalAfterCharge(
        due.copyWith(renewalDate: next),
        DateTime(2026, 12, 21),
      ),
      next,
    );
  });

  test('linking keeps the price the user entered', () async {
    final due = sub('Spotify', 30, DateTime(2026, 12, 22));
    final expense = charge('e1', 'Spotify', 60, DateTime(2026, 12, 22));
    final expenses = InMemoryExpenseRepository(initialExpenses: [expense]);
    final subs = InMemorySubscriptionRepository(initialSubscriptions: [due]);
    addTearDown(expenses.dispose);
    addTearDown(subs.dispose);

    final linker = SubscriptionLinker(expenses: expenses, subscriptions: subs);
    await linker.link([
      SubscriptionLinkSuggestion(expense: expense, subscription: due),
    ]);
    await linker.settle({'Spotify'});

    expect((await expenses.getExpenses()).single.subscriptionId, 'Spotify');
    final updated = await subs.getSubscriptionById('Spotify');
    expect(updated?.renewalDate, DateTime(2027, 1, 22));
    expect(updated?.price, 30);
  });
}
