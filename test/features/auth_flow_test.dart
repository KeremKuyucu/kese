import 'package:flutter/services.dart';
import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/theme/theme_provider.dart';
import 'package:flutter_finance_tracker/features/auth/login_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_overrides.dart';

class _FailingAuthService extends FakeAuthService {
  @override
  Future<void> signInWithGoogle() async =>
      throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
}

void main() {
  final refDate = DateTime(2026, 12, 21);

  Future<void> pumpApp(
    WidgetTester tester,
    FakeAuthService auth,
    Map<String, Object> saved,
  ) async {
    SharedPreferences.setMockInitialValues(saved);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...buildMockAppOverrides(refDate, authService: auth),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  testWidgets(
    'Introduction at 360x740 ends with Google sign-in and is not repeated after signing out',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeAuth = FakeAuthService(initialUser: null);
      addTearDown(fakeAuth.dispose);

      await pumpApp(tester, fakeAuth, {});

      for (final title in [
        'Paran nereye gidiyor,\nartık belli',
        'Ekstreni seç, Kese okusun',
        'Zam mı geldi,\nçok mu harcadın?',
      ]) {
        expect(find.text(title), findsOneWidget);
        expect(find.text('Google ile Giriş Yap'), findsNothing);
        await tester.tap(find.text('Devam'));
        await tester.pumpAndSettle();
      }

      expect(find.text('Kese\'ye hoş geldin'), findsOneWidget);
      expect(find.text('Google ile Giriş Yap'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Google ile Giriş Yap'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Ana Sayfa'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Sign out from Home AppBar menu
      await tester.tap(find.byTooltip('Tema Ayarları'));
      await tester.pumpAndSettle();
      expect(find.text('Çıkış Yap'), findsOneWidget);
      await tester.tap(find.text('Çıkış Yap'));
      await tester.pumpAndSettle();

      expect(fakeAuth.currentUser, isNull);
      expect(find.text('Kese\'ye hoş geldin'), findsOneWidget);
      expect(find.text('Google ile Giriş Yap'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Introduction can be skipped, and back returns to it', (
    tester,
  ) async {
    final fakeAuth = FakeAuthService();
    addTearDown(fakeAuth.dispose);
    await pumpApp(tester, fakeAuth, {});

    await tester.tap(find.text('Atla'));
    await tester.pumpAndSettle();
    expect(find.text('Google ile Giriş Yap'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Zam mı geldi,\nçok mu harcadın?'), findsOneWidget);
  });

  testWidgets('Once seen, the app opens at sign-in with the privacy choice', (
    tester,
  ) async {
    final fakeAuth = FakeAuthService();
    addTearDown(fakeAuth.dispose);
    await pumpApp(tester, fakeAuth, {LoginScreen.introSeenKey: true});

    expect(find.text('Google ile Giriş Yap'), findsOneWidget);
    await tester.tap(find.text('Gizlilik'));
    await tester.pumpAndSettle();
    expect(find.text('Kullanım ve hata bilgisi gönder'), findsOneWidget);
  });

  testWidgets('A failed sign-in is explained without technical details', (
    tester,
  ) async {
    final fakeAuth = _FailingAuthService();
    addTearDown(fakeAuth.dispose);
    await pumpApp(tester, fakeAuth, {LoginScreen.introSeenKey: true});

    await tester.tap(find.text('Google ile Giriş Yap'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google açılamadı.'), findsOneWidget);
    expect(find.textContaining('PlatformException'), findsNothing);
    expect(find.text('Google ile Giriş Yap'), findsOneWidget);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(320, 568), 2.0),
    (Size(740, 360), 1.0),
  ]) {
    testWidgets('Introduction fits $size at text size $scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final fakeAuth = FakeAuthService();
      addTearDown(fakeAuth.dispose);
      await pumpApp(tester, fakeAuth, {});

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Devam'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Google ile Giriş Yap').hitTestable(), findsOneWidget);
    });
  }
}
