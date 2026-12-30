import 'dart:convert';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/data/remote/fund_price_source.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/fund_lot.dart';
import 'package:flutter_finance_tracker/domain/models/fund_price.dart';
import 'package:flutter_finance_tracker/features/accounts/account_balances.dart';
import 'package:flutter_finance_tracker/features/accounts/widgets/account_form_sheet.dart';
import 'package:flutter_finance_tracker/features/accounts/widgets/accounts_card.dart';
import 'package:flutter_finance_tracker/features/budgets/budgets_providers.dart';
import 'package:flutter_finance_tracker/features/funds/fund_price_service.dart';
import 'package:flutter_finance_tracker/features/funds/fund_units.dart';
import 'package:flutter_finance_tracker/features/transactions/money_flow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_overrides.dart';

final _now = DateTime(2026, 12, 21, 12);

Account _account(
  double balance, {
  String id = 'inv',
  AccountKind kind = AccountKind.investment,
}) => Account(
  id: id,
  name: id == 'inv' ? 'Enpara Yatırım' : id,
  kind: kind,
  bank: 'Enpara',
  balance: balance,
  balanceDate: DateTime(2026, 12, 10),
  balanceSetAt: DateTime(2026, 12, 10, 12),
  createdAt: _now,
  updatedAt: _now,
);

FundLot _lot({
  String id = 'lot',
  String code = 'TTA',
  FundKind kind = FundKind.gold,
  double units = 1000,
  double cost = 500,
  bool paid = false,
  String accountId = 'inv',
}) => FundLot(
  id: id,
  accountId: accountId,
  kind: kind,
  fundCode: code,
  units: units,
  cost: cost,
  boughtOn: DateTime(2026, 12, 1),
  paidFromBalance: paid,
  createdAt: _now,
  updatedAt: _now,
);

FundPrice _price(double price, {String code = 'TTA', int day = 21}) =>
    FundPrice(code: code, date: DateTime(2026, 12, day), price: price);

AccountBalance _balance(
  Account account, {
  List<FundLot> lots = const [],
  List<FundPrice> prices = const [],
}) => computeAccountBalances(
  accounts: [account],
  expenses: const [],
  incomes: const [],
  transfers: const [],
  today: _now,
  lots: lots,
  prices: {for (final price in prices) price.code: price},
).single;

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  group('value', () {
    test('is the units times the last price', () {
      final balance = _balance(
        _account(100),
        lots: [_lot()],
        prices: [_price(0.57)],
      );
      expect(balance.funds.single.value, closeTo(570, 1e-9));
      expect(balance.cash, 100);
      expect(balance.current, closeTo(670, 1e-9));
      final gain = gainOf(balance.funds)!;
      expect(gain.amount, closeTo(70, 1e-9));
      expect(gain.percent, closeTo(14, 1e-9));
    });

    test('of an account with lira only stays the same', () {
      final balance = _balance(
        _account(4085.53),
        lots: [_lot(accountId: 'other')],
        prices: [_price(9)],
      );
      expect(balance.current, 4085.53);
      expect(balance.funds, isEmpty);
      expect(gainOf(balance.funds), isNull);
    });

    test('of a gold fund comes from its own code', () {
      final balance = _balance(
        _account(0),
        lots: [
          _lot(),
          _lot(id: 'b', code: 'AFO', units: 10, cost: 10),
          _lot(id: 'c', code: 'IPB', kind: FundKind.fund, units: 1, cost: 5),
        ],
        prices: [
          _price(0.5),
          _price(2, code: 'AFO'),
          _price(4, code: 'IPB'),
        ],
      );
      expect([for (final h in balance.funds) h.value], [500, 20, 4]);
      expect(gainOf(balance.funds)!.amount, closeTo(9, 1e-9));
    });

    test('without any price is the cost, never zero', () {
      final balance = _balance(_account(0), lots: [_lot()]);
      expect(balance.current, 500);
      expect(balance.funds.single.gain, isNull);
      expect(gainOf(balance.funds), isNull);
    });

    test('does not count money spent on a fund twice', () {
      final lot = _lot(paid: true);
      final account = _account(800);
      expect(_balance(account, lots: [lot]).cash, 300);
      expect(_balance(account, lots: [lot]).current, 800);

      // A statement adds a transfer: only the lira grow.
      final updated = planAccountUpdates(
        accounts: [account],
        statement: StatementBalance(
          bank: 'Enpara',
          ibanLast4: null,
          closing: 50,
          firstDate: DateTime(2026, 12, 11),
          lastDate: DateTime(2026, 12, 15),
          moves: [
            (
              kind: AccountKind.investment,
              date: DateTime(2026, 12, 12),
              amount: 200,
            ),
          ],
        ),
        transfers: const [],
        now: _now,
        newId: 'new',
      ).firstWhere((a) => a.id == 'inv');
      final after = _balance(updated, lots: [lot], prices: [_price(0.6)]);
      expect(after.cash, closeTo(500, 1e-9));
      expect(after.current, closeTo(1100, 1e-9));
    });
  });

  group('units of an old amount', () {
    final prices = [_price(0.5, day: 17), _price(0.4, day: 18)];

    test('are the amount divided by the price of that day', () {
      final result = unitsBought(
        invested: 600,
        code: 'TTA',
        date: DateTime(2026, 12, 18, 15),
        prices: prices,
      );
      expect(result.units, closeTo(1500, 1e-9));
      expect(result.gaps, isEmpty);
    });

    test('are not guessed when something is missing', () {
      List<UnitsGap> gaps({
        double? invested = 600,
        String? code = 'TTA',
        DateTime? date,
      }) {
        final result = unitsBought(
          invested: invested,
          code: code,
          date: date,
          prices: prices,
        );
        expect(result.units, isNull);
        return result.gaps;
      }

      final day = DateTime(2026, 12, 18);
      expect(gaps(), [UnitsGap.date]);
      expect(gaps(code: ' '.trim(), date: day), [UnitsGap.code]);
      expect(gaps(invested: null, code: null), [
        UnitsGap.amount,
        UnitsGap.code,
        UnitsGap.date,
      ]);
      // A Saturday: neither Friday's nor Monday's price is taken.
      expect(gaps(date: DateTime(2026, 12, 19)), [UnitsGap.price]);
      expect(gaps(code: 'AFO', date: day), [UnitsGap.price]);
    });
  });

  group('daily price', () {
    late DateTime now;
    late InMemoryFundPriceRepository repo;
    late FakeFundPriceSource source;
    late FundPriceService service;

    setUp(() {
      now = _now;
      repo = InMemoryFundPriceRepository(initialPrices: [_price(0.5, day: 18)]);
      source = FakeFundPriceSource([_price(0.55, day: 20), _price(0.6)]);
      service = FundPriceService(
        source: source,
        repository: repo,
        clock: () => now,
      );
    });

    test('is asked for once a day', () async {
      await Future.wait([
        service.refresh({'TTA'}),
        service.refresh({'TTA'}),
      ]);
      now = now.add(const Duration(hours: 11));
      await service.refresh({'TTA'});
      expect(source.requests, ['TTA']);
      expect((await repo.getPrices())['TTA'], _price(0.6));
      now = now.add(const Duration(hours: 2));
      await service.refresh({'TTA'});
      expect(source.requests, hasLength(2));
    });

    test('stays the last known one when TEFAS cannot be reached', () async {
      source.isOffline = true;
      await service.refresh({'TTA', 'AFO'});
      expect(await repo.getPrices(), {'TTA': _price(0.5, day: 18)});
      expect(source.requests, ['TTA', 'AFO']);

      // Not asked again right away, but before the next day.
      now = now.add(const Duration(minutes: 30));
      await service.refresh({'TTA'});
      expect(source.requests, hasLength(2));
      source.isOffline = false;
      now = now.add(const Duration(minutes: 31));
      await service.refresh({'TTA'});
      expect((await repo.getPrices())['TTA'], _price(0.6));
    });

    test('stays when the answer is empty', () async {
      source.prices = const [];
      await service.refresh({'TTA'});
      expect((await repo.getPrices())['TTA'], _price(0.5, day: 18));
    });
  });

  group('TEFAS', () {
    String answer(List<(String, Object?)> rows) => jsonEncode({
      'errorCode': null,
      'errorMessage': null,
      'resultList': [
        for (final (day, price) in rows)
          {
            'fonKodu': 'TTA',
            'fonUnvan': 'İŞ PORTFÖY ALTIN FONU',
            'kategoriDerece': 26,
            'kategoriFonSay': 30,
            'tarih': day,
            'fiyat': price,
          },
      ],
    });

    Future<List<FundPrice>> fetch(
      String body, {
      int status = 200,
      DateTime? since,
      List<Map<String, dynamic>>? sent,
    }) => TefasPriceSource(
      clock: () => _now,
      httpClient: MockClient((request) async {
        expect(request.method, 'POST');
        expect(
          '${request.url}',
          'https://www.tefas.gov.tr/api/funds/fonFiyatBilgiGetir',
        );
        sent?.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response.bytes(utf8.encode(body), status);
      }),
    ).fetchPrices('TTA', since: since ?? _now);

    test('answers are sorted, and prices of zero left out', () async {
      final sent = <Map<String, dynamic>>[];
      final prices = await fetch(
        answer([
          ('2026-12-21', 0.570421),
          ('2026-12-18', 0.574855),
          ('2026-12-22', 0),
          ('2026-12-23', null),
          ('?', 1),
        ]),
        sent: sent,
      );
      expect(prices, [_price(0.574855, day: 18), _price(0.570421)]);
      expect(sent, [
        {'fonKodu': 'TTA', 'dil': 'TR', 'periyod': 1},
      ]);
    });

    test('is asked for as many months as needed', () async {
      final sent = <Map<String, dynamic>>[];
      for (final since in [
        DateTime(2026, 11, 22),
        DateTime(2026, 11, 21),
        DateTime(2026, 6, 4),
        DateTime(2024, 1, 5),
        DateTime(2010),
      ]) {
        await fetch(answer([]), since: since, sent: sent);
      }
      expect([for (final body in sent) body['periyod']], [1, 12, 12, 60, 60]);
    });

    test('errors are not taken for prices', () async {
      await expectLater(fetch('', status: 503), throwsException);
      await expectLater(fetch('<html>Rejected</html>'), throwsException);
      await expectLater(fetch('{"errorCode":"E1"}'), throwsException);
      await expectLater(fetch('{"resultList":null}'), throwsException);
    });

    test('gets no more than six requests a minute', () async {
      var time = _now;
      final sentAt = <DateTime>[];
      final source = TefasPriceSource(
        clock: () => time,
        wait: (duration) async {
          // Requests whose turn it was are sent before time goes on.
          await Future<void>.delayed(Duration.zero);
          time = time.add(duration);
        },
        httpClient: MockClient((request) async {
          sentAt.add(time);
          return http.Response(answer([]).replaceAll('İ', 'I'), 200);
        }),
      );
      await Future.wait([
        for (var i = 0; i < 14; i++) source.fetchPrices('TTA', since: time),
      ]);
      expect(sentAt, hasLength(14));
      for (var i = 6; i < sentAt.length; i++) {
        expect(
          sentAt[i].difference(sentAt[i - 6]),
          greaterThanOrEqualTo(const Duration(minutes: 1)),
        );
      }
    });
  });

  Future<ProviderContainer> pumpBudgets(
    WidgetTester tester, {
    required List<Account> accounts,
    List<FundLot> lots = const [],
    List<FundPrice> prices = const [],
    FundPriceSource? source,
  }) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: buildMockAppOverrides(
        _now,
        accounts: accounts,
        lots: lots,
        prices: prices,
        priceSource: source,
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
    await tester.tap(find.text('Bütçeler').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return container;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Finder inCard(String text) => find.descendant(
    of: find.byType(AccountsCard),
    matching: find.textContaining(text),
  );

  testWidgets('profit is shown apart and changes no income or budget', (
    tester,
  ) async {
    final source = FakeFundPriceSource([_price(0.62)]);
    final container = await pumpBudgets(
      tester,
      accounts: [_account(100)],
      source: source,
    );
    Object flow() {
      final flow = container.read(moneyFlowProvider).value!;
      return (
        flow.earnings.fold<double>(0, (sum, i) => sum + i.amount),
        flow.spending.fold<double>(0, (sum, e) => sum + e.amount),
        [
          for (final b in container.read(budgetsWithProgressProvider).value!)
            b.currentAmount,
        ].join(' '),
      );
    }

    final before = flow();
    await container.read(fundLotRepositoryProvider).saveLot(_lot());
    await tester.pumpAndSettle();
    expect(source.requests, ['TTA']);
    expect(inCard('₺720,00'), findsWidgets);
    expect(inCard('Fon kâr/zararı +₺120,00 (%24,0)'), findsOneWidget);
    expect(inCard('21 Aralık 2026 fiyatı ₺0,620000'), findsOneWidget);
    expect(inCard('TL: ₺100,00'), findsOneWidget);
    expect(flow(), before);
    expect(
      await container.read(incomeRepositoryProvider).getIncomes(),
      isEmpty,
    );
  });

  testWidgets('an old price keeps its date, and none is not zero', (
    tester,
  ) async {
    await pumpBudgets(
      tester,
      accounts: [_account(0)],
      lots: [
        _lot(),
        _lot(id: 'b', code: 'AFO', cost: 250),
      ],
      prices: [_price(0.4, day: 11)],
      source: FakeFundPriceSource()..isOffline = true,
    );
    expect(inCard('11 Aralık 2026 fiyatı ₺0,400000'), findsOneWidget);
    expect(inCard('Fon kâr/zararı -₺100,00 (%20,0)'), findsOneWidget);
    expect(inCard('Fiyat bekleniyor, maliyet gösteriliyor'), findsOneWidget);
    expect(inCard('₺250,00'), findsOneWidget);
    expect(inCard('₺650,00'), findsWidgets);
  });

  testWidgets('a gold fund is added with the units worked out', (
    tester,
  ) async {
    final source = FakeFundPriceSource([_price(0.4, day: 21), _price(0.5)]);
    final container = await pumpBudgets(
      tester,
      accounts: [_account(800)],
      source: source,
    );
    await tap(tester, inCard('Enpara Yatırım'));
    await tap(tester, find.text('Fon veya altın ekle'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'Altın'));

    // Nothing is guessed while the code and the day are missing.
    await tap(tester, find.text('Alış günü fiyatından hesapla'));
    expect(
      find.text('Yatırılan TL eksik. Fon kodu eksik. Alış tarihi eksik.'),
      findsOneWidget,
    );
    expect(source.requests, isEmpty);
    await tap(tester, find.text('Kaydet'));
    expect(find.text('Alış tarihini seç.'), findsOneWidget);
    expect(find.text('Adedi gir ya da hesaplat.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Altın fonunun kodu'),
      'tta',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Maliyet (yatırılan TL)'),
      '300',
    );
    await tap(tester, find.text('Alış tarihi'));
    await tap(tester, find.text('Tamam'));
    await tap(tester, find.text('Alış günü fiyatından hesapla'));
    expect(
      tester
          .widget<TextFormField>(find.widgetWithText(TextFormField, 'Adet'))
          .controller!
          .text,
      '750',
    );
    await tap(tester, find.text('Kaydet'));

    final lot = (await container.read(fundLotRepositoryProvider).getLots())
        .single;
    expect(
      (lot.kind, lot.fundCode, lot.units, lot.cost, lot.paidFromBalance),
      (FundKind.gold, 'TTA', 750, 300, true),
    );
    // The old record is still there and unchanged.
    final account =
        (await container.read(accountRepositoryProvider).getAccounts()).single;
    expect(account, _account(800));
    expect(container.read(accountBalancesProvider).single.cash, 500);
  });

  testWidgets('correcting the lira leaves the funds alone', (tester) async {
    final container = await pumpBudgets(
      tester,
      accounts: [_account(800)],
      lots: [_lot(paid: true)],
      prices: [_price(0.6)],
    );
    await tap(tester, inCard('Enpara Yatırım'));
    final field = find.widgetWithText(
      TextFormField,
      'Hesaptaki TL (fonlar hariç)',
    );
    expect(tester.widget<TextFormField>(field).controller!.text, '300,00');
    await tester.enterText(field, '40');
    await tap(tester, find.text('Kaydet'));
    final balance = container.read(accountBalancesProvider).single;
    expect(balance.cash, closeTo(40, 1e-9));
    expect(balance.current, closeTo(640, 1e-9));
  });

  testWidgets('a new account can start with a fund', (tester) async {
    final container = await pumpBudgets(tester, accounts: const []);
    await tap(tester, find.byTooltip('Hesap Ekle'));
    expect(find.text('Birikim türü'), findsNothing);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Birikim'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'Altın'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'TL'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'Fon'));
    for (final (label, text) in [
      ('Fon kodu', 'IPB'),
      ('Maliyet (yatırılan TL)', '1.000'),
      ('Adet', '12,5'),
    ]) {
      await tester.enterText(find.widgetWithText(TextFormField, label), text);
    }
    await tap(tester, find.text('Alış tarihi'));
    await tap(tester, find.text('Tamam'));
    await tap(tester, find.text('Kaydet'));
    expect(find.byType(AccountFormSheet), findsNothing);

    final balance = container.read(accountBalancesProvider).single;
    expect(balance.account.kind, AccountKind.savings);
    expect(balance.cash, 0);
    expect(balance.funds.single.lot.units, 12.5);
    expect(balance.current, 1000);
  });
}
