import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/features/budgets/budgets_screen.dart';
import 'package:flutter_finance_tracker/features/budgets/widgets/budget_form_sheet.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_form_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_form_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  Widget buildApp({EdgeInsets viewInsets = EdgeInsets.zero}) {
    return ProviderScope(
      overrides: buildMockAppOverrides(refDate),
      child: viewInsets == EdgeInsets.zero
          ? const FinanceTrackerApp()
          : MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 740),
                viewInsets: viewInsets,
              ),
              child: const FinanceTrackerApp(),
            ),
    );
  }

  Future<void> setViewport(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  for (final size in [const Size(390, 844), const Size(360, 740)]) {
    testWidgets(
      'All main screens and HomeEditScreen render cleanly at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        await setViewport(tester, size);
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        // Home screen
        expect(find.text('Ana Sayfa'), findsWidgets);
        expect(tester.takeException(), isNull);

        // HomeEditScreen
        await tester.tap(find.byTooltip('Ana Sayfayı Düzenle'));
        await tester.pumpAndSettle();
        expect(find.text('Aktif Bölümler'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // Transactions
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('İşlemler'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Nominal'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Subscriptions
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Abonelikler'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('AYLIK SABİT MALİYET'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Budgets
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Bütçeler'),
          ),
        );
        await tester.pumpAndSettle();
        final budgetsScrollable = find.descendant(
          of: find.byType(BudgetsScreen),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('Yeni Bütçe Ekle'),
          200,
          scrollable: budgetsScrollable.first,
        );
        expect(find.text('Yeni Bütçe Ekle'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('QuickAddSheet and all 3 form sheets render without overflow', (
    tester,
  ) async {
    await setViewport(tester, const Size(360, 740));
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Open QuickAddSheet -> Harcama Ekle
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Hızlı Ekle'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Harcama Ekle'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseFormSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.byType(ExpenseFormSheet))).pop();
    await tester.pumpAndSettle();

    // Open QuickAddSheet -> Abonelik Ekle
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Abonelik Ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abonelik Ekle'));
    await tester.pumpAndSettle();
    expect(find.byType(SubscriptionFormSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.byType(SubscriptionFormSheet))).pop();
    await tester.pumpAndSettle();

    // Open QuickAddSheet -> Bütçe Ekle
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    // The wide test font makes the sheet scroll on this small screen.
    await tester.ensureVisible(find.text('Bütçe Ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bütçe Ekle'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetFormSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Form sheets handle open keyboard viewInsets without overflow', (
    tester,
  ) async {
    await setViewport(tester, const Size(360, 740));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    for (final option in [
      'Harcama Ekle',
      'Gelir Ekle',
      'Abonelik Ekle',
      'Bütçe Ekle',
    ]) {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(option));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(Scaffold).first)).pop();
      await tester.pumpAndSettle();
    }
  });
}
