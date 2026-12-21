import 'package:flutter_finance_tracker/core/utils/cpi_calculator.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CpiCalculator', () {
    final indices = [
      const CpiIndex(period: '2026-01', indexValue: 100.0),
      const CpiIndex(period: '2026-06', indexValue: 120.0),
      const CpiIndex(period: '2026-12', indexValue: 150.0),
    ];

    test('converts nominal amount to target period real amount', () {
      final calc = CpiCalculator(indices);
      final real = calc.toRealAmount(
        nominalAmount: 1000,
        expenseDate: DateTime(2026, 1, 15),
        targetPeriod: '2026-12',
      );
      expect(real, closeTo(1500.0, 0.001));
    });

    test('defaults target period to latestPeriod', () {
      final calc = CpiCalculator(indices);
      expect(calc.latestPeriod, '2026-12');
      final real = calc.toRealAmount(
        nominalAmount: 200,
        expenseDate: DateTime(2026, 6, 10),
      );
      expect(real, closeTo(250.0, 0.001));
    });

    test('returns nominal amount unchanged for same period', () {
      final calc = CpiCalculator(indices);
      final real = calc.toRealAmount(
        nominalAmount: 450.75,
        expenseDate: DateTime(2026, 12, 5),
      );
      expect(real, closeTo(450.75, 0.001));
    });

    test('falls back to closest prior period when exact month is missing', () {
      final calc = CpiCalculator(indices);
      final real = calc.toRealAmount(
        nominalAmount: 120,
        expenseDate: DateTime(2026, 8, 12), // falls back to 2026-06 (120.0)
      );
      expect(real, closeTo(150.0, 0.001));
    });

    test('falls back to earliest period before data range', () {
      final calc = CpiCalculator(indices);
      final real = calc.toRealAmount(
        nominalAmount: 100,
        expenseDate: DateTime(2025, 10, 1), // falls back to 2026-01 (100.0)
      );
      expect(real, closeTo(150.0, 0.001));
    });

    test('handles empty indices or invalid zero values safely', () {
      final emptyCalc = CpiCalculator(const []);
      expect(emptyCalc.latestPeriod, isNull);
      expect(
        emptyCalc.toRealAmount(
          nominalAmount: 500,
          expenseDate: DateTime(2026, 1, 1),
        ),
        500,
      );

      final invalidCalc = CpiCalculator(const [
        CpiIndex(period: '2026-01', indexValue: 0),
        CpiIndex(period: '2026-12', indexValue: -10),
      ]);
      expect(
        invalidCalc.toRealAmount(
          nominalAmount: 500,
          expenseDate: DateTime(2026, 1, 1),
        ),
        500,
      );
    });
  });
}
