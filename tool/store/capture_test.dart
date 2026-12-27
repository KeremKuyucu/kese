// Mağaza görselleri için uygulamanın GERÇEK ekranlarını çeker.
//
//   flutter test tool/store/capture_test.dart
//
// Telefon veya emülatör gerekmez. Bütün kayıtlar aşağıda uydurulmuştur;
// kişi, banka hesabı veya gerçek abonelik adı içermez.
// Çıktı: build/store/shots/*.png ve rects_*.json
// Sahneler: --dart-define=SCENES=home,records,import
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/router/app_router.dart';
import 'package:flutter_finance_tracker/core/theme/theme_provider.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/data/remote/brand_logo_remote_datasource.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/auth/auth_providers.dart';
import 'package:flutter_finance_tracker/features/auth/auth_service.dart';
import 'package:flutter_finance_tracker/features/merchants/merchant_logo_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_draft.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_file_picker.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/local_statement_reader.dart';

import '../../test/helpers/in_memory_repositories.dart';
import '../../test/helpers/test_overrides.dart';

const _scenes =
    String.fromEnvironment('SCENES', defaultValue: 'home,records,import');
const _size = Size(400, 860);
const _ratio = 3.0;
final _root = GlobalKey();
final _rects = <String, Map<String, List<List<double>>>>{};

// ------------------------------------------------------------------ veri

final _today = DateTime(2026, 12, 21);

DateTime _day(int monthsAgo, int day) =>
    DateTime(_today.year, _today.month - monthsAgo, day, 12);

int _id = 0;

Expense _expense(DateTime date, String description, double amount,
        String category, {String? installment}) =>
    Expense(
      id: 'e${_id++}',
      date: date,
      description: description,
      amount: amount,
      category: category,
      installment: installment,
      createdAt: date,
      updatedAt: date,
      isSynced: true,
    );

/// Bu ayın ve geçen ayın sonu tek tek, öncesi analiz grafiği için aylık özet.
List<Expense> _expenses() => [
      _expense(_day(0, 21), 'Haftalık market', 1485.40, 'Market'),
      _expense(_day(0, 21), 'Kahve', 215, 'Yeme-İçme'),
      _expense(_day(0, 20), 'Kulaklık', 1250, 'Teknoloji', installment: '3/6'),
      _expense(_day(0, 19), 'Akşam yemeği', 860, 'Yeme-İçme'),
      _expense(_day(0, 17), 'Aylık ulaşım kartı', 1570, 'Ulaşım'),
      _expense(_day(0, 15), 'Kışlık mont', 2960, 'Giyim', installment: '2/4'),
      _expense(_day(0, 13), 'Su faturası', 342.75, 'Fatura'),
      _expense(_day(0, 11), 'Telefon faturası', 519.90, 'Fatura'),
      _expense(_day(0, 9), 'Kitaplar', 640, 'Eğitim'),
      _expense(_day(0, 7), 'Eczane', 495.20, 'Sağlık'),
      _expense(_day(0, 5), 'Haftalık market', 1720.60, 'Market'),
      _expense(_day(0, 3), 'Sinema', 460, 'Eğlence'),
      _expense(_day(0, 1), 'Spor salonu', 1200, 'Spor'),
      _expense(_day(1, 29), 'Elektrik faturası', 685.40, 'Fatura'),
      _expense(_day(1, 27), 'Restoran', 1350, 'Yeme-İçme'),
      _expense(_day(1, 25), 'Haftalık market', 1420.30, 'Market'),
      _expense(_day(1, 23), 'Yakıt', 1650, 'Ulaşım'),
      for (var m = 1; m <= 12; m++) ...[
        _expense(_day(m, 20), 'Kulaklık', m < 4 ? 1250 : 420, 'Teknoloji'),
        _expense(_day(m, 16), 'Haftalık market', 3950 - m * 120.0, 'Market'),
        _expense(
            _day(m, 12), 'Yeme içme', 2100 + (m * 37 % 5) * 260.0, 'Yeme-İçme'),
        _expense(
            _day(m, 8), 'Faturalar', 1580 + (m * 13 % 4) * 190.0, 'Fatura'),
        _expense(_day(m, 4), 'Ulaşım', 1500 - m * 30.0, 'Ulaşım'),
        if (m.isEven) _expense(_day(m, 2), 'Giyim', 1850, 'Giyim'),
        if (m % 3 == 0) _expense(_day(m, 6), 'Uçak bileti', 3400, 'Seyahat'),
      ],
    ];

List<Income> _incomes() => [
      for (var m = 0; m <= 12; m++)
        Income(
          id: 'i$m',
          date: _day(m, 1),
          description: 'Maaş',
          amount: m < 6 ? 42000 : 36000,
          category: 'Maaş',
          repeatDay: m == 0 ? 1 : null,
          createdAt: _day(m, 1),
          updatedAt: _day(m, 1),
          isSynced: true,
        ),
    ];

List<Account> _accounts() => [
      for (final (i, (name, kind, balance)) in const [
        ('Vadesiz hesap', AccountKind.bank, 18450.75),
        ('Tatil birikimi', AccountKind.savings, 32000.0),
        ('Yatırım hesabı', AccountKind.investment, 64200.0),
      ].indexed)
        Account(
          id: 'a$i',
          name: name,
          kind: kind,
          balance: balance,
          balanceDate: _today,
          balanceSetAt: _today,
          createdAt: _day(6, 1),
          updatedAt: _today,
          isSynced: true,
        ),
    ];

/// Gerçek servis adları ve logoları başka şirketlerin markasıdır; kullanılmaz.
List<Subscription> _subscriptions() => [
      for (final (i, (name, category, price, cycle, days, status)) in const [
        ('Müzik', 'Medya & Eğlence', 99.99, BillingCycle.monthly, 1,
            SubscriptionStatus.active),
        ('Dizi ve film', 'Medya & Eğlence', 229.99, BillingCycle.monthly, 4,
            SubscriptionStatus.active),
        ('Bulut depolama', 'Bulut & Sunucu', 57.99, BillingCycle.monthly, 9,
            SubscriptionStatus.active),
        ('Yapay zeka asistanı', 'Yapay Zeka (AI)', 749.99,
            BillingCycle.monthly, 13, SubscriptionStatus.active),
        ('Şifre yöneticisi', 'SaaS & Hizmet', 1366.0, BillingCycle.yearly, 122,
            SubscriptionStatus.active),
        ('Oyun üyeliği', 'Oyun', 350.0, BillingCycle.monthly, 17,
            SubscriptionStatus.paused),
      ].indexed)
        Subscription(
          id: 's$i',
          name: name,
          category: category,
          price: price,
          currency: 'TRY',
          billingCycle: cycle,
          renewalDate: _today.add(Duration(days: days)),
          status: status,
          autoRenew: true,
          createdAt: _day(5, 1),
          updatedAt: _today,
          isSynced: true,
        ),
    ];

List<Budget> _budgets() => [
      for (final (i, (name, type, limit, mode, categories, color)) in const [
        ('Aylık bütçe', BudgetType.expense, 20000.0, CategoryFilterMode.all,
            <String>[], '#4FC3F7'),
        ('Yeme içme ve market', BudgetType.expense, 6000.0,
            CategoryFilterMode.include, ['Yeme-İçme', 'Market'], '#66BB6A'),
        ('Giyim', BudgetType.expense, 3200.0, CategoryFilterMode.include,
            ['Giyim'], '#FFB74D'),
        ('Tatil hedefi', BudgetType.savings, 30000.0, CategoryFilterMode.all,
            <String>[], '#BA68C8'),
      ].indexed)
        Budget(
          id: 'b$i',
          name: name,
          budgetType: type,
          amountLimit: limit,
          startDate: _day(0, 1),
          categoryFilterMode: mode,
          categories: categories,
          colorHex: color,
          createdAt: _day(2, 1),
          updatedAt: _today,
          isSynced: true,
        ),
    ];

List<CpiIndex> _cpi() => [
      for (var m = 17; m >= 0; m--)
        CpiIndex(
          period: '${_day(m, 1).year}-'
              '${_day(m, 1).month.toString().padLeft(2, '0')}',
          indexValue: 3500 - m * 62.0,
        ),
    ];

class _Picker implements StatementFilePicker {
  @override
  Future<PickedStatementFile?> pickStatementFile() async => PickedStatementFile(
        bytes: Uint8List.fromList([37, 80, 68, 70]),
        fileName: 'aralik_ekstre.pdf',
      );
}

class _Reader implements LocalStatementReader {
  @override
  Future<StatementReadResult> read(
    PickedStatementFile file, {
    required List<Expense> expenses,
    required List<Income> incomes,
  }) async =>
      StatementReadResult(
        period: 'Aralık 2026',
        bankName: 'Banka',
        entryCount: 6,
        drafts: [
          for (final (day, name, amount, category) in const [
            (21, 'Haftalık market', 1485.40, 'Market'),
            (20, 'Spor ayakkabı', 2499.90, 'Giyim'),
            (18, 'Akşam yemeği', 640.0, 'Yeme-İçme'),
            (16, 'Yakıt', 1700.0, 'Ulaşım'),
            (14, 'Doğalgaz faturası', 912.45, 'Fatura'),
            (12, 'Konser bileti', 850.0, 'Eğlence'),
          ])
            StatementDraft(
              date: _day(0, day),
              description: name,
              amount: amount,
              category: category,
            ),
        ],
      );
}

// ------------------------------------------------------------------ altyapı

Future<void> _loadFonts() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT']!}/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final w in ['regular', 'medium', 'bold', 'black']) {
    roboto.addFont(read('$dir/roboto-$w.ttf'));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')
        ..addFont(read('$dir/materialicons-regular.otf')))
      .load();
}

/// Android ailesi yazılmamış metni Roboto ile çizer; testte blok görünür.
InlineSpan? _withFonts(InlineSpan? span) {
  if (span is! TextSpan || span.style?.fontFamily != null) return span;
  return TextSpan(
    text: span.text,
    children: span.children,
    style: (span.style ?? const TextStyle()).copyWith(fontFamily: 'Roboto'),
    recognizer: span.recognizer,
    semanticsLabel: span.semanticsLabel,
  );
}

/// Grafik etiketleri gibi doğrudan çizilen yazılar da buradan geçer.
void _onObjectEvent(ObjectEvent event) {
  if (event case ObjectCreated(object: final TextPainter painter)) {
    painter.text = _withFonts(painter.text);
  }
}

/// Sonradan değişen yazılar yeni çizici oluşturmaz; çekimden önce taranır.
Future<void> _fixFonts(WidgetTester t) async {
  void visit(RenderObject object) {
    if (object is RenderParagraph) object.text = _withFonts(object.text)!;
    object.visitChildren(visit);
  }

  visit(_root.currentContext!.findRenderObject()!);
  await t.pump();
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<ProviderContainer> _open(WidgetTester t, String theme) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    'app_theme_mode': theme,
    'app_theme_use_dynamic_color': false,
  });
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    nowProvider.overrideWithValue(_today),
    clockProvider.overrideWithValue(() => _today),
    appDatabaseProvider.overrideWithValue(null),
    remoteDataSourceProvider.overrideWithValue(null),
    syncServiceProvider.overrideWithValue(null),
    authServiceProvider.overrideWithValue(FakeAuthService(
      initialUser: const AuthUser(
          id: 'ornek', email: 'ornek@example.com', displayName: 'Elif'),
    )),
    brandfetchClientIdProvider.overrideWithValue(''),
    brandLogoNetworkImagesEnabledProvider.overrideWithValue(false),
    brandLogoRemoteDataSourceProvider
        .overrideWithValue(const NoopBrandLogoRemoteDataSource()),
    merchantLogoRepositoryProvider
        .overrideWithValue(InMemoryMerchantLogoRepository()),
    incomeRepositoryProvider.overrideWithValue(
        InMemoryIncomeRepository(initialIncomes: _incomes())),
    accountRepositoryProvider.overrideWithValue(
        InMemoryAccountRepository(initialAccounts: _accounts())),
    transferRepositoryProvider.overrideWithValue(InMemoryTransferRepository()),
    sharedPreferencesProvider.overrideWithValue(prefs),
    expenseRepositoryProvider.overrideWithValue(InMemoryExpenseRepository(
        initialExpenses: _expenses(), clock: () => _today)),
    subscriptionRepositoryProvider.overrideWithValue(
        InMemorySubscriptionRepository(
            initialSubscriptions: _subscriptions(), clock: () => _today)),
    budgetRepositoryProvider.overrideWithValue(InMemoryBudgetRepository(
        initialBudgets: _budgets(), clock: () => _today)),
    cpiRepositoryProvider
        .overrideWithValue(InMemoryCpiRepository(initialIndices: _cpi())),
    statementFilePickerProvider.overrideWithValue(_Picker()),
    localStatementReaderProvider.overrideWithValue(_Reader()),
  ]);
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(RepaintBoundary(
    key: _root,
    child: UncontrolledProviderScope(
        container: container, child: const FinanceTrackerApp()),
  ));
  await _settle(t);
  return container;
}

Future<void> _go(WidgetTester t, ProviderContainer c, String route) async {
  c.read(goRouterProvider).go(route);
  await _settle(t);
}

Future<void> _shoot(WidgetTester t, String name,
    [Map<String, Finder> parts = const {}]) async {
  await _fixFonts(t);
  await t.runAsync(() async {
    final boundary =
        _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _ratio);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/store/shots/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
  _rects[name] = {
    for (final p in parts.entries)
      p.key: [
        for (final e in p.value.evaluate())
          () {
            final box = e.renderObject! as RenderBox;
            final r = box.localToGlobal(Offset.zero) & box.size;
            return [r.left, r.top, r.width, r.height]
                .map((v) => v * _ratio)
                .toList();
          }(),
      ],
  };
}

// ------------------------------------------------------------------ sahneler

/// Başlığı veya içindeki bir yazısı bilinen kart.
Finder _card(String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(Card)).first;

/// [text] ekranın üstünden [top] kadar aşağıda duracak şekilde kaydırır.
Future<void> _scrollTo(WidgetTester t, String text, double top) async {
  final target = find.text(text);
  final list = find
      .byWidgetPredicate((w) =>
          w is Scrollable && w.axisDirection == AxisDirection.down)
      .hitTestable()
      .first;
  await t.scrollUntilVisible(target, 200, scrollable: list);
  await _settle(t);
  final position = t.state<ScrollableState>(list).position;
  position.jumpTo((position.pixels + t.getTopLeft(target).dy - top)
      .clamp(0, position.maxScrollExtent));
  await _settle(t);
}

Future<void> _home(WidgetTester t) async {
  for (final theme in ['dark', 'light']) {
    await _open(t, theme);
    await _shoot(t, 'home_$theme', {
      'chart': _card('Son 30 Gün Kümülatif Harcama'),
      'left': _card('Bu Ay Kalan'),
    });
  }
}

Future<void> _records(WidgetTester t) async {
  var c = await _open(t, 'light');
  await _go(t, c, AppRoutes.analysis);
  await _scrollTo(t, 'Zam mı, daha çok harcama mı?', 330);
  await _shoot(t, 'analysis', {'why': _card('Zam mı, daha çok harcama mı?')});
  await _go(t, c, AppRoutes.subscriptions);
  await _shoot(t, 'subscriptions', {'card': _card('Müzik')});
  await _go(t, c, AppRoutes.budgets);
  await _shoot(t, 'accounts', {'card': _card('Hesaplarım')});
  c = await _open(t, 'dark');
  await _go(t, c, AppRoutes.transactions);
  await _shoot(t, 'transactions');
  await _go(t, c, AppRoutes.budgets);
  await _scrollTo(t, 'Aylık bütçe', 58);
  await _shoot(t, 'budgets', {'card': _card('Yeme içme ve market')});
}

Future<void> _import(WidgetTester t) async {
  final c = await _open(t, 'dark');
  await _go(t, c, AppRoutes.statementImport);
  await t.tap(find.text('Dosya seçmek için dokunun'));
  await _settle(t);
  await _shoot(t, 'import');
}

void main() {
  testWidgets('mağaza ekranları', (t) async {
    debugDisableShadows = false;
    FlutterMemoryAllocations.instance.addListener(_onObjectEvent);
    addTearDown(
        () => FlutterMemoryAllocations.instance.removeListener(_onObjectEvent));
    t.view
      ..padding = const FakeViewPadding(top: 30 * _ratio)
      ..viewPadding = const FakeViewPadding(top: 30 * _ratio)
      ..physicalSize = _size * _ratio
      ..devicePixelRatio = _ratio;
    addTearDown(t.view.reset);
    await t.runAsync(_loadFonts);
    await initializeDateFormatting('tr_TR');

    final scenes = {
      'home': _home,
      'records': _records,
      'import': _import,
    };
    for (final scene in _scenes.split(',')) {
      _rects.clear();
      await scenes[scene]!(t);
      File('build/store/shots/rects_$scene.json')
          .writeAsStringSync(jsonEncode(_rects));
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    debugDisableShadows = true;
  }, timeout: const Timeout(Duration(minutes: 3)));
}
