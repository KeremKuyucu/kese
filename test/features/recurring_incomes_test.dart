import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/features/incomes/recurring_incomes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Income income(DateTime date, {int? repeatDay, double amount = 4000}) {
    return Income(
      id: 'kyk',
      date: date,
      description: 'KYK',
      amount: amount,
      category: 'Burs',
      repeatDay: repeatDay,
      createdAt: date,
      updatedAt: date,
    );
  }

  /// Applies the plan the way the repository would.
  List<Income> apply(List<Income> incomes, DateTime today) {
    final result = {for (final item in incomes) item.id: item};
    for (final item in planRecurringIncomes(incomes, today)) {
      result[item.id] = item;
    }
    return result.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  test('adds nothing before the day and one record on the day', () {
    final first = income(DateTime(2026, 12, 6), repeatDay: 6);
    expect(planRecurringIncomes([first], DateTime(2027, 1, 5, 23)), isEmpty);

    final after = apply([first], DateTime(2027, 1, 6, 8));
    expect(after.map((i) => i.date), [
      DateTime(2026, 12, 6),
      DateTime(2027, 1, 6),
    ]);
    expect(after.map((i) => i.repeatDay), [null, 6]);
    expect(planRecurringIncomes(after, DateTime(2027, 1, 6, 9)), isEmpty);
  });

  test('catches up on months the app was not opened', () {
    final after = apply([
      income(DateTime(2026, 12, 6), repeatDay: 6),
    ], DateTime(2027, 3, 10));
    expect(after.map((i) => i.date.month), [12, 1, 2, 3]);
    expect(after.map((i) => i.id).toSet(), hasLength(4));
  });

  test('uses the last day of short months, then returns to the 31st', () {
    final after = apply([
      income(DateTime(2027, 1, 31), repeatDay: 31),
    ], DateTime(2027, 3, 31));
    expect(after.map((i) => i.date), [
      DateTime(2027, 1, 31),
      DateTime(2027, 2, 28),
      DateTime(2027, 3, 31),
    ]);
  });

  test('later months continue with the newest amount', () {
    final january = apply([
      income(DateTime(2026, 12, 6), repeatDay: 6),
    ], DateTime(2027, 1, 6));
    final raised = [january.first, january.last.copyWith(amount: 5000)];
    final february = apply(raised, DateTime(2027, 2, 6));
    expect(february.map((i) => i.amount), [4000, 5000, 5000]);
  });

  test('stopping or deleting the newest record ends the series', () {
    final january = apply([
      income(DateTime(2026, 12, 6), repeatDay: 6),
    ], DateTime(2027, 1, 6));
    final today = DateTime(2027, 6, 6);
    expect(planRecurringIncomes([january.first], today), isEmpty);
    expect(
      planRecurringIncomes([
        january.first,
        january.last.copyWith(clearRepeatDay: true),
      ], today),
      isEmpty,
    );
  });

  test('a record another device already added is kept as it is', () {
    final first = income(DateTime(2026, 12, 6), repeatDay: 6);
    final edited = apply([
      first,
    ], DateTime(2027, 1, 6)).last.copyWith(amount: 5000);
    final after = apply([first, edited], DateTime(2027, 1, 6));
    expect(after, hasLength(2));
    expect(after.last.amount, 5000);
  });
}
