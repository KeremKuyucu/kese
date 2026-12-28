import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_provider.dart';
import '../../data/providers/repository_providers.dart';
import '../auth/auth_providers.dart';
import 'notification_gateway.dart';
import 'notification_planner.dart';

/// Overridden in `main.dart` with the real device gateway.
final notificationGatewayProvider = Provider<NotificationGateway>(
  (ref) => const NoopNotificationGateway(),
);

@immutable
class NotificationSettings {
  const NotificationSettings({
    this.renewalReminders = true,
    this.daysBefore = 1,
    this.statementReminders = true,
    this.statementWeekly = false,
  });

  final bool renewalReminders;
  final int daysBefore;
  final bool statementReminders;

  /// Every week instead of every month.
  final bool statementWeekly;

  bool get anyEnabled => renewalReminders || statementReminders;
}

class NotificationSettingsNotifier extends Notifier<NotificationSettings> {
  static const String _renewalsKey = 'notif_renewals';
  static const String _daysKey = 'notif_days_before';
  static const String _statementKey = 'notif_statement';
  static const String _weeklyKey = 'notif_statement_weekly';

  @override
  NotificationSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return NotificationSettings(
      renewalReminders: prefs?.getBool(_renewalsKey) ?? true,
      daysBefore: prefs?.getInt(_daysKey) ?? 1,
      statementReminders: prefs?.getBool(_statementKey) ?? true,
      statementWeekly: prefs?.getBool(_weeklyKey) ?? false,
    );
  }

  void update({
    bool? renewalReminders,
    int? daysBefore,
    bool? statementReminders,
    bool? statementWeekly,
  }) {
    state = NotificationSettings(
      renewalReminders: renewalReminders ?? state.renewalReminders,
      daysBefore: daysBefore ?? state.daysBefore,
      statementReminders: statementReminders ?? state.statementReminders,
      statementWeekly: statementWeekly ?? state.statementWeekly,
    );
    ref.read(sharedPreferencesProvider)
      ?..setBool(_renewalsKey, state.renewalReminders)
      ..setInt(_daysKey, state.daysBefore)
      ..setBool(_statementKey, state.statementReminders)
      ..setBool(_weeklyKey, state.statementWeekly);
  }
}

final notificationSettingsProvider =
    NotifierProvider<NotificationSettingsNotifier, NotificationSettings>(
      NotificationSettingsNotifier.new,
    );

/// Keeps device notifications in step with subscriptions, settings and
/// sign-in state. Watched once from the app root.
final notificationCoordinatorProvider = Provider<void>((ref) {
  const askedKey = 'notif_permission_asked';
  final gateway = ref.watch(notificationGatewayProvider);
  final prefs = ref.watch(sharedPreferencesProvider);

  // Reminder updates run one after another so an older plan can't finish last.
  var queue = Future<void>.value();
  void enqueue(Future<void> Function() task) {
    queue = queue.then((_) => task()).catchError((Object error) {
      debugPrint('Bildirim güncellenemedi: $error');
    });
  }

  void updateReminders() {
    final settings = ref.read(notificationSettingsProvider);
    final subscriptions = ref.read(subscriptionsStreamProvider).value;
    final signedIn = ref.read(currentUserProvider) != null;
    if (signedIn && subscriptions == null) {
      return;
    }
    final now = ref.read(nowProvider);
    final reminders = [
      if (signedIn && settings.renewalReminders)
        ...planRenewalReminders(
          subscriptions: subscriptions!,
          daysBefore: settings.daysBefore,
          now: now,
        ),
      if (signedIn && settings.statementReminders)
        ...planStatementReminders(weekly: settings.statementWeekly, now: now),
    ];
    enqueue(() => gateway.replaceReminders(reminders));
  }

  void askPermissionOnce() {
    if (ref.read(currentUserProvider) == null ||
        !ref.read(notificationSettingsProvider).anyEnabled ||
        prefs == null ||
        (prefs.getBool(askedKey) ?? false)) {
      return;
    }
    prefs.setBool(askedKey, true);
    // Reminders can be scheduled before the user answers.
    gateway.requestPermission().then<void>((_) {}).catchError((Object error) {
      debugPrint('Bildirim izni istenemedi: $error');
    });
  }

  ref.listen(currentUserProvider, (_, _) {
    askPermissionOnce();
    updateReminders();
  }, fireImmediately: true);
  ref.listen(subscriptionsStreamProvider, (_, _) => updateReminders());
  ref.listen(notificationSettingsProvider, (_, _) => updateReminders());
  // Only a few are planned ahead, and the app may stay in memory for weeks.
  ref.listen(nowProvider, (_, _) => updateReminders());
});
