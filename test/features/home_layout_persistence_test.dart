import 'package:flutter_finance_tracker/core/theme/theme_provider.dart';
import 'package:flutter_finance_tracker/features/home/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'HomeLayoutNotifier persists hidden and reordered sections locally',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final firstContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      final notifier = firstContainer.read(homeLayoutProvider.notifier);
      expect(
        firstContainer.read(homeLayoutProvider).first.type,
        HomeSectionType.spendingChart,
      );

      // Hide spendingChart and move the first remaining enabled section down.
      notifier.toggleSection(HomeSectionType.spendingChart);
      notifier.reorderEnabled(0, 1);
      final expectedOrder = firstContainer
          .read(homeLayoutProvider)
          .map((e) => (e.type, e.isEnabled))
          .toList();
      firstContainer.dispose();

      // Recreate container simulating app restart using same SharedPreferences.
      final secondContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(secondContainer.dispose);
      final restoredOrder = secondContainer
          .read(homeLayoutProvider)
          .map((e) => (e.type, e.isEnabled))
          .toList();

      expect(restoredOrder, expectedOrder);
      expect(
        secondContainer
            .read(homeLayoutProvider)
            .firstWhere((e) => e.type == HomeSectionType.spendingChart)
            .isEnabled,
        isFalse,
      );
    },
  );
}
