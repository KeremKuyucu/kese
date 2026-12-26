import 'dart:typed_data';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/utils/formatters.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/features/accounts/account_balances.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_file_picker.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/statement_parser.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/statement_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_draft.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/local_statement_reader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

final _now = DateTime(2026, 12, 21, 12);

Account _account(
  String id,
  double balance, {
  AccountKind kind = AccountKind.bank,
  String? bank = 'Papara',
  String? last4,
  DateTime? date,
  double? dayMoves,
}) => Account(
  id: id,
  name: id,
  kind: kind,
  bank: bank,
  ibanLast4: last4,
  balance: balance,
  balanceDate: date ?? DateTime(2026, 12, 10),
  balanceSetAt: DateTime(2026, 12, 10, 12),
  countedDayMoves: dayMoves,
  createdAt: _now,
  updatedAt: _now,
);

/// Newest first, like the files of the bank app.
ParsedStatement _papara(List<(String, String, String, double, double)> rows) =>
    parseStatement([
      StatementSheet([
        [
          'İşlem Zamanı',
          'İşlem Tipi',
          'Açıklama',
          'Para Birimi',
          'Tutar',
          'İşlem Sonu Bakiye',
        ],
        for (final (date, type, text, amount, balance) in rows)
          [date, type, text, 'TRY', amount, balance],
        ['confidential@papara.com'],
      ]),
    ]);

List<Account> _plan(List<Account> accounts, StatementBalance statement) =>
    planAccountUpdates(
      accounts: accounts,
      statement: statement,
      now: _now,
      newId: 'new',
    );

StatementBalance _statement({
  String bank = 'Enpara',
  String? last4,
  double closing = 100,
  int first = 1,
  int last = 20,
  List<(int day, double amount)> invested = const [],
}) => StatementBalance(
  bank: bank,
  ibanLast4: last4,
  closing: closing,
  firstDate: DateTime(2026, 12, first),
  lastDate: DateTime(2026, 12, last),
  moves: [
    for (final (day, amount) in invested)
      (
        kind: AccountKind.investment,
        date: DateTime(2026, 12, day),
        amount: amount,
      ),
  ],
);

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('a statement gives its newest balance and moves to own pots', () {
    const rows = [
      ('20.12.2026 10:00:00', 'Papara Card', 'Kafe', -50.0, 350.0),
      (
        '19.12.2026 10:00:00',
        'Birikim Hesabı',
        'Tatil-Para Yatırma',
        -100.0,
        400.0,
      ),
      ('18.12.2026 10:00:00', 'Para Yatırma', 'Örnek', 500.0, 500.0),
    ];
    for (final order in [rows, rows.reversed.toList()]) {
      final balance = StatementBalance.of(_papara(order))!;
      expect((balance.bank, balance.closing), ('Papara', 350));
      expect(balance.lastDate, DateTime(2026, 12, 20));
      expect(balance.moves.single, (
        kind: AccountKind.savings,
        date: DateTime(2026, 12, 19),
        amount: 100.0,
      ));
    }
  });

  group('the bank account', () {
    test('is added by the first statement and follows newer ones', () {
      final added = _plan([], _statement(last4: '1111', closing: 640)).single;
      expect(added.id, 'new');
      expect((added.name, added.ibanLast4), ('Enpara', '1111'));
      expect((added.balance, added.isFromStatement), (640, true));

      // Loading it again changes nothing, an older one is ignored.
      final again = _plan([added], _statement(last4: '1111', closing: 640));
      expect((again.single.id, again.single.balance), ('new', 640));
      expect(_plan([added], _statement(last4: '1111', last: 5)), isEmpty);
    });

    test('is told apart from another one at the same bank', () {
      final first = _account('a', 1, bank: 'Enpara', last4: '1111');
      final second = _plan([first], _statement(last4: '2222')).single;
      expect((second.id, second.name), ('new', 'Enpara •• 2222'));
      // One added by hand has no number until its first statement.
      final byHand = _account('b', 1, bank: 'Enpara');
      final update = _plan([first, byHand], _statement(last4: '2222')).single;
      expect((update.id, update.ibanLast4), ('b', '2222'));
    });
  });

  group('investments', () {
    Account invested(StatementBalance statement, Account account) =>
        _plan([account], statement).singleWhere((a) => a.id == 'inv');

    test('count each transfer once', () {
      var account = _account(
        'inv',
        5000,
        kind: AccountKind.investment,
        bank: 'Enpara',
      );
      // Those up to the day it was entered are part of what the user typed.
      account = invested(
        _statement(invested: [(5, 900), (10, 70), (15, 1000), (20, -300)]),
        account,
      );
      expect((account.balance, account.countedDayMoves), (5700, -300));

      final repeated = _statement(
        invested: [(5, 900), (10, 70), (15, 1000), (20, -300)],
      );
      expect(invested(repeated, account).balance, 5700);

      // The next file has more of the last day, and one day after it.
      account = invested(
        _statement(
          first: 20,
          last: 22,
          invested: [(20, -300), (20, 200), (21, 50)],
        ),
        account,
      );
      expect(account.balance, 5950);
      // A file starting later says nothing about that day.
      account = invested(_statement(first: 24, last: 25), account);
      expect(account.balance, 5950);
    });

    test('are left alone by other banks and without transfers', () {
      final account = _account(
        'inv',
        5000,
        kind: AccountKind.investment,
        bank: 'Enpara',
      );
      final other = _statement(bank: 'Papara', invested: [(15, 10)]);
      expect(_plan([account], other).map((a) => a.id), ['new']);
      expect(_plan([account], _statement()).map((a) => a.id), ['new']);
    });
  });

  test('records entered by hand count only when newer than the balance', () {
    Expense expense(double amount, int day, {int hour = 9, String? id = 'a'}) =>
        Expense(
          id: '$amount',
          date: DateTime(2026, 12, day),
          description: 'x',
          amount: amount,
          category: 'Diğer',
          accountId: id,
          createdAt: DateTime(2026, 12, day, hour),
          updatedAt: _now,
        );
    final balance = computeAccountBalances(
      accounts: [_account('a', 1000)],
      expenses: [
        expense(1, 9),
        // The balance was set on the 10th at 12:00.
        expense(2, 10, hour: 11),
        expense(40, 10, hour: 13),
        expense(100, 11),
        expense(500, 11, id: null),
      ],
      incomes: [
        Income(
          id: 'i',
          date: DateTime(2026, 12, 15),
          description: 'Maaş',
          amount: 300,
          category: 'Maaş',
          accountId: 'a',
          createdAt: _now,
          updatedAt: _now,
        ),
      ],
    ).single;
    expect((balance.current, balance.laterRecords), (1160, 3));
  });

  test('a dot can separate thousands', () {
    expect(AppFormatters.parseAmount('12.500'), 12500);
    expect(AppFormatters.parseAmount('-1.250.000'), -1250000);
    expect(AppFormatters.parseAmount('12.50'), 12.5);
    expect(AppFormatters.parseAmount('0.125'), 0.125);
  });

  testWidgets('an account is added, used by an expense and corrected', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var now = _now;
    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(_now, clock: () => now),
        statementFilePickerProvider.overrideWithValue(_Picker()),
        localStatementReaderProvider.overrideWithValue(_Reader()),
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
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<Account> account(String name) async =>
        (await container.read(accountRepositoryProvider).getAccounts())
            .singleWhere((a) => a.name == name);

    await tap(find.text('Bütçeler').last);
    await tap(find.byTooltip('Hesap Ekle'));
    await tap(find.widgetWithText(ChoiceChip, 'Yatırım'));
    await tap(find.widgetWithText(ChoiceChip, 'Enpara'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Şu anki bakiye'),
      '12.500',
    );
    await tap(find.text('Kaydet'));
    expect((await account('Enpara Yatırım')).balance, 12500);
    expect(find.text('21 Ara elle girildi'), findsOneWidget);

    // Nothing to import, but the balance is worth saving.
    await tap(find.byType(FloatingActionButton));
    await tap(find.text('Ekstre Yükle'));
    await tap(find.text('Dosya seçmek için dokunun'));
    expect(find.text('Enpara bakiyesi ₺750,00 olacak'), findsOneWidget);
    await tap(find.text('Yalnızca Bakiyeyi Güncelle'));
    expect((await account('Enpara')).balance, 750);
    expect(find.text('₺13.250,00'), findsOneWidget);

    // Correcting it by hand.
    await tap(find.text('Enpara'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Şu anki bakiye'),
      '700',
    );
    await tap(find.text('Kaydet'));
    final corrected = await account('Enpara');
    expect((corrected.balance, corrected.isFromStatement), (700, false));
    expect(find.text('₺13.200,00'), findsOneWidget);

    // An expense paid from it comes off the shown balance only.
    await tap(find.byType(FloatingActionButton));
    await tap(find.text('Harcama Ekle'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Açıklama'),
      'Kafe',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tutar (₺)'),
      '50',
    );
    // The typed field scrolls itself back into view first.
    await tester.pumpAndSettle();
    await tap(find.text('Hesap seçilmedi'));
    await tap(find.text('Enpara').last);
    now = now.add(const Duration(minutes: 1));
    await tap(find.text('Harcamayı Kaydet'));
    expect((await account('Enpara')).balance, 700);
    expect(find.text('₺13.150,00'), findsOneWidget);
    expect(find.text('21 Ara elle girildi • +1 kayıt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _Picker implements StatementFilePicker {
  @override
  Future<PickedStatementFile?> pickStatementFile() async =>
      PickedStatementFile(bytes: Uint8List(8), fileName: 'enpara.xls');
}

class _Reader implements LocalStatementReader {
  @override
  Future<StatementReadResult> read(
    PickedStatementFile file, {
    required List<Expense> expenses,
    required List<Income> incomes,
  }) async => StatementReadResult(
    period: 'Aralık 2026',
    drafts: const [],
    bankName: 'Enpara',
    entryCount: 1,
    skippedCount: 1,
    balance: _statement(closing: 750),
  );
}
