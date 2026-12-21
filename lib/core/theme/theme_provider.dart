import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences instance injected in `main.dart` for synchronous startup
/// hydration (returns `null` by default in tests unless overridden).
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

/// User-selectable theme preferences persisted locally.
@immutable
class AppThemeState {
  const AppThemeState({
    this.mode = ThemeMode.dark,
    this.useDynamicColor = true,
  });

  final ThemeMode mode;
  final bool useDynamicColor;

  AppThemeState copyWith({ThemeMode? mode, bool? useDynamicColor}) {
    return AppThemeState(
      mode: mode ?? this.mode,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AppThemeState &&
            other.mode == mode &&
            other.useDynamicColor == useDynamicColor);
  }

  @override
  int get hashCode => Object.hash(mode, useDynamicColor);
}

class AppThemeNotifier extends Notifier<AppThemeState> {
  static const String _modeKey = 'app_theme_mode';
  static const String _dynamicColorKey = 'app_theme_use_dynamic_color';

  SharedPreferences? get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppThemeState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final rawMode = prefs?.getString(_modeKey);
    final mode = switch (rawMode) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    final useDynamicColor = prefs?.getBool(_dynamicColorKey) ?? true;
    return AppThemeState(mode: mode, useDynamicColor: useDynamicColor);
  }

  void setDark() {
    state = state.copyWith(mode: ThemeMode.dark);
    _prefs?.setString(_modeKey, 'dark');
  }

  void setLight() {
    state = state.copyWith(mode: ThemeMode.light);
    _prefs?.setString(_modeKey, 'light');
  }

  void setSystem() {
    state = state.copyWith(mode: ThemeMode.system);
    _prefs?.setString(_modeKey, 'system');
  }

  void toggleDynamicColor() {
    final next = !state.useDynamicColor;
    state = state.copyWith(useDynamicColor: next);
    _prefs?.setBool(_dynamicColorKey, next);
  }
}

final appThemeProvider = NotifierProvider<AppThemeNotifier, AppThemeState>(
  AppThemeNotifier.new,
);
