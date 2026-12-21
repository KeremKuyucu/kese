import 'dart:typed_data';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/theme/app_theme.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/merchants/merchant_logo_providers.dart';
import 'package:flutter_finance_tracker/features/merchants/widgets/merchant_logo_avatar.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_card.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_form_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_extract_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_extract_service.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_form_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

class _FakeFilePicker implements StatementFilePicker {
  _FakeFilePicker(this.file);
  final PickedStatementFile? file;

  @override
  Future<PickedStatementFile?> pickStatementFile() async => file;
}

class _FakeExtractService implements StatementExtractService {
  _FakeExtractService(this.response);
  final StatementExtractResponse response;

  @override
  Future<StatementExtractResponse> extract({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? customRedactTerms,
    int redactedRegionsCount = 0,
  }) async => response;
}

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  testWidgets('MerchantLogoAvatar shows monogram for local shop and icon for generic term', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMockAppOverrides(refDate),
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: Column(
              children: [
                MerchantLogoAvatar(
                  description: 'Ahmet Usta Kasap',
                  category: 'Pazar / Market',
                ),
                MerchantLogoAvatar(
                  description: 'Eczane Vitamin & İlaç',
                  category: 'Sağlık',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final avatars = find.byType(MerchantLogoAvatar);
    expect(avatars, findsNWidgets(2));

    // Named local shop renders monogram via CustomPaint (not Icon).
    expect(
      find.descendant(of: avatars.at(0), matching: find.byType(CustomPaint)),
      findsWidgets,
    );
    expect(
      find.descendant(of: avatars.at(0), matching: find.byType(Icon)),
      findsNothing,
    );

    // Generic term renders category Icon.
    expect(
      find.descendant(of: avatars.at(1), matching: find.byType(Icon)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'ExpenseFormSheet shows live autocomplete and auto-selects category without overflow at 360x740',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildMockAppOverrides(refDate),
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('tr', 'TR'),
            supportedLocales: const [Locale('tr', 'TR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const Scaffold(body: ExpenseFormSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final descField = find.widgetWithText(TextFormField, 'Açıklama');
      await tester.tap(descField);
      await tester.enterText(descField, 'mig');
      await tester.pumpAndSettle();

      // Autocomplete suggestion appears with clean name & domain.
      expect(find.text('Migros'), findsOneWidget);
      expect(find.text('migros.com.tr'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tap suggestion -> fills Migros and selects Pazar / Market chip.
      await tester.tap(find.text('Migros'));
      await tester.pumpAndSettle();

      final marketChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Pazar / Market'),
      );
      expect(marketChip.selected, isTrue);
      expect(find.text('migros.com.tr'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'StatementImportScreen renders MerchantLogoAvatar on drafts and caches logos',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          ...buildMockAppOverrides(refDate),
          statementFilePickerProvider.overrideWithValue(
            _FakeFilePicker(
              PickedStatementFile(
                bytes: Uint8List.fromList([1, 2, 3, 4]),
                fileName: 'ekstre.pdf',
                mimeType: 'application/pdf',
              ),
            ),
          ),
          statementExtractServiceProvider.overrideWithValue(
            _FakeExtractService(
              StatementExtractResponse(
                period: '2026-12',
                expenses: [
                  ExtractedExpenseDraft(
                    date: refDate,
                    description: 'POS*TRENDYOL.COM ISTANBUL',
                    amount: 550.0,
                    category: 'Alışveriş',
                    merchantName: 'Trendyol',
                    merchantDomain: 'trendyol.com',
                  ),
                ],
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FinanceTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ekstre Yükle & Ayrıştır'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dosya seçmek için dokunun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ekstreyi Ayrıştır'));
      await tester.pumpAndSettle();

      expect(find.byType(MerchantLogoAvatar), findsWidgets);
      final cached = await container
          .read(merchantLogoRepositoryProvider)
          .getByKey('trendyol');
      expect(cached, isNotNull);
      expect(cached!.domain, 'trendyol.com');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SubscriptionCard renders MerchantLogoAvatar and SubscriptionFormSheet autocompletes brands at 360x740',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final sub = Subscription(
        id: 'sub-logo-1',
        name: 'Spotify',
        category: 'Medya & Eğlence',
        price: 59.99,
        billingCycle: BillingCycle.monthly,
        renewalDate: refDate.add(const Duration(days: 2)),
        status: SubscriptionStatus.active,
        url: 'https://spotify.com',
        createdAt: refDate,
        updatedAt: refDate,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildMockAppOverrides(refDate),
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('tr', 'TR'),
            supportedLocales: const [Locale('tr', 'TR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    SubscriptionCard(
                      subscription: sub,
                      referenceDate: refDate,
                      onMarkPaid: () {},
                      onReactivate: () {},
                      onEdit: () {},
                      onDelete: () {},
                    ),
                    const SubscriptionFormSheet(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(SubscriptionCard),
          matching: find.byType(MerchantLogoAvatar),
        ),
        findsOneWidget,
      );

      final nameField = find.widgetWithText(TextFormField, 'Servis Adı');
      await tester.ensureVisible(nameField);
      await tester.tap(nameField);
      await tester.enterText(nameField, 'spot');
      await tester.pumpAndSettle();

      expect(find.text('spotify.com'), findsOneWidget);
      await tester.tap(find.text('spotify.com'));
      await tester.pumpAndSettle();

      final urlField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Web Sitesi (Opsiyonel)'),
      );
      expect(urlField.controller?.text, 'https://spotify.com');
      expect(find.text('spotify.com'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
