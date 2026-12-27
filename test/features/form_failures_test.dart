import 'dart:async';

import 'package:flutter_finance_tracker/core/theme/app_theme.dart';
import 'package:flutter_finance_tracker/features/subscriptions/subscription_link_providers.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_link_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_fixtures.dart';
import '../helpers/test_overrides.dart';

class _SlowLinker implements SubscriptionLinker {
  final done = Completer<void>();

  @override
  Future<void> link(Iterable<SubscriptionLinkSuggestion> links) => done.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() => initializeDateFormatting('tr_TR'));

  /// Opens [sheet] over a page named "Alt sayfa", which has a page below it.
  Future<void> pumpSheet(
    WidgetTester tester,
    Widget sheet, {
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...buildMockAppOverrides(refDate), ...extra],
        child: MaterialApp(
          navigatorKey: navigator,
          theme: AppTheme.dark(),
          locale: const Locale('tr', 'TR'),
          supportedLocales: const [Locale('tr', 'TR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('İlk sayfa')),
        ),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Alt sayfa')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(
      showModalBottomSheet<void>(
        context: tester.element(find.text('Alt sayfa')),
        isScrollControlled: true,
        builder: (_) => sheet,
      ),
    );
    await tester.pumpAndSettle();
  }


  group('closing the link sheet while it saves leaves the page open', () {
    for (final isStillClosing in [false, true]) {
      testWidgets(isStillClosing ? 'as it slides away' : 'once it is gone', (
        tester,
      ) async {
        final linker = _SlowLinker();
        await pumpSheet(
          tester,
          const SubscriptionLinkSheet(),
          extra: [
            subscriptionLinkerProvider.overrideWithValue(linker),
            subscriptionLinkSuggestionsProvider.overrideWithValue([
              SubscriptionLinkSuggestion(
                expense: TestFixtures.expenses(refDate).first,
                subscription: TestFixtures.subscriptions(refDate).first,
              ),
            ]),
          ],
        );
        await tester.tap(find.text('1 harcamayı eşleştir'));
        await tester.pump();
        await tester.tap(find.byTooltip('Kapat'));
        await tester.pump();
        if (isStillClosing) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.byType(SubscriptionLinkSheet), findsOneWidget);
        } else {
          await tester.pumpAndSettle();
          expect(find.byType(SubscriptionLinkSheet), findsNothing);
        }
        linker.done.complete();
        await tester.pumpAndSettle();
        expect(find.byType(SubscriptionLinkSheet), findsNothing);
        expect(find.text('Alt sayfa'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
