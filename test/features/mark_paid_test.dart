import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/home/widgets/home_upcoming_subs_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_overrides.dart';

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() => initializeDateFormatting('tr_TR'));

  Subscription sub(String id, DateTime renewal, [BillingCycle? cycle]) =>
      Subscription(
        id: id,
        name: id,
        price: 100,
        renewalDate: renewal,
        billingCycle: cycle ?? BillingCycle.monthly,
        createdAt: refDate,
        updatedAt: refDate,
      );

  /// Opens the app and taps "Ödendi" twice, [pause] apart.
  Future<Map<String, DateTime>> tapTwice(
    WidgetTester tester,
    List<Subscription> subscriptions, {
    required bool onHome,
    required Duration pause,
  }) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var time = refDate;
    final repo = InMemorySubscriptionRepository(
      initialSubscriptions: subscriptions,
      clock: () => refDate,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMockAppOverrides(
          refDate,
          clock: () => time,
          subscriptionRepository: repo,
        ),
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    var button = find.descendant(
      of: find.byType(HomeUpcomingSubsCard),
      matching: find.text('Ödendi'),
    );
    if (!onHome) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Abonelikler'),
        ),
      );
      await tester.pumpAndSettle();
      button = find.text('Ödendi');
    }
    await tester.ensureVisible(button.first);
    await tester.pumpAndSettle();
    final finger = tester.getCenter(button.first);
    await tester.tapAt(finger);
    // The card already shows the new date by the time of the second tap.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    time = time.add(pause);
    await tester.tapAt(finger);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return {
      for (final item in await repo.getSubscriptions())
        item.id: item.renewalDate,
    };
  }

  for (final onHome in [true, false]) {
    group('"Ödendi" on the ${onHome ? 'home' : 'subscriptions'} screen', () {
      const doubleTap = Duration(milliseconds: 200);

      testWidgets('tapped twice at once pays one period', (tester) async {
        final after = await tapTwice(
          tester,
          [sub('Haftalık', DateTime(2026, 12, 21), BillingCycle.weekly)],
          onHome: onHome,
          pause: doubleTap,
        );
        expect(after, {'Haftalık': DateTime(2026, 12, 28)});

      });

      testWidgets('does not pay the one that moves up instead', (tester) async {
        final after = await tapTwice(
          tester,
          [
            sub('Birinci', DateTime(2026, 12, 22)),
            sub('İkinci', DateTime(2026, 12, 23)),
          ],
          onHome: onHome,
          pause: doubleTap,
        );
        expect(after, {
          'Birinci': DateTime(2027, 1, 22),
          'İkinci': DateTime(2026, 12, 23),
        });
      });
    });
  }

  testWidgets('two late periods can be paid one after the other', (
    tester,
  ) async {
    final after = await tapTwice(
      tester,
      [sub('Gecikmiş', DateTime(2026, 10, 22))],
      onHome: false,
      pause: const Duration(seconds: 2),
    );
    expect(after, {'Gecikmiş': DateTime(2026, 12, 22)});
  });
}
