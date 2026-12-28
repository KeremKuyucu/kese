import 'package:flutter_finance_tracker/core/theme/app_theme.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/features/budgets/widgets/budget_form_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() => initializeDateFormatting('tr_TR'));

  for (final (start, period, shown) in [
    (DateTime(2026, 3, 15), BudgetPeriodType.monthly, '15 Ara – 14 Oca'),
    (DateTime(2026, 11, 2), BudgetPeriodType.weekly, '21 Ara – 27 Ara'),
    // Not begun yet, so the first one is what comes next.
    (DateTime(2027, 2, 1), BudgetPeriodType.monthly, '1 Şub – 28 Şub'),
  ]) {
    testWidgets('the form shows the period that is running: $shown', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildMockAppOverrides(refDate),
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('tr', 'TR'),
            supportedLocales: const [Locale('tr', 'TR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: BudgetFormSheet(
                initialBudget: Budget(
                  id: 'b',
                  name: 'Mutfak',
                  amountLimit: 100,
                  periodType: period,
                  startDate: start,
                  createdAt: start,
                  updatedAt: start,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mevcut dönem: $shown'), findsOneWidget);
    });
  }
}
