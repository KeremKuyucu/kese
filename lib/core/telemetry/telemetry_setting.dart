import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/theme_provider.dart';

/// Whether app opens and errors are reported to the developer.
class TelemetrySettingNotifier extends Notifier<bool> {
  static const String _key = 'telemetry_enabled';

  /// Also read by `main.dart`, which reports errors before any provider exists.
  static bool isEnabled(SharedPreferences? prefs) =>
      prefs?.getBool(_key) ?? true;

  @override
  bool build() => isEnabled(ref.watch(sharedPreferencesProvider));

  void setEnabled(bool value) {
    state = value;
    ref.read(sharedPreferencesProvider)?.setBool(_key, value);
  }
}

final telemetrySettingProvider =
    NotifierProvider<TelemetrySettingNotifier, bool>(
      TelemetrySettingNotifier.new,
    );
