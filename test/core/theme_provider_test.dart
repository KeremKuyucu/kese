import 'package:flutter_finance_tracker/core/theme/theme_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('AppThemeNotifier persists theme mode and dynamic color locally', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final firstContainer = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    expect(firstContainer.read(appThemeProvider).mode, ThemeMode.dark);
    expect(firstContainer.read(appThemeProvider).useDynamicColor, isTrue);

    firstContainer.read(appThemeProvider.notifier).setLight();
    firstContainer.read(appThemeProvider.notifier).toggleDynamicColor();
    firstContainer.dispose();

    // Recreate container simulating app restart using same SharedPreferences
    final secondContainer = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(secondContainer.dispose);
    expect(secondContainer.read(appThemeProvider).mode, ThemeMode.light);
    expect(secondContainer.read(appThemeProvider).useDynamicColor, isFalse);

    secondContainer.read(appThemeProvider.notifier).setSystem();
    expect(prefs.getString('app_theme_mode'), 'system');
  });
}
