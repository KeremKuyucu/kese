import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/data/remote/brand_logo_remote_datasource.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/domain/repositories/statement_repository.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_import_screen.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_draft.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_file_picker.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/local_statement_reader.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/core/router/app_router.dart';
import 'package:flutter_finance_tracker/features/accounts/account_balances.dart';
import 'package:flutter_finance_tracker/features/incomes/incomes_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/transactions_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_repositories.dart';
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

/// Saves when told to, as a slow or a full disk would.
class _SlowStatements implements StatementRepository {
  final answer = Completer<void>();
  int saves = 0;

  @override
  Future<void> saveStatement({
    required List<Expense> expenses,
    required List<Income> incomes,
    required List<Account> accounts,
  }) {
    saves++;
    return answer.future;
  }
}

class _RecordingLogos implements BrandLogoRemoteDataSource {
  final asked = <String>[];

  @override
  Future<BrandSuggestion?> findBestBrand(String query) async {
    asked.add(query);
    return null;
  }

  @override
  Future<List<BrandSuggestion>> searchBrands(
    String query, {
    int limit = 5,
  }) async => const [];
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

  testWidgets('records of a statement get its account and can be filtered', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    StatementReadResult statement(List<StatementDraft> drafts) =>
        StatementReadResult(
          period: 'Aralık 2026',
          bankName: 'Papara',
          entryCount: drafts.length,
          drafts: drafts,
          balance: StatementBalance(
            bank: 'Papara',
            ibanLast4: null,
            closing: 900,
            firstDate: DateTime(2026, 12),
            lastDate: refDate,
          ),
        );
    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(
          refDate,
          // Loaded after everything saved that day.
          clock: () => refDate.add(const Duration(hours: 23)),
        ),
        statementFilePickerProvider.overrideWithValue(
          _FakeFilePicker(
            PickedStatementFile(bytes: Uint8List(8), fileName: 'papara.xlsx'),
          ),
        ),
        localStatementReaderProvider.overrideWithValue(
          _FakeReader(
            statement([
              // Saved before, without an account.
              StatementDraft(
                date: refDate,
                description: 'Migros Haftalık Market',
                amount: 1485.40,
                category: 'Market',
              ),
              StatementDraft(
                date: refDate,
                description: 'Kahveci',
                amount: 80,
                category: 'Yeme-İçme',
              ),
              StatementDraft(
                date: refDate,
                description: 'Harçlık',
                amount: 300,
                category: 'Diğer',
                isIncome: true,
              ),
            ]),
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
    expect(
      find.text('Daha önce kaydettiğin 1 kayıt Papara hesabına bağlanacak'),
      findsOneWidget,
    );
    await tester.tap(find.text('Seçilenleri Kaydet (2)'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        '1 harcama, 1 gelir içe aktarıldı. 1 eski kayıt hesaba bağlandı.',
      ),
      findsOneWidget,
    );

    final account = (await container
            .read(accountRepositoryProvider)
            .getAccounts())
        .single;
    final expenses = await container
        .read(expenseRepositoryProvider)
        .getExpenses();
    final incomes = await container.read(incomeRepositoryProvider).getIncomes();
    expect(
      {
        for (final e in expenses)
          if (e.accountId == account.id) e.description,
      },
      {'Migros Haftalık Market', 'Kahveci'},
    );
    expect(incomes.singleWhere((i) => i.amount == 300).accountId, account.id);
    // The bank's balance already contains them.
    final balance = container.read(accountBalancesProvider).single;
    expect((balance.current, balance.laterRecords), (900, 0));

    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold).first),
    ).clearSnackBars();
    container.read(goRouterProvider).go(AppRoutes.transactions);
    await tester.pumpAndSettle();
    Future<void> choose(String current, String next) async {
      await tester.ensureVisible(find.widgetWithText(ActionChip, current));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, current));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, next));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await choose('Tüm Hesaplar', 'Papara');
    TransactionsViewData view() =>
        container.read(transactionsViewDataProvider).requireValue;
    expect(view().count, 2);
    expect(view().totalAmount, closeTo(1565.40, 0.001));

    await tester.tap(find.text('Gelirler'));
    await tester.pumpAndSettle();
    expect(
      container.read(incomesViewDataProvider).requireValue.items.single.amount,
      300,
    );
    await choose('Papara', 'Hesabı seçilmemiş');
    expect(view().items.every((i) => i.expense.accountId == null), isTrue);
    await choose('Hesabı seçilmemiş', 'Tüm Hesaplar');
    expect(
      container.read(transactionsFilterProvider).hasActiveFilter,
      isFalse,
    );
  });

  testWidgets('loading a statement again keeps what it does not show', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final day = DateTime(refDate.year, refDate.month, refDate.day);
    final loadedAt = refDate.subtract(const Duration(hours: 2));
    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(
          refDate,
          accounts: [
            Account(
              id: 'papara',
              name: 'Papara',
              bank: 'Papara',
              balance: 640,
              balanceDate: day,
              balanceSetAt: loadedAt,
              isFromStatement: true,
              createdAt: loadedAt,
              updatedAt: loadedAt,
            ),
          ],
        ),
        statementFilePickerProvider.overrideWithValue(
          _FakeFilePicker(
            PickedStatementFile(bytes: Uint8List(8), fileName: 'papara.xlsx'),
          ),
        ),
        localStatementReaderProvider.overrideWithValue(
          _FakeReader(
            StatementReadResult(
              period: 'Aralık 2026',
              bankName: 'Papara',
              entryCount: 2,
              drafts: [
                for (final (name, amount) in [('Simitçi', 45.0), ('Manav', 85.0)])
                  StatementDraft(
                    date: day,
                    description: name,
                    amount: amount,
                    category: 'Diğer',
                  ),
              ],
              balance: StatementBalance(
                bank: 'Papara',
                ibanLast4: null,
                closing: 640,
                firstDate: DateTime(2026, 12),
                lastDate: day,
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    // Both entered after the statement was loaded; it shows only the first.
    for (final (name, amount) in [('Simitçi', 45.0), ('Berber', 100.0)]) {
      await container
          .read(expenseRepositoryProvider)
          .addExpense(
            Expense(
              id: name,
              date: day,
              description: name,
              amount: amount,
              category: 'Diğer',
              accountId: 'papara',
              createdAt: refDate.subtract(const Duration(hours: 1)),
              updatedAt: refDate,
            ),
          );
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(
      container.read(goRouterProvider).push(AppRoutes.statementImport),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dosya seçmek için dokunun'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Seçilenleri Kaydet (1'));

    await tester.pumpAndSettle();

    final expenses = await container
        .read(expenseRepositoryProvider)
        .getExpenses();
    expect(expenses.map((e) => e.description), contains('Manav'));
    final balance = container.read(accountBalancesProvider).single;
    expect((balance.current, balance.laterRecords), (540, 1));
    expect(tester.takeException(), isNull);
  });

  /// Reads a statement with a shop, a salary and a transfer to a person.
  Future<ProviderContainer> openReview(
    WidgetTester tester, {
    StatementRepository? statements,
    BrandLogoRemoteDataSource? logos,
    List<Account> accounts = const [],
    List<Expense>? expenses,
    StatementBalance? balance,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(
          refDate,
          statementRepository: statements,
          logoRemote: logos,
          accounts: accounts,
          expenseRepository: expenses == null
              ? null
              : InMemoryExpenseRepository(initialExpenses: expenses),
        ),
        statementFilePickerProvider.overrideWithValue(
          _FakeFilePicker(
            PickedStatementFile(bytes: Uint8List(8), fileName: 'a.xls'),
          ),
        ),
        localStatementReaderProvider.overrideWithValue(
          _FakeReader(
            StatementReadResult(
              period: 'Aralık 2026',
              bankName: 'İş Bankası',
              entryCount: 3,
              balance: balance,
              drafts: [
                StatementDraft(
                  date: refDate,
                  description: 'Köşe Tuhafiye',
                  amount: 80,
                  category: 'Diğer',
                ),
                StatementDraft(
                  date: refDate,
                  description: 'Aralık Maaşı',
                  amount: 45000,
                  category: 'Maaş',
                  isIncome: true,
                ),
                // Saved as rent before, so it no longer needs a decision.
                StatementDraft(
                  date: refDate,
                  description: 'Mehmet Yılmaz',
                  bankDescription: 'MEHMET YILMAZ',
                  amount: 20000,
                  category: 'Konut',
                  isPerson: true,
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
    unawaited(
      container.read(goRouterProvider).push(AppRoutes.statementImport),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dosya seçmek için dokunun'));
    await tester.pumpAndSettle();
    return container;
  }

  for (final (accountId, isMarked) in [('is', true), ('enpara', false)]) {
    testWidgets('a payment of "$accountId" is saved already: $isMarked', (
      tester,
    ) async {
      Account account(String id, String bank) => Account(
        id: id,
        name: bank,
        bank: bank,
        balance: 0,
        balanceDate: DateTime(2026, 12),
        balanceSetAt: DateTime(2026, 12),
        createdAt: refDate,
        updatedAt: refDate,
      );
      await openReview(
        tester,
        accounts: [account('is', 'İş Bankası'), account('enpara', 'Enpara')],
        expenses: [
          Expense(
            id: 'saved',
            date: refDate,
            description: 'Kafe',
            bankDescription: 'KAFE 4016',
            amount: 80,
            category: 'Diğer',
            accountId: accountId,
            createdAt: refDate,
            updatedAt: refDate,
          ),
        ],
        balance: StatementBalance(
          bank: 'İş Bankası',
          ibanLast4: null,
          closing: 900,
          firstDate: refDate,
          lastDate: refDate,
        ),
      );
      expect(
        find.text('Mevcut olabilir'),
        isMarked ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the screen cannot be left while saving', (tester) async {
    final statements = _SlowStatements();
    await openReview(tester, statements: statements);
    await tester.tap(find.text('Seçilenleri Kaydet (3)'));
    await tester.pump();
    expect(find.text('Kaydediliyor...'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(StatementImportScreen), findsOneWidget);

    statements.answer.complete();
    await tester.pumpAndSettle();
    expect(find.byType(StatementImportScreen), findsNothing);
    expect(find.text('2 harcama, 1 gelir içe aktarıldı.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save is reported and can be repeated', (tester) async {
    final statements = _SlowStatements();
    await openReview(tester, statements: statements);
    await tester.tap(find.text('Seçilenleri Kaydet (3)'));
    await tester.pump();
    statements.answer.completeError(Exception('disk full'));
    await tester.pumpAndSettle();

    expect(
      find.text('Kaydedilemedi, hiçbir kayıt eklenmedi. Tekrar dene.'),
      findsOneWidget,
    );
    expect(find.byType(StatementImportScreen), findsOneWidget);
    await tester.tap(find.text('Seçilenleri Kaydet (3)'));
    await tester.pumpAndSettle();
    expect(statements.saves, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only shops are looked up, before and after saving', (
    tester,
  ) async {
    final logos = _RecordingLogos();
    final container = await openReview(tester, logos: logos);
    await tester.tap(find.text('Seçilenleri Kaydet (3)'));
    await tester.pumpAndSettle();
    container.read(goRouterProvider).go(AppRoutes.transactions);
    await tester.pumpAndSettle();

    expect(find.text('Mehmet Yılmaz'), findsOneWidget);
    expect(logos.asked, contains('kose tuhafiye'));
    expect(logos.asked.where((q) => q.contains('yilmaz')), isEmpty);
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
