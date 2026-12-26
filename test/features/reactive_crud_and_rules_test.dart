import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/utils/cpi_calculator.dart';
import 'package:flutter_finance_tracker/core/utils/formatters.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/budgets/budgets_screen.dart';
import 'package:flutter_finance_tracker/features/subscriptions/subscriptions_screen.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_card.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_form_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_fixtures.dart';
import '../helpers/test_overrides.dart';

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: buildMockAppOverrides(refDate),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('Reactive expense add updates Transactions list and total', (
    tester,
  ) async {
    final container = await pumpApp(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('İşlemler'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Test Kırtasiye'), findsNothing);

    await container
        .read(expenseRepositoryProvider)
        .addExpense(
          Expense(
            id: 'reactive-exp-1',
            date: refDate,
            description: 'Test Kırtasiye',
            amount: 250.0,
            category: 'Eğitim',
            createdAt: refDate,
            updatedAt: refDate,
          ),
        );
    await tester.pumpAndSettle();

    expect(find.text('Test Kırtasiye'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Nominal / Reel (TÜFE) toggle converts past month expense correctly',
    (tester) async {
      await pumpApp(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('İşlemler'),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to previous month (Kasım)
      await tester.tap(find.text('Kasım'));
      await tester.pumpAndSettle();

      expect(find.text('Kadıköy Restoran Akşam Yemeği'), findsOneWidget);
      expect(find.text('₺1.350,00'), findsWidgets);

      final calc = CpiCalculator(TestFixtures.cpiIndices(refDate));
      final expectedReal = calc.toRealAmount(
        nominalAmount: 1350.00,
        expenseDate: DateTime(2026, 11, 21),
      );
      final expectedFormatted = AppFormatters.currency(expectedReal);

      // Toggle Nominal -> Reel (TÜFE)
      await tester.tap(find.text('Nominal'));
      await tester.pumpAndSettle();

      expect(find.text('Reel (TÜFE)'), findsOneWidget);
      expect(find.text(expectedFormatted), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Subscription rules: cancelled reactivate, markAsPaid advance, reactive add',
    (tester) async {
      final container = await pumpApp(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Abonelikler'),
        ),
      );
      await tester.pumpAndSettle();

      final subsScrollable = find
          .descendant(
            of: find.byType(SubscriptionsScreen),
            matching: find.byType(Scrollable),
          )
          .first;

      // Spotify is monthly renewing 22 Aralık 2026 -> Ödendi advances to 22 Ocak 2027
      await tester.scrollUntilVisible(
        find.text('Spotify'),
        200,
        scrollable: subsScrollable,
      );
      await tester.pumpAndSettle();
      final spotifyCard = find.ancestor(
        of: find.text('Spotify'),
        matching: find.byType(SubscriptionCard),
      );
      expect(
        find.descendant(of: spotifyCard, matching: find.text('22 Aralık 2026')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.descendant(of: spotifyCard, matching: find.text('Ödendi')),
      );
      await tester.tap(
        find.descendant(of: spotifyCard, matching: find.text('Ödendi')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: spotifyCard, matching: find.text('22 Ocak 2027')),
        findsOneWidget,
      );

      // Amazon Prime is cancelled -> must show Yeniden Aktifleştir, not Ödendi
      await tester.scrollUntilVisible(
        find.text('Amazon Prime'),
        200,
        scrollable: subsScrollable,
      );
      await tester.pumpAndSettle();
      final amazonCard = find.ancestor(
        of: find.text('Amazon Prime'),
        matching: find.byType(SubscriptionCard),
      );
      expect(
        find.descendant(
          of: amazonCard,
          matching: find.text('Yeniden Aktifleştir'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: amazonCard, matching: find.text('Ödendi')),
        findsNothing,
      );

      // Reactivate Amazon Prime
      await tester.ensureVisible(
        find.descendant(
          of: amazonCard,
          matching: find.text('Yeniden Aktifleştir'),
        ),
      );
      await tester.tap(
        find.descendant(
          of: amazonCard,
          matching: find.text('Yeniden Aktifleştir'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: amazonCard, matching: find.text('Ödendi')),
        findsOneWidget,
      );

      // Reactive add updates list and count
      await container
          .read(subscriptionRepositoryProvider)
          .addSubscription(
            Subscription(
              id: 'reactive-sub-1',
              name: 'GitHub Copilot',
              category: 'Yapay Zeka (AI)',
              price: 350.0,
              billingCycle: BillingCycle.monthly,
              renewalDate: refDate.add(const Duration(days: 10)),
              status: SubscriptionStatus.active,
              createdAt: refDate,
              updatedAt: refDate,
            ),
          );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('5 / 6'),
        -250,
        scrollable: subsScrollable,
      );
      expect(find.text('5 / 6'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('GitHub Copilot'),
        250,
        scrollable: subsScrollable,
      );
      expect(find.text('GitHub Copilot'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Reactive budget add via BudgetFormSheet updates Budgets screen', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Bütçeler'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Yeni Bütçe Ekle'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'İsim'),
      'Tatiller',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, '0'),
      '12000',
    );

    final saveBtn = find.text('Bütçeyi Kaydet');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('/ ₺12.000,00'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(BudgetsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Tatiller'), findsOneWidget);
    expect(find.text('/ ₺12.000,00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeEditScreen hides a section and HomeScreen reflects it', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('Son 30 Gün Kümülatif Harcama'), findsOneWidget);

    await tester.tap(find.byTooltip('Ana Sayfayı Düzenle'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Çizgi Grafiği bölümünü gizle'));
    await tester.pumpAndSettle();
    expect(find.text('Gizli Bölümler'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('Son 30 Gün Kümülatif Harcama'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Transactions uses short sort chip, has no inline delete button, and deletes via ExpenseFormSheet',
    (tester) async {
      await pumpApp(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('İşlemler'),
        ),
      );
      await tester.pumpAndSettle();

      // Sort chip uses short label
      expect(find.text('Yeni → Eski'), findsOneWidget);
      expect(find.text('Tarih: Yeni → Eski'), findsNothing);

      // No inline delete button inside ExpenseTile rows
      expect(
        find.descendant(
          of: find.byType(ExpenseTile),
          matching: find.byIcon(Icons.delete_outline_rounded),
        ),
        findsNothing,
      );

      // Tapping first tile opens edit sheet with destructive delete button
      final firstTile = find.byType(ExpenseTile).first;
      final firstTitleText = tester
          .widget<Text>(
            find
                .descendant(of: firstTile, matching: find.byType(Text))
                .first,
          )
          .data!;

      await tester.tap(firstTile);
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseFormSheet), findsOneWidget);
      final deleteBtn = find.text('Harcamayı Sil');
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseFormSheet), findsNothing);
      expect(find.text(firstTitleText), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BudgetsScreen hides top-right edit icon when there are no budgets',
    (tester) async {
      final container = await pumpApp(tester);
      final repo = container.read(budgetRepositoryProvider);
      final existing = await repo.getBudgets();
      for (final budget in existing) {
        await repo.softDeleteBudget(budget.id);
      }
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Bütçeler'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.text('Yeni Bütçe Ekle'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Transactions undo restores deleted expense and sheets have close buttons',
    (tester) async {
      await pumpApp(tester);

      // QuickAddSheet close button dismisses cleanly
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Hızlı Ekle'), findsOneWidget);
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();
      expect(find.text('Hızlı Ekle'), findsNothing);

      // Open Transactions
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('İşlemler'),
        ),
      );
      await tester.pumpAndSettle();

      final firstTile = find.byType(ExpenseTile).first;
      final firstTitleText = tester
          .widget<Text>(
            find
                .descendant(of: firstTile, matching: find.byType(Text))
                .first,
          )
          .data!;

      // Delete via ExpenseFormSheet -> Undo restores it
      await tester.tap(firstTile);
      await tester.pumpAndSettle();
      final deleteBtn = find.text('Harcamayı Sil');
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text(firstTitleText), findsNothing);
      expect(find.text('Geri Al'), findsOneWidget);

      await tester.tap(find.text('Geri Al'));
      await tester.pumpAndSettle();

      expect(find.text(firstTitleText), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Also verify ExpenseFormSheet close button dismisses cleanly
      await tester.tap(find.byType(ExpenseTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseFormSheet), findsNothing);
    },
  );
}
