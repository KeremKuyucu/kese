import 'dart:typed_data';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/utils/formatters.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/transfer.dart';
import 'package:flutter_finance_tracker/features/accounts/account_balances.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_file_picker.dart';
import 'package:flutter_finance_tracker/features/transactions/transactions_providers.dart';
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

Transfer _transfer(
  double amount,
  int day, {
  String? from,
  String? to,
  int hour = 13,
}) => Transfer(
  id: '$amount-$day',
  date: DateTime(2026, 12, day),
  amount: amount,
  fromAccountId: from,
  toAccountId: to,
  createdAt: DateTime(2026, 12, day, hour),
  updatedAt: _now,
);

List<Account> _plan(
  List<Account> accounts,
  StatementBalance statement, {
  List<Transfer> transfers = const [],
  DateTime? now,
}) =>
    planAccountUpdates(
      accounts: accounts,
      statement: statement,
      transfers: transfers,
      now: now ?? _now,

      newId: 'new',
    );

double _shown(Account account, List<Transfer> transfers) =>
    computeAccountBalances(
      accounts: [account],
      expenses: const [],
      incomes: const [],
      transfers: transfers,
      today: DateTime(2026, 12, 25),
    ).single.current;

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

    test('keeps what was entered after it when loaded again', () {
      final loaded = _plan(
        [],
        _statement(last4: '1111', closing: 640),
        now: DateTime(2026, 12, 20, 12),
      ).single;
      final cafe = Expense(
        id: 'e',
        date: DateTime(2026, 12, 20),
        description: 'Kafe',
        amount: 100,
        category: 'Yeme-İçme',
        accountId: loaded.id,
        createdAt: DateTime(2026, 12, 20, 13),
        updatedAt: _now,
      );
      double shown(Account account) => computeAccountBalances(
        accounts: [account],
        expenses: [cafe],
        incomes: const [],
        transfers: const [],
        today: _now,
      ).single.current;
      expect(shown(loaded), 540);

      final again = _plan([loaded], _statement(last4: '1111', closing: 640));
      expect(shown(again.single), 540);
      // The bank moved on since, so its new balance has the last word.
      final newer = _plan([loaded], _statement(last4: '1111', closing: 500));
      expect(shown(newer.single), 500);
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
      transfers: const [],
      today: _now,
    ).single;
    expect((balance.current, balance.laterRecords), (1160, 3));
  });

  test('records dated later wait for their day', () {
    Expense expense(double amount, DateTime date) => Expense(
      id: '$amount',
      date: date,
      description: 'x',
      amount: amount,
      category: 'Diğer',
      accountId: 'a',
      createdAt: _now,
      updatedAt: _now,
    );
    AccountBalance on(DateTime today) => computeAccountBalances(
      accounts: [_account('a', 10000)],
      expenses: [
        expense(100, DateTime(2026, 12, 21)),
        expense(4000, DateTime(2027, 6)),
      ],
      incomes: [
        Income(
          id: 'i',
          date: DateTime(2027, 6),
          description: 'Maaş',
          amount: 300,
          category: 'Maaş',
          accountId: 'a',
          createdAt: _now,
          updatedAt: _now,
        ),
      ],
      transfers: [_transfer(50, 22, from: 'a')],
      today: today,
    ).single;

    final now = on(_now);
    expect((now.current, now.laterRecords), (9900, 1));
    expect(on(DateTime(2026, 12, 22)).current, 9850);
    final later = on(DateTime(2027, 6, 1, 0, 5));
    expect((later.current, later.laterRecords), (6150, 4));
  });

  test('a transfer moves money without changing the total', () {
    final balances = computeAccountBalances(
      accounts: [_account('a', 1000), _account('b', 50)],
      expenses: const [],
      incomes: const [],
      transfers: [
        _transfer(300, 11, from: 'a', to: 'b'),
        // Known when the balances were set.
        _transfer(5, 9, from: 'a', to: 'b'),
        _transfer(7, 10, from: 'a', to: 'b', hour: 11),
        // To an account outside the app.
        _transfer(100, 12, from: 'a'),
      ],
      today: _now,
    );
    expect(
      [for (final b in balances) (b.current, b.laterRecords)],
      [(600, 2), (350, 1)],
    );
  });

  test('a statement takes over from transfers entered by hand', () {
    final investment = _account(
      'inv',
      5000,
      kind: AccountKind.investment,
      bank: 'Enpara',
    );
    final transfers = [
      // The statement shows this one as well.
      _transfer(1000, 15, from: 'enpara', to: 'inv'),
      // Another bank's money, and one after the balance was typed that day.
      _transfer(40, 16, from: 'papara', to: 'inv'),
      _transfer(70, 10, from: 'enpara', to: 'inv'),
      _transfer(9, 25, from: 'enpara', to: 'inv'),
    ];
    double shown(Account account) => _shown(account, transfers);


    expect(shown(investment), 6119);
    final updated = _plan(
      [investment],
      _statement(invested: [(10, 70), (15, 1000)]),
      transfers: transfers,
    ).singleWhere((a) => a.id == 'inv');
    expect(shown(updated), 6119);
  });

  test('moves that cancel out still take over from a transfer', () {
    final investment = _account(
      'inv',
      5000,
      kind: AccountKind.investment,
      bank: 'Enpara',
    );
    final transfers = [_transfer(1000, 15, from: 'enpara', to: 'inv')];
    final updated = _plan(
      [investment],
      _statement(invested: [(15, 1000), (18, -1000)]),
      transfers: transfers,
    ).singleWhere((a) => a.id == 'inv');
    expect(_shown(updated, transfers), 5000);
  });

  test('a move that was counted before does not hide a new transfer', () {
    final investment = _account(
      'inv',
      5000,
      kind: AccountKind.investment,
      bank: 'Enpara',
    );
    final statement = _statement(invested: [(20, 1000)]);
    final counted = _plan(
      [investment],
      statement,
      now: DateTime(2026, 12, 20, 12),
    ).singleWhere((a) => a.id == 'inv');
    expect(counted.balance, 6000);

    // The same amount, but from somewhere else.
    final transfers = [_transfer(1000, 20, to: 'inv')];
    expect(_shown(counted, transfers), 7000);
    final again = _plan(
      [counted],
      statement,
      transfers: transfers,
    ).singleWhere((a) => a.id == 'inv');
    expect(_shown(again, transfers), 7000);

    // The next file also has the transfer itself, before or after the other.
    for (final moves in [
      [(20, 1000.0), (20, 200.0), (20, 1000.0)],
      [(20, 1000.0), (20, 1000.0), (20, 200.0)],
    ]) {
      final next = _plan(
        [counted],
        _statement(last: 21, invested: moves),
        transfers: transfers,
      ).singleWhere((a) => a.id == 'inv');
      expect(_shown(next, transfers), 7200);
    }
  });

  group('two accounts at one bank', () {
    final banks = [
      _account('a', 1, bank: 'Enpara', last4: '1111'),
      _account('b', 1, bank: 'Enpara', last4: '2222'),
    ];
    final pot = _account(
      'inv',
      5000,
      kind: AccountKind.investment,
      bank: 'Enpara',
    );

    /// The pot after loading [statements] one after the other.
    Account load(
      List<StatementBalance> statements, {
      List<Transfer> transfers = const [],
      Account? from,
      List<Account>? accounts,
    }) {
      final all = {
        for (final a in [...(accounts ?? banks), from ?? pot]) a.id: a,
      };
      var time = _now;
      for (final (i, statement) in statements.indexed) {
        time = time.add(const Duration(hours: 1));
        final updates = planAccountUpdates(
          accounts: all.values.toList(),
          statement: statement,
          transfers: transfers,
          now: time,
          newId: 'new$i',
        );
        for (final account in updates) {
          all[account.id] = account;
        }
      }
      return all['inv']!;
    }

    final first = _statement(last4: '1111', invested: [(5, 30), (15, 1000)]);
    final second = _statement(
      last4: '2222',
      last: 18,
      invested: [(5, 40), (17, 800)],
    );

    test('both change the same investments', () {
      for (final order in [
        [first, second],
        [second, first],
        [first, second, first, second, second],
      ]) {
        expect(load(order).balance, 6800);
        // Neither account has to be known beforehand.
        expect(load(order, accounts: []).balance, 6800);
      }
      final older = load([first, second]);
      expect(older.balanceDate, DateTime(2026, 12, 20));
      expect(older.balanceSetAt, load([first]).balanceSetAt);
    });

    test('each file goes on where the last one of its account ended', () {
      final later = _statement(
        last4: '2222',
        first: 17,
        last: 24,
        invested: [(17, 800), (18, 5), (24, 100)],
      );
      final next = _statement(
        last4: '1111',
        first: 20,
        last: 23,
        invested: [(20, 7), (22, 60)],
      );
      expect(load([first, second, later, next]).balance, 6972);
      expect(load([first, second, later, next, later, next]).balance, 6972);
    });

    test('a transfer entered by hand is still counted once', () {
      for (final from in ['b', null]) {
        final transfers = [_transfer(800, 17, from: from, to: 'inv')];
        for (final order in [
          [first, second],
          [second, first],
        ]) {
          expect(_shown(load(order, transfers: transfers), transfers), 6800);
        }
      }
      // From the other account, so the second statement means another one.
      final other = [_transfer(800, 17, from: 'a', to: 'inv')];
      final both = _statement(
        last4: '1111',
        invested: [(15, 1000), (17, 800)],
      );
      expect(_shown(load([both, second], transfers: other), other), 7600);
    });

    test('correcting the balance starts over', () {
      final corrected = load([first]).withBalance(
        9000,
        date: DateTime(2026, 12, 16),
        setAt: _now,
        isFromStatement: false,
      );
      expect(load([first, second], from: corrected).balance, 9800);
    });

    test('what is not known to be missing is not added', () {
      // Another device moved the balance on, so what is noted here is old.
      final loaded = load([first]);
      final elsewhere = Account(
        id: 'inv',
        name: 'inv',
        kind: AccountKind.investment,
        bank: 'Enpara',
        balance: 6800,
        balanceDate: loaded.balanceDate,
        balanceSetAt: loaded.balanceSetAt.add(const Duration(minutes: 1)),
        isFromStatement: true,
        countedDayMoves: 0,
        countedStatements: loaded.countedStatements,
        createdAt: _now,
        updatedAt: _now,
      );
      expect(load([second], from: elsewhere).balance, 6800);
      // The account was deleted and comes back under a new id.
      final readded = load(
        [first],
        from: loaded,
        accounts: [banks.last],
      );
      expect(readded.balance, 6000);
    });
  });

  test('a dot can separate thousands', () {

    expect(AppFormatters.parseAmount('12.500'), 12500);
    expect(AppFormatters.parseAmount('-1.250.000'), -1250000);
    expect(AppFormatters.parseAmount('12.50'), 12.5);
    expect(AppFormatters.parseAmount('0.125'), 0.125);
  });

  testWidgets('a transfer is added, listed, changed and deleted', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: buildMockAppOverrides(
        _now,
        accounts: [
          _account('Enpara', 1000, bank: 'Enpara'),
          _account('Papara', 50),
          _account(
            'Enpara Yatırım',
            4000,
            kind: AccountKind.investment,
            bank: 'Enpara',
          ),
        ],
      ),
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
      expect(tester.takeException(), isNull);
    }

    Future<void> choose(String label, String account) async {
      await tap(find.widgetWithText(DropdownButtonFormField<String>, label));
      await tap(find.textContaining(account).last);
    }

    Map<String, double> balances() => {
      for (final b in container.read(accountBalancesProvider))
        b.account.name: b.current,
    };
    final spentBefore = container
        .read(transactionsViewDataProvider)
        .value
        ?.totalAmount;

    await tap(find.byType(FloatingActionButton));
    await tap(find.text('Aktarma Ekle'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tutar (₺)'),
      '300',
    );
    await tester.pumpAndSettle();
    await choose('Çıktığı hesap', 'Enpara • ');
    await choose('Girdiği hesap', 'Enpara • ');
    await tap(find.text('Aktarmayı Kaydet'));
    expect(find.text('İki hesap aynı olamaz.'), findsOneWidget);
    await choose('Girdiği hesap', 'Papara • ');
    await tap(find.text('Aktarmayı Kaydet'));
    expect(balances(), {'Enpara': 700, 'Papara': 350, 'Enpara Yatırım': 4000});

    await tap(find.text('Göster'));
    expect(find.text('Enpara → Papara'), findsOneWidget);
    expect(
      container.read(transactionsViewDataProvider).value?.totalAmount,
      spentBefore,
    );
    container.read(transactionsFilterProvider.notifier).setAccount('Papara');
    await tester.pumpAndSettle();
    expect(find.text('Enpara → Papara'), findsOneWidget);
    container
        .read(transactionsFilterProvider.notifier)
        .setAccount('Enpara Yatırım');
    await tester.pumpAndSettle();
    expect(find.text('Filtreye uygun aktarma bulunamadı.'), findsOneWidget);
    container.read(transactionsFilterProvider.notifier).setAccount(null);
    await tester.pumpAndSettle();

    await tap(find.text('Enpara → Papara'));
    await choose('Girdiği hesap', 'Başka hesabım');
    await tap(find.text('Değişiklikleri Kaydet'));
    expect(find.text('Enpara → Başka hesabım'), findsOneWidget);
    expect(balances()['Papara'], 50);

    await tap(find.text('Enpara → Başka hesabım'));
    await tap(find.text('Aktarmayı Sil'));
    expect(balances()['Enpara'], 1000);
    await tap(find.text('Geri Al'));
    expect(balances()['Enpara'], 700);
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
