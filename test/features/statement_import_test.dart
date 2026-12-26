import 'dart:typed_data';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_draft.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_file_picker.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/local_statement_reader.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

class _FakeFilePicker implements StatementFilePicker {
  _FakeFilePicker(this.file);

  final PickedStatementFile? file;

  @override
  Future<PickedStatementFile?> pickStatementFile() async => file;
}

class _FakeReader implements LocalStatementReader {
  _FakeReader(this.result);

  final StatementReadResult result;

  @override
  Future<StatementReadResult> read(
    PickedStatementFile file, {
    required List<Expense> expenses,
    required List<Income> incomes,
  }) async => result;
}

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  testWidgets(
    'QuickAddSheet opens StatementImportScreen, reads, flags duplicate, and imports selected',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final reader = _FakeReader(
        StatementReadResult(
          period: 'Aralık 2026',
          bankName: 'İş Bankası',
          entryCount: 2,
          drafts: [
            // Matches seed expense on refDate: Migros Haftalık Market (1485.40)
            StatementDraft(
              date: refDate,
              description: 'Migros Haftalık Market',
              amount: 1485.40,
              category: 'Market',
            ),
            StatementDraft(
              date: refDate,
              description: 'LC Waikiki',
              amount: 799.90,
              category: 'Giyim',
            ),
          ],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          ...buildMockAppOverrides(refDate),
          statementFilePickerProvider.overrideWithValue(
            _FakeFilePicker(
              PickedStatementFile(
                bytes: Uint8List.fromList([37, 80, 68, 70]),
                fileName: 'aralik_ekstre.pdf',
              ),
            ),
          ),
          localStatementReaderProvider.overrideWithValue(reader),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FinanceTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Launch from QuickAddSheet
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ekstre Yükle'));
      await tester.pumpAndSettle();

      expect(find.text('Dosya seçmek için dokunun'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Dosya seçmek için dokunun'));
      await tester.pumpAndSettle();
      expect(find.text('Mevcut olabilir'), findsOneWidget);
      expect(find.text('LC Waikiki'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Duplicate is auto-deselected, so only 1 (LC Waikiki) is saved
      await tester.tap(find.textContaining('Seçilenleri Kaydet (1'));
      await tester.pumpAndSettle();

      final saved = await container.read(expenseRepositoryProvider).getExpenses();
      expect(saved.any((e) => e.description == 'LC Waikiki'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a statement read on the device saves expenses and incomes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(refDate),
        statementFilePickerProvider.overrideWithValue(
          _FakeFilePicker(
            PickedStatementFile(
              bytes: Uint8List(8),
              fileName: 'hareketler.xls',
            ),
          ),
        ),
        localStatementReaderProvider.overrideWithValue(
          _FakeReader(
            StatementReadResult(
              period: 'Aralık 2026',
              bankName: 'İş Bankası',
              entryCount: 5,
              skippedCount: 2,
              drafts: [
                StatementDraft(
                  date: refDate,
                  description: 'Fırın',
                  bankDescription: 'KOSE FIRIN ANKARA 1517',
                  subcategory: 'Fırın & Pastane',
                  amount: 80,
                  category: 'Yeme-İçme',
                ),
                StatementDraft(
                  date: refDate,
                  description: 'Cashback',
                  amount: 50,
                  category: 'İade',
                  isIncome: true,
                ),
                StatementDraft(
                  date: refDate,
                  description: 'Ali Örnek',
                  amount: 300,
                  category: 'Diğer',
                  note: 'Giden transfer',
                  isSelected: false,
                ),
              ],
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ekstre Yükle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dosya seçmek için dokunun'));
    await tester.pumpAndSettle();

    expect(find.text('2 harcama, 1 gelir bulundu'), findsOneWidget);
    expect(
      find.text('İş Bankası • 5 işlemin bakiyesi tuttu'),
      findsOneWidget,
    );
    // Say what the name on the statement really is.
    await tester.ensureVisible(find.text('Fırın & Pastane'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fırın & Pastane'));
    await tester.pumpAndSettle();
    expect(find.text('Ekstrede: KOSE FIRIN ANKARA 1517'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Köşe Kafe');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Kafe'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Kafe'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Uygula'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uygula'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Seçilenleri Kaydet (2)'));
    await tester.pumpAndSettle();
    expect(find.text('1 harcama, 1 gelir içe aktarıldı.'), findsOneWidget);

    final expenses = await container
        .read(expenseRepositoryProvider)
        .getExpenses();
    final incomes = await container.read(incomeRepositoryProvider).getIncomes();
    final saved = expenses.singleWhere((e) => e.description == 'Köşe Kafe');
    expect(saved.bankDescription, 'KOSE FIRIN ANKARA 1517');
    expect((saved.category, saved.subcategory), ('Yeme-İçme', 'Kafe'));
    expect(expenses.where((e) => e.description == 'Ali Örnek'), isEmpty);
    expect(incomes.singleWhere((i) => i.description == 'Cashback').amount, 50);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a file that cannot be read says why', (tester) async {
    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(refDate),
        statementFilePickerProvider.overrideWithValue(
          _FakeFilePicker(
            PickedStatementFile(bytes: Uint8List(8), fileName: 'foto.png'),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ekstre Yükle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dosya seçmek için dokunun'));
    await tester.pumpAndSettle();

    expect(find.text('foto.png'), findsOneWidget);
    expect(
      find.text('Bu dosya PDF veya Excel biçiminde değil.'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
