import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Stateless Material 3 haptic feedback helper.
///
/// No-ops gracefully on web and desktop platforms and swallows platform
/// channel exceptions so unsupported hosts or widget tests never fail.
abstract final class AppHaptics {
  static bool get _isMobilePlatform {
    if (kIsWeb) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  static void _invoke(Future<void> Function() action) {
    if (!_isMobilePlatform) {
      return;
    }
    try {
      unawaited(action().catchError((Object _) {}));
    } catch (_) {
      // Ignore synchronous platform channel errors on unsupported hosts.
    }
  }

  /// Tab/navigation switches, chip/filter selection, segmented buttons, toggles.
  static void selection() => _invoke(HapticFeedback.selectionClick);

  /// FAB tap, opening modals/bottom sheets, secondary actions.
  static void light() => _invoke(HapticFeedback.lightImpact);

  /// Saving forms, submissions, confirmations (e.g. mark paid, reactivate).
  static void medium() => _invoke(HapticFeedback.mediumImpact);

  /// Deletions, swipe-to-delete threshold, irreversible/destructive actions.
  ///
  /// Uses [HapticFeedback.vibrate] (`LONG_PRESS`) on Android because
  /// [HapticFeedback.heavyImpact] (`CONTEXT_CLICK`) is silent or imperceptible
  /// on many Android devices.
  static void heavy() => _invoke(
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? HapticFeedback.vibrate
        : HapticFeedback.heavyImpact,
  );
}
