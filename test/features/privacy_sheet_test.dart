import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/telemetry/telemetry_service.dart';
import 'package:flutter_finance_tracker/core/telemetry/telemetry_setting.dart';
import 'package:flutter_finance_tracker/core/theme/theme_provider.dart';
import 'package:flutter_finance_tracker/features/auth/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_overrides.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  testWidgets('telemetry can be turned off and stays off after signing out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var requests = 0;
    TelemetryService.configure(
      app: 'test_app',
      isEnabled: () => TelemetrySettingNotifier.isEnabled(prefs),
      client: MockClient((_) async {
        requests++;
        return http.Response('{}', 201);
      }),
    );
    TelemetryService.start();
    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(DateTime(2026, 12, 21)),
        sharedPreferencesProvider.overrideWithValue(prefs),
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

    await tester.tap(find.byTooltip('Tema Ayarları'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gizlilik'));
    await tester.pumpAndSettle();
    Finder tile() =>
        find.widgetWithText(SwitchListTile, 'Kullanım ve hata bilgisi gönder');
    expect(tester.widget<SwitchListTile>(tile()).value, isTrue);
    await tester.runAsync(() => TelemetryService.sendEvent('on'));
    expect(requests, 1);

    await tester.tap(tile());
    // Without waiting: the choice counts from the moment it is made.
    expect(TelemetrySettingNotifier.isEnabled(prefs), isFalse);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile()).value, isFalse);
    await tester.runAsync(() => TelemetryService.sendEvent('off'));
    expect(requests, 1);

    await tester.tap(find.byTooltip('Kapat'));
    await tester.pumpAndSettle();
    await container.read(authControllerProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(TelemetrySettingNotifier.isEnabled(prefs), isFalse);
    // What the app reads at its next start.
    await tester.runAsync(prefs.reload);
    expect(TelemetrySettingNotifier.isEnabled(prefs), isFalse);
    expect(tester.takeException(), isNull);
  });
}
