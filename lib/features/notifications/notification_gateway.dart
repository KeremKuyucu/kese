import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'notification_planner.dart';

/// Device notification access, replaceable in tests.
abstract class NotificationGateway {
  /// Routes of notifications the user tapped, including the one that launched
  /// the app.
  Stream<String> get openedRoutes;

  /// Asks for permission when needed. Returns whether notifications may show.
  Future<bool> requestPermission();

  /// Replaces every previously scheduled reminder with [reminders].
  Future<void> replaceReminders(List<ScheduledReminder> reminders);

  Future<void> showBudgetAlert(BudgetAlert alert);
}

/// Used where notifications are unavailable (web, tests).
class NoopNotificationGateway implements NotificationGateway {
  const NoopNotificationGateway();

  @override
  Stream<String> get openedRoutes => const Stream.empty();

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> replaceReminders(List<ScheduledReminder> reminders) async {}

  @override
  Future<void> showBudgetAlert(BudgetAlert alert) async {}
}

class AndroidNotificationGateway implements NotificationGateway {
  AndroidNotificationGateway._(this._plugin);

  static const String subscriptionsRoute = '/subscriptions';
  static const String budgetsRoute = '/budgets';

  static const NotificationDetails _renewalDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'subscription_renewals',
      'Abonelik yenilemeleri',
      channelDescription: 'Yaklaşan abonelik ödemeleri',
    ),
  );
  static const NotificationDetails _budgetDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'budget_alerts',
      'Bütçe uyarıları',
      channelDescription: 'Bütçe limitine yaklaşınca haber verir',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  final FlutterLocalNotificationsPlugin _plugin;

  // Single-subscription so a launch tap waits until the app listens.
  final StreamController<String> _opened = StreamController<String>();

  static Future<AndroidNotificationGateway> create() async {
    // The full database is needed for alias names some devices report.
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    }

    final plugin = FlutterLocalNotificationsPlugin();
    final gateway = AndroidNotificationGateway._(plugin);
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_kese'),
      ),
      onDidReceiveNotificationResponse: (response) =>
          gateway._open(response.payload),
    );
    final launch = await plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      gateway._open(launch!.notificationResponse?.payload);
    }
    return gateway;
  }

  void _open(String? route) {
    if (route != null) {
      _opened.add(route);
    }
  }

  @override
  Stream<String> get openedRoutes => _opened.stream;

  @override
  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> replaceReminders(List<ScheduledReminder> reminders) async {
    await _plugin.cancelAllPendingNotifications();
    final now = tz.TZDateTime.now(tz.local);
    for (var i = 0; i < reminders.length; i++) {
      final item = reminders[i];
      final when = tz.TZDateTime(
        tz.local,
        item.when.year,
        item.when.month,
        item.when.day,
        item.when.hour,
      );
      if (!when.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: i,
        title: item.title,
        body: item.body,
        scheduledDate: when,
        notificationDetails: _renewalDetails,
        // Inexact alarms need no special permission; a few minutes don't matter.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: subscriptionsRoute,
      );
    }
  }

  @override
  Future<void> showBudgetAlert(BudgetAlert alert) {
    return _plugin.show(
      // Kept clear of the small sequential reminder ids.
      id: 0x40000000 | (alert.key.hashCode & 0x3FFFFFFF),
      title: alert.title,
      body: alert.body,
      notificationDetails: _budgetDetails,
      payload: budgetsRoute,
    );
  }
}

/// Creates the gateway for this platform. Notification problems must never
/// prevent the app from starting.
Future<NotificationGateway> createNotificationGateway() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return const NoopNotificationGateway();
  }
  try {
    return await AndroidNotificationGateway.create();
  } catch (error) {
    debugPrint('Bildirimler başlatılamadı: $error');
    return const NoopNotificationGateway();
  }
}
