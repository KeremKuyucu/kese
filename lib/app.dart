import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'data/providers/repository_providers.dart';
import 'data/sync/sync_service.dart';
import 'features/auth/auth_providers.dart';
import 'features/funds/fund_providers.dart';
import 'features/incomes/recurring_incomes.dart';
import 'features/notifications/notification_providers.dart';

class FinanceTrackerApp extends ConsumerStatefulWidget {
  const FinanceTrackerApp({super.key});

  @override
  ConsumerState<FinanceTrackerApp> createState() => _FinanceTrackerAppState();
}

class _FinanceTrackerAppState extends ConsumerState<FinanceTrackerApp> {
  String? _lastSyncedUserId;
  StreamSubscription<String>? _notificationTaps;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = ref.read(currentUserProvider);
      if (user != null) {
        _lastSyncedUserId = user.id;
        ref
            .read(syncControllerProvider.notifier)
            .syncSilently(scope: SyncScope.changes);
      }
      _notificationTaps = ref
          .read(notificationGatewayProvider)
          .openedRoutes
          .listen((route) => ref.read(goRouterProvider).go(route));
    });
  }

  void _onResume() {
    _refreshDate();
    ref.read(fundPriceRefresherProvider)();
    if (ref.read(currentUserProvider) != null) {
      ref.read(syncControllerProvider.notifier).refreshOnResume();
    }
  }

  /// Android can keep the app in memory for days; move "today" along with it.
  void _refreshDate() {
    final known = ref.read(nowProvider);
    if (!DateUtils.isSameDay(known, DateTime.now())) {
      ref.invalidate(nowProvider);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _notificationTaps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authUserStreamProvider, (previous, next) {
      final user = next.value;
      if (user != null && user.id != _lastSyncedUserId) {
        _lastSyncedUserId = user.id;
        ref
            .read(syncControllerProvider.notifier)
            .syncSilently(scope: SyncScope.changes);
      } else if (user == null) {
        _lastSyncedUserId = null;
      }
    });

    ref.watch(notificationCoordinatorProvider);
    ref.watch(recurringIncomesRunnerProvider);
    ref.watch(fundPriceRefresherProvider);
    final router = ref.watch(goRouterProvider);
    final themeState = ref.watch(appThemeProvider);

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final lightScheme = themeState.useDynamicColor ? lightDynamic : null;
        final darkScheme = themeState.useDynamicColor ? darkDynamic : null;

        return MaterialApp.router(
          title: 'Kese',
          debugShowCheckedModeBanner: false,
          locale: const Locale('tr', 'TR'),
          supportedLocales: const [Locale('tr', 'TR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          themeMode: themeState.mode,
          theme: AppTheme.light(dynamicScheme: lightScheme),
          darkTheme: AppTheme.dark(dynamicScheme: darkScheme),
          routerConfig: router,
        );
      },
    );
  }
}
