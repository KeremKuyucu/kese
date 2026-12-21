import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  testWidgets(
    'Unauthenticated user sees LoginScreen at 360x740 and transitions to Home on Google sign-in',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeAuth = FakeAuthService(initialUser: null);
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildMockAppOverrides(refDate, authService: fakeAuth),
          child: const FinanceTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kese'), findsOneWidget);
      expect(find.text('Finans Takip'), findsNothing);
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
      expect(find.text('Kese'), findsOneWidget);
      expect(find.text('Finans Takip'), findsNothing);
      expect(find.text('Google ile Giriş Yap'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
