import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/features/transactions/money_flow.dart';
import 'package:flutter_finance_tracker/features/transactions/refund_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 30);

  Expense paid(
    String name,
    double amount,
    int day, {
    String? bank,
    String category = 'Eğlence',
  }) => Expense(
    id: '$name-$day',
    date: DateTime(2026, 12, day),
    description: name,
    amount: amount,
    category: category,
    subcategory: 'Grup',
    bankDescription: bank,
    createdAt: now,
    updatedAt: now,
  );

  Income back(double amount, int day, {String name = 'x', String? bank}) =>
      Income(
        id: '$amount-$day',
        date: DateTime(2026, 12, day),
        description: name,
        amount: amount,
        category: 'İade',
        bankDescription: bank,
        createdAt: now,
        updatedAt: now,
      );

  Income cashback(double amount, int day, String title, String rate) => back(
    amount,
    day,
    bank: '$title-Cashback ile anında $rate nakit kazandın.',
  );

  Map<String, String> match(List<Expense> expenses, List<Income> refunds) =>
      matchRefunds(expenses, refunds).map((id, e) => MapEntry(id, e.id));

  test('a campaign that names no shop is matched by its percentage', () {
    final expenses = [
      paid('Spotify', 60, 22, bank: 'Spotify-Spotify P1'),
      paid('Oyun', 90, 22, bank: 'Play Store-Google Oyun'),
    ];
    final refunds = [cashback(30, 22, 'Platform Cashback', '%50')];
    expect(match(expenses, refunds), {'30.0-22': 'Spotify-22'});

    final flow = MoneyFlow.from(expenses, refunds);
    expect(flow.refundedByExpense, {'Spotify-22': 30});
    expect(
      (flow.refunds.single.category, flow.refunds.single.subcategory),
      ('Eğlence', 'Grup'),
    );
  });

  test('two cashbacks can belong to one purchase, also above the limit', () {
    final expenses = [
      paid('Claude', 999.99, 25, bank: 'Claude-Google Claude'),
      // Same day, but paid with the card of another bank.
      paid('Market', 999.99, 25, bank: 'MARKET ANKARA 1517'),
    ];
    final refunds = [
      cashback(195.01, 25, 'Yapay Zeka Cashback', '%25'),
      cashback(9.99, 25, '10. Yıl Cashback', '%1'),
    ];
    final flow = MoneyFlow.from(expenses, refunds);
    expect(flow.refundedByExpense.keys, ['Claude-25']);
    expect(flow.refundedByExpense['Claude-25'], closeTo(205, 0.001));
  });

  test('a cashback of a shop stays with that shop', () {
    final expenses = [
      paid('Cloudflare', 441.90, 18, bank: 'Cloudflare-CLOUDFLARE'),
      // Entered by hand, so the store it was bought in is not known.
      paid('Proton Pass', 1362.80, 18),
      paid('YouTube', 79.99, 23, bank: 'YouTube-Google YouTube'),
      paid('Müzik', 61.99, 5, bank: 'Play Store-Google Müzik'),
      paid('Film', 50, 5, bank: 'Play Store-Google Film'),
    ];
    expect(
      match(expenses, [
        cashback(50, 18, 'Play Store', '%25'),
        cashback(50, 23, 'YouTube', '50 TL'),
        cashback(12.5, 5, 'Play Store', '%25'),
        cashback(15.49, 5, 'Play Store', '%25'),
      ]),
      {
        '50.0-18': 'Proton Pass-18',
        '50.0-23': 'YouTube-23',
        '12.5-5': 'Film-5',
        '15.49-5': 'Müzik-5',
      },
    );
  });

  test('an unclear cashback is not put on any purchase', () {
    final expenses = [
      paid('A', 800, 10, bank: 'A-A'),
      paid('B', 900, 10, bank: 'B-B'),
    ];
    expect(match(expenses, [cashback(100, 10, 'X Cashback', '%25')]), isEmpty);
    // Bought afterwards, or days earlier.
    expect(match(expenses, [cashback(200, 9, 'X Cashback', '%25')]), isEmpty);
    expect(match(expenses, [cashback(200, 14, 'X Cashback', '%25')]), isEmpty);
  });

  test('a refund finds its shop weeks later, preferring the same amount', () {
    final expenses = [
      paid('Mavi Kitap', 390.14, 1),
      paid('Mavi Kitap', 120, 8),
      paid('Kafe', 390.14, 9),
    ];
    expect(match(expenses, [back(390.14, 28, name: 'İade (MAVI KITAP)')]), {
      '390.14-28': 'Mavi Kitap-1',
    });
    expect(match(expenses, [back(20, 28, name: 'Mavi Kitap cashback')]), {
      '20.0-28': 'Mavi Kitap-8',
    });
    // More came back than was paid there.
    expect(match(expenses, [back(500, 28, name: 'Mavi Kitap')]), isEmpty);
  });

  test('a refund that fits two purchases equally stays on its own', () {
    // The shop is named, but nothing says which of the two came back.
    final sameShop = [paid('Kafe', 50, 9), paid('Kafe', 80, 9)];
    expect(sameShop.map((e) => e.id).toSet(), hasLength(1));
    final expenses = [
      sameShop.first,
      Expense(
        id: 'other',
        date: sameShop.last.date,
        description: 'Kafe',
        amount: 80,
        category: 'Eğlence',
        createdAt: now,
        updatedAt: now,
      ),
    ];
    final refund = back(20, 12, name: 'Kafe iade');
    expect(match(expenses, [refund]), isEmpty);
    expect(match(expenses.reversed.toList(), [refund]), isEmpty);

    // Two shops, one percentage.
    final shops = [
      paid('A', 100, 10, bank: 'A-A'),
      paid('B', 100, 10, bank: 'B-B'),
    ];
    expect(match(shops, [cashback(25, 10, 'X Cashback', '%25')]), isEmpty);
    // It does not go to a third one that merely is of the same day either.
    expect(
      match(
        [...shops, paid('C', 900, 11, bank: 'C-C')],
        [cashback(25, 11, 'X Cashback', '%25')],
      ),
      isEmpty,
    );
  });

  test('of two purchases that are the same, each gets one refund', () {
    Expense coffee(String id) => Expense(
      id: id,
      date: DateTime(2026, 12, 9),
      description: 'Kafe',
      amount: 50,
      category: 'Eğlence',
      createdAt: now,
      updatedAt: now,
    );
    expect(
      match(
        [coffee('a'), coffee('b')],
        [back(50, 12, name: 'Kafe iade'), back(50, 13, name: 'Kafe iade')],
      ),
      {'50.0-12': 'a', '50.0-13': 'b'},
    );
  });
}
