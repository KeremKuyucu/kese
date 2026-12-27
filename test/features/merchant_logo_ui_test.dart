import 'dart:typed_data';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/theme/app_theme.dart';
import 'package:flutter_finance_tracker/data/remote/brand_logo_remote_datasource.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/merchants/merchant_logo_providers.dart';
import 'package:flutter_finance_tracker/features/merchants/widgets/merchant_logo_avatar.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_card.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_form_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_draft.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_file_picker.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/local_statement_reader.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_form_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_overrides.dart';

class _FakeFilePicker implements StatementFilePicker {
  _FakeFilePicker(this.file);
  final PickedStatementFile? file;

  @override
  Future<PickedStatementFile?> pickStatementFile() async => file;
}

class _FakeReader implements LocalStatementReader {
  _FakeReader(this.result);

  final StatementReadResult result;

  @override
  Future<StatementReadResult> read(
    PickedStatementFile file, {
    required List<Expense> expenses,
    required List<Income> incomes,
  }) async => result;
}

/// Remembers what was asked, and finds nothing.
class _RecordingLogos implements BrandLogoRemoteDataSource {
  final asked = <String>[];
  final suggestedFor = <String>[];

  @override
  Future<BrandSuggestion?> findBestBrand(String query) async {
    asked.add(query);
    return null;
  }

  @override
  Future<List<BrandSuggestion>> searchBrands(
    String query, {
    int limit = 5,
  }) async {
    suggestedFor.add(query);
    return const [];
  }
}

class _RecordingLogoRepository extends InMemoryMerchantLogoRepository {
  final saved = <String>[];

  @override
  Future<void> upsert(MerchantLogo logo) {
    saved.add(logo.normalizedKey);
    return super.upsert(logo);
  }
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
                  category: 'Market',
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
              ),
            ),
          ),
          localStatementReaderProvider.overrideWithValue(
            _FakeReader(
              StatementReadResult(
                period: 'Aralık 2026',
                bankName: 'İş Bankası',
                entryCount: 1,
                drafts: [
                  StatementDraft(
                    date: refDate,
                    description: 'Trendyol',
                    bankDescription: 'TRENDYOL.COM ISTANBUL 4016',
                    amount: 550.0,
                    category: 'Alışveriş',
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
      await tester.tap(find.text('Ekstre Yükle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dosya seçmek için dokunun'));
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

  group('a logo is looked up once the name is typed', () {
    for (final (form, label) in const [
      (ExpenseFormSheet(), 'Açıklama'),
      (SubscriptionFormSheet(), 'Servis Adı'),
    ]) {
      Future<(_RecordingLogos, _RecordingLogoRepository)> typeName(
        WidgetTester tester,
      ) async {
        tester.view.physicalSize = const Size(390, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final remote = _RecordingLogos();
        final saved = _RecordingLogoRepository();
        final container = ProviderContainer(
          overrides: buildMockAppOverrides(
            refDate,
            logoRemote: remote,
            logoRepository: saved,
          ),
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.dark(),
              locale: const Locale('tr', 'TR'),
              supportedLocales: const [Locale('tr', 'TR')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => form,
                  ),
                  child: const Text('Aç'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Aç'));
        await tester.pumpAndSettle();
        final name = find.widgetWithText(TextFormField, label);
        await tester.tap(name);
        for (final part in ['Zey', 'Zeytin', 'Zeytindalı', 'Zeytindalı Kitap']) {
          await tester.enterText(name, part);
          await tester.pumpAndSettle(const Duration(milliseconds: 300));
        }
        expect(remote.asked, isEmpty);
        expect(saved.saved, isEmpty);
        // The brands offered while typing stay.
        expect(remote.suggestedFor, contains('Zeytindalı'));
        return (remote, saved);
      }

      testWidgets('in ${form.runtimeType}', (tester) async {
        final (remote, saved) = await typeName(tester);
        await tester.tap(find.byType(TextFormField).at(1));
        await tester.pumpAndSettle();
        expect(remote.asked, hasLength(1));
        expect(saved.saved, hasLength(1));
        expect(saved.saved.single, contains('kitap'));
      });

      testWidgets('not when ${form.runtimeType} is closed', (tester) async {
        final (remote, saved) = await typeName(tester);
        await tester.tap(find.byTooltip('Kapat'));
        await tester.pumpAndSettle();
        expect(find.byType(form.runtimeType), findsNothing);
        expect(remote.asked, isEmpty);
        expect(saved.saved, isEmpty);
      });
    }
  });
}
