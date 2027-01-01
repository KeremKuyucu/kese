import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config/supabase_config.dart';
import 'core/telemetry/telemetry_service.dart';
import 'core/telemetry/telemetry_setting.dart';
import 'core/theme/theme_provider.dart';
import 'features/notifications/notification_gateway.dart';
import 'features/notifications/notification_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Not read before TelemetryService.start.
  late final SharedPreferences prefs;
  TelemetryService.configure(
    app: 'kese',
    isEnabled: () => TelemetrySettingNotifier.isEnabled(prefs),
    userId: () => Supabase.instance.client.auth.currentUser?.id,
    // Error messages can contain amounts and merchants.
    sendErrorText: false,
  );
  TelemetryService.captureErrors();
  await initializeDateFormatting('tr_TR');
  prefs = await SharedPreferences.getInstance();
  TelemetryService.start();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );
  unawaited(TelemetryService.appOpened());
  final notifications = await createNotificationGateway();
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationGatewayProvider.overrideWithValue(notifications),
      ],
      child: const FinanceTrackerApp(),
    ),
  );
}
