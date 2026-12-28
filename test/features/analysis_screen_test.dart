import 'package:flutter_finance_tracker/core/theme/app_theme.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/features/analysis/analysis_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_overrides.dart';

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() => initializeDateFormatting('tr_TR'));

  testWidgets('a group is never more than its whole category', (tester) async {
    Expense expense(String name, double amount, String group, DateTime date) =>
        Expense(
          id: name,
          date: date,
          description: name,
          amount: amount,
          category: 'Yeme-İçme',
          subcategory: group,
          createdAt: refDate,
          updatedAt: refDate,
        );
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMockAppOverrides(
          refDate,
          expenseRepository: InMemoryExpenseRepository(
            initialExpenses: [
              expense('Kafe Köşe', 150, 'Kafe', DateTime(2026, 12, 3)),
              expense('Lokanta', 50, 'Restoran', DateTime(2026, 12, 4)),
              // Bought last month, given back in this one.
              expense('Bakkal', 100, 'Market', DateTime(2026, 11, 28)),
            ],
          ),
          incomes: [
            Income(
              id: 'back',
              date: DateTime(2026, 12, 5),
              description: 'Bakkal',
              amount: 100,
              category: 'İade',
              createdAt: refDate,
              updatedAt: refDate,
            ),
          ],
        ),
        child: MaterialApp(
          theme: AppTheme.dark(),
          locale: const Locale('tr', 'TR'),
          supportedLocales: const [Locale('tr', 'TR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const AnalysisScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeme-İçme'));
    await tester.pumpAndSettle();
    expect(find.text('-₺100'), findsWidgets);
    expect(find.text('%150'), findsNothing);
    expect(find.text('%75'), findsOneWidget);
    expect(find.text('%25'), findsOneWidget);
  });
}
