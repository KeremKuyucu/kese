import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_provider.dart';
import '../../data/providers/repository_providers.dart';
import '../auth/auth_providers.dart';
import '../budgets/budgets_providers.dart';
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
    this.budgetAlerts = true,
  });

  final bool renewalReminders;
  final int daysBefore;
  final bool budgetAlerts;

  bool get anyEnabled => renewalReminders || budgetAlerts;
}

class NotificationSettingsNotifier extends Notifier<NotificationSettings> {
  static const String _renewalsKey = 'notif_renewals';
  static const String _daysKey = 'notif_days_before';
  static const String _budgetsKey = 'notif_budgets';

  @override
  NotificationSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return NotificationSettings(
      renewalReminders: prefs?.getBool(_renewalsKey) ?? true,
      daysBefore: prefs?.getInt(_daysKey) ?? 1,
      budgetAlerts: prefs?.getBool(_budgetsKey) ?? true,
    );
  }

  void update({bool? renewalReminders, int? daysBefore, bool? budgetAlerts}) {
    state = NotificationSettings(
      renewalReminders: renewalReminders ?? state.renewalReminders,
      daysBefore: daysBefore ?? state.daysBefore,
      budgetAlerts: budgetAlerts ?? state.budgetAlerts,
    );
    ref.read(sharedPreferencesProvider)
      ?..setBool(_renewalsKey, state.renewalReminders)
      ..setInt(_daysKey, state.daysBefore)
      ..setBool(_budgetsKey, state.budgetAlerts);
  }
}

final notificationSettingsProvider =
    NotifierProvider<NotificationSettingsNotifier, NotificationSettings>(
      NotificationSettingsNotifier.new,
    );

/// Keeps device notifications in step with subscriptions, budgets, settings
/// and sign-in state. Watched once from the app root.
final notificationCoordinatorProvider = Provider<void>((ref) {
  const askedKey = 'notif_permission_asked';
  const sentKey = 'notif_budget_alerts_sent';
  final gateway = ref.watch(notificationGatewayProvider);
  final prefs = ref.watch(sharedPreferencesProvider);

  // Reminder updates run one after another so an older plan can't finish last.
  var queue = Future<void>.value();
  void enqueue(Future<void> Function() task) {
    queue = queue.then((_) => task()).catchError((Object error) {
      debugPrint('Bildirim güncellenemedi: $error');
    });
  }

  // Alerts wait for the permission answer. Reminders do not, since they can be
  // scheduled before the user responds.
  Future<void> permissionAnswer = Future<void>.value();
  final handledAlerts = {...?prefs?.getStringList(sentKey)};

  void updateReminders() {
    final settings = ref.read(notificationSettingsProvider);
    final subscriptions = ref.read(subscriptionsStreamProvider).value;
    final signedIn = ref.read(currentUserProvider) != null;
    if (signedIn && subscriptions == null) {
      return;
    }
    final reminders = signedIn && settings.renewalReminders
        ? planRenewalReminders(
            subscriptions: subscriptions!,
            daysBefore: settings.daysBefore,
            now: ref.read(nowProvider),
          )
        : const <ScheduledReminder>[];
    enqueue(() => gateway.replaceReminders(reminders));
  }

  Future<void> showAlert(BudgetAlert alert) async {
    try {
      await permissionAnswer;
      await gateway.showBudgetAlert(alert);
      // Remembered only once shown, so an interrupted alert is retried later.
      await prefs?.setStringList(sentKey, [
        ...?prefs.getStringList(sentKey),
        alert.key,
      ]);
    } catch (error) {
      debugPrint('Bütçe uyarısı gösterilemedi: $error');
    }
  }

  void updateBudgetAlerts() {
    final budgets = ref.read(budgetsWithProgressProvider).value;
    if (budgets == null ||
        !ref.read(notificationSettingsProvider).budgetAlerts ||
        ref.read(currentUserProvider) == null) {
      return;
    }
    for (final alert in planBudgetAlerts(budgets)) {
      if (!handledAlerts.add(alert.key)) continue;
      showAlert(alert);
    }
  }

  void askPermissionOnce() {
    if (ref.read(currentUserProvider) == null ||
        !ref.read(notificationSettingsProvider).anyEnabled ||
        prefs == null ||
        (prefs.getBool(askedKey) ?? false)) {
      return;
    }
    prefs.setBool(askedKey, true);
    permissionAnswer = gateway
        .requestPermission()
        .then<void>((_) {})
        .catchError((Object error) {
          debugPrint('Bildirim izni istenemedi: $error');
        });
  }

  ref.listen(currentUserProvider, (_, _) {
    askPermissionOnce();
    updateReminders();
    updateBudgetAlerts();
  }, fireImmediately: true);
  ref.listen(subscriptionsStreamProvider, (_, _) => updateReminders());
  ref.listen(budgetsWithProgressProvider, (_, _) => updateBudgetAlerts());
  ref.listen(notificationSettingsProvider, (_, _) {
    updateReminders();
    updateBudgetAlerts();
  });
});
