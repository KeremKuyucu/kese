import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/router/app_router.dart';
import 'package:flutter_finance_tracker/core/utils/bank_name_cleaner.dart';
import 'package:flutter_finance_tracker/core/utils/category_guesser.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/features/incomes/widgets/income_form_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/expense_labels.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/merchant_memory.dart';
import 'package:flutter_finance_tracker/features/transactions/transactions_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_form_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

final _now = DateTime(2026, 12, 26);

/// A record as the statement import saves it.
Expense _expense(String id, String bankText, String category) => Expense(
  id: id,
  date: DateTime(2026, 12, 20),
  description: cleanBankName(bankText),
  bankDescription: bankText,
  amount: 100,
  category: category,
  subcategory: guessGroup(category, bankText),
  createdAt: _now,
  updatedAt: _now,
);

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('bank codes, cities and payment companies are removed', () {
    const names = {
      '9919-F059-A101-STADYUM- BILECIK 1517': 'A101',
      'BIM A.S./9568/R381/ERTU BILECIK 1517': 'BİM',
      'SOK BILECIK STADYUM BILECIK 1647': 'ŞOK',
      '5M KORUPARK AVM BURSA BURSA 1647': 'Migros',
      'BEYAZ FIRIN BILECIK 1517': 'Beyaz Fırın',
      'ORNEK PETEK GIDA LTD. STIBILECIK 1517': 'Ornek Petek Gıda',
      'IYZICO/ORNEKDEPO.COM ISTANBUL 4016': 'Ornekdepo',
      'ORNEK UNI BILECI BILECIK 1517': 'Ornek Üni',
      'MJET ORNEK TERMINAL BILECIK 1517': 'Migros',
      'TURK.NET ISTANBUL 1647': 'TurkNet',
      'Play Store-Google Clash of Clans': 'Clash of Clans',
      'YouTube-Google YouTube': 'YouTube',
      'Google One-Google One': 'Google One',
    };
    expect({for (final raw in names.keys) raw: cleanBankName(raw)}, names);
  });

  test('the group is shown, else the main category', () {
    final cafe = _expense('1', 'BOSS CAFE BILECIK 1647', 'Yeme-İçme');
    expect(cafe.groupLabel, 'Kafe');
    expect(cafe.copyWith(clearSubcategory: true).groupLabel, 'Yeme-İçme');
    // The web panel changes the category but knows nothing of groups.
    expect(cafe.copyWith(category: 'Market').groupLabel, 'Pazar / Market');
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    List<Expense> expenses,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: buildMockAppOverrides(_now));
    addTearDown(container.dispose);
    final repo = container.read(expenseRepositoryProvider);
    for (final old in await repo.getExpenses()) {
      await repo.softDeleteExpense(old.id);
    }
    for (final expense in expenses) {
      await repo.addExpense(expense);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('the main category can be narrowed to one group', (tester) async {
    final container = await pump(tester, [
      _expense('1', 'BOSS CAFE BILECIK 1647', 'Yeme-İçme'),
      _expense('2', 'BEYAZ FIRIN BILECIK 1517', 'Yeme-İçme'),
      _expense('3', 'BIM A.S./9568 BILECIK 1517', 'Market'),
    ]);
    final filter = container.read(transactionsFilterProvider.notifier);
    List<String> shown() => [
      for (final item
          in container.read(transactionsViewDataProvider).value!.items)
        item.expense.description,
    ];

    filter.setCategory('Market');
    expect(shown(), ['BİM']);
    filter.setCategory('Yeme-İçme');
    expect(shown(), hasLength(2));
    GoRouter.of(
      tester.element(find.byType(Scaffold).last),
    ).go(AppRoutes.transactions);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Kafe').hitTestable());
    await tester.pumpAndSettle();
    expect(shown(), ['Boss Cafe']);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tümü').hitTestable());
    await tester.pumpAndSettle();
    expect(shown(), hasLength(2));
    filter.setGroup('Kafe');
    filter.setCategory('Market');
    expect(shown(), ['BİM'], reason: 'a new category clears the group');
  });

  testWidgets('tapping the top category lists what each one cost', (
    tester,
  ) async {
    await pump(tester, [
      _expense('1', 'BOSS CAFE BILECIK 1647', 'Yeme-İçme'),
      _expense('2', 'BEYAZ FIRIN BILECIK 1517', 'Yeme-İçme'),
      _expense('3', 'BIM A.S./9568 BILECIK 1517', 'Market'),
    ]);
    GoRouter.of(
      tester.element(find.byType(Scaffold).last),
    ).go(AppRoutes.transactions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('En Çok Harcanan').hitTestable());
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    Finder inSheet(String text) =>
        find.descendant(of: sheet, matching: find.text(text));
    for (final text in [
      'Aralık 2026',
      'Yeme-İçme',
      '%67',
      '₺200,00',
      'Pazar / Market',
      '%33',
      '₺100,00',
      'Toplam',
      '₺300,00',
    ]) {
      expect(inSheet(text), findsOneWidget, reason: text);
    }

    // A category opens into its own expenses and closes again.
    await tester.tap(inSheet('Yeme-İçme'));
    await tester.pumpAndSettle();
    expect(inSheet('Boss Cafe'), findsOneWidget);
    expect(inSheet('Beyaz Fırın'), findsOneWidget);
    expect(inSheet('BİM'), findsNothing);
    await tester.tap(inSheet('Yeme-İçme'));
    await tester.pumpAndSettle();
    expect(inSheet('Boss Cafe'), findsNothing);
  });

  testWidgets('renaming a record keeps the bank text and offers the rest', (
    tester,
  ) async {
    final container = await pump(tester, [
      _expense('1', 'ORNEK PETROL ANKARA 1517', 'Yeme-İçme'),
      _expense('2', 'ORNEK PETROL ANKARA 1647', 'Ulaşım'),
      _expense('3', 'BASKA YER ANKARA 1647', 'Diğer'),
    ]);
    final repo = container.read(expenseRepositoryProvider);
    final target = (await repo.getExpenseById('1'))!;
    showExpenseFormSheet(
      tester.element(find.byType(Scaffold).last),
      initialExpense: target,
    );
    await tester.pumpAndSettle();

    final name = find.widgetWithText(TextFormField, 'Ornek Petrol');
    expect(name, findsOneWidget);
    await tester.enterText(name, 'Burger King');
    await tester.pumpAndSettle();
    final save = find.text('Değişiklikleri Kaydet');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final renamed = (await repo.getExpenseById('1'))!;
    expect(renamed.description, 'Burger King');
    expect(renamed.bankDescription, 'ORNEK PETROL ANKARA 1517');
    expect((await repo.getExpenseById('2'))!.description, 'Ornek Petrol');

    expect(find.text('Aynı yerden 1 kayıt daha var.'), findsOneWidget);
    await tester.tap(find.text('Hepsini Değiştir'));
    await tester.pumpAndSettle();
    final other = (await repo.getExpenseById('2'))!;
    expect(other.description, 'Burger King');
    expect(other.category, 'Yeme-İçme');
    expect(other.bankDescription, 'ORNEK PETROL ANKARA 1647');
    expect((await repo.getExpenseById('3'))!.description, 'Baska Yer');
    expect(tester.takeException(), isNull);
  });

  testWidgets('renaming an income keeps the bank text', (tester) async {
    final container = await pump(tester, const []);
    final repo = container.read(incomeRepositoryProvider);
    final income = Income(
      id: 'inc',
      date: DateTime(2026, 12, 20),
      description: 'ALİ ÖRNEK',
      bankDescription: 'ALİ ÖRNEK',
      amount: 900,
      category: 'Burs',
      createdAt: _now,
      updatedAt: _now,
    );
    await repo.saveIncome(income);
    showIncomeFormSheet(
      tester.element(find.byType(Scaffold).last),
      initialIncome: income,
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'ALİ ÖRNEK'),
      'Ali',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final save = find.text('Değişiklikleri Kaydet');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final incomes = await repo.getIncomes();
    final saved = incomes.singleWhere((i) => i.id == 'inc');
    expect((saved.description, saved.bankDescription), ('Ali', 'ALİ ÖRNEK'));
    final memory = MerchantMemory(incomes: incomes);
    expect(memory.recall('ALİ ÖRNEK', isIncome: true)?.name, 'Ali');
  });
}
