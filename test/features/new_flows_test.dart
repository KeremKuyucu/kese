import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/theme/theme_provider.dart';
import 'package:flutter_finance_tracker/data/local/app_database.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_account_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_budget_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_cpi_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_expense_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_income_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_subscription_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_fund_lot_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_transfer_repository.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/data/remote/remote_table.dart';
import 'package:flutter_finance_tracker/data/remote/supabase_remote_datasource.dart';
import 'package:flutter_finance_tracker/data/sync/sync_service.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/sync_record.dart';
import 'package:flutter_finance_tracker/features/auth/auth_providers.dart';
import 'package:flutter_finance_tracker/features/auth/auth_service.dart';
import 'package:flutter_finance_tracker/features/incomes/recurring_incomes.dart';
import 'package:flutter_finance_tracker/features/incomes/widgets/income_form_sheet.dart';
import 'package:flutter_finance_tracker/features/notifications/notification_gateway.dart';
import 'package:flutter_finance_tracker/features/notifications/notification_planner.dart';
import 'package:flutter_finance_tracker/features/notifications/notification_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/transactions_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_overrides.dart';

/// Remote that is always unreachable.
class _OfflineRemote implements RemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw Exception('SocketException: offline');
}

/// Remote whose first download is answered when told to.
class _SlowRemote implements RemoteDataSource {
  final asked = Completer<void>();
  final answer = Completer<void>();

  @override
  Future<List<T>> fetch<T extends SyncRecord>(
    RemoteTable<T> table, {
    DateTime? changedSince,
  }) async {
    if (!asked.isCompleted) asked.complete();
    await answer.future;
    return [
      if (table.name == 'incomes')
        Income(
              id: 'old-account',
              date: DateTime(2026, 12, 1),
              description: 'Maaş',
              amount: 1,
              category: 'Maaş',
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
              isSynced: true,
            )
            as T,
    ];
  }

  @override
  Future<List<CpiIndex>> fetchCpiIndices() async => const [];

  @override
  Future<List<T>> fetchByIds<T extends SyncRecord>(
    RemoteTable<T> table,
    List<String> ids,
  ) async => const [];

  @override
  Future<Map<String, DateTime>> upsert<T extends SyncRecord>(
    RemoteTable<T> table,
    List<T> records,
  ) async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _RejectingSync extends SyncControllerNotifier {
  @override
  SyncState build() =>
      const SyncState(phase: SyncPhase.synced, rejected: ['Bozuk Market']);
}

class _FailingIncomes extends InMemoryIncomeRepository {
  @override
  Future<void> saveIncome(Income income) async => throw Exception('disk full');
}

class _RecordingGateway implements NotificationGateway {
  int permissionRequests = 0;
  List<ScheduledReminder> reminders = const [];
  Completer<bool>? permissionAnswer;

  @override
  Stream<String> get openedRoutes => const Stream.empty();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionAnswer?.future ?? true;
  }

  @override
  Future<void> replaceReminders(List<ScheduledReminder> items) async {
    reminders = items;
  }
}

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() => initializeDateFormatting('tr_TR'));

  Income salary() => Income(
    id: 'salary',
    date: DateTime(2026, 12, 1),
    description: 'Aralık maaşı',
    amount: 90000,
    category: 'Maaş',
    createdAt: refDate,
    updatedAt: refDate,
  );

  Future<void> pumpApp(
    WidgetTester tester,
    Size size, {
    List<Income> incomes = const [],
    InMemoryIncomeRepository? incomeRepository,
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...buildMockAppOverrides(
            refDate,
            incomes: incomes,
            incomeRepository: incomeRepository,
          ),
          ...extra,
        ],
        child: const FinanceTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('home names the records the server refused', (tester) async {
    await pumpApp(
      tester,
      const Size(360, 740),
      extra: [syncControllerProvider.overrideWith(_RejectingSync.new)],
    );
    expect(find.text('1 kayıt gönderilemedi'), findsOneWidget);
    expect(find.textContaining('Bozuk Market.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(390, 844), const Size(360, 740)]) {
    testWidgets('analysis screen renders at ${size.width.toInt()} wide', (
      tester,
    ) async {
      await pumpApp(tester, size, incomes: [salary()]);
      await tester.tap(find.byTooltip('Analiz'));
      await tester.pumpAndSettle();
      expect(find.text('Aylık gelir ve gider'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('12 ay'));
      await tester.tap(find.text('Tablo olarak göster'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.text('Kategoriler'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Zam mı, daha çok harcama mı?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('income can be added and listed at ${size.width.toInt()} wide', (
      tester,
    ) async {
      await pumpApp(tester, size);
      expect(find.text('Bu ayın gelirini ekle'), findsOneWidget);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelir Ekle'));
      await tester.pumpAndSettle();
      expect(find.byType(IncomeFormSheet), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextFormField).first, '45.000,50');
      await tester.ensureVisible(find.text('Geliri Kaydet'));
      await tester.tap(find.text('Geliri Kaydet'));
      await tester.pumpAndSettle();
      expect(find.byType(IncomeFormSheet), findsNothing);
      expect(find.text('Bu ayın gelirini ekle'), findsNothing);

      expect(find.text('Gelir kaydedildi.'), findsOneWidget);
      await tester.tap(find.text('Göster'));
      await tester.pumpAndSettle();
      expect(find.textContaining('45.000,50'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('incomes can be edited, deleted and restored from the list', (
    tester,
  ) async {
    await pumpApp(tester, const Size(360, 740), incomes: [salary()]);
    await tester.scrollUntilVisible(
      find.text('Gelirleri yönet'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelirleri yönet'));
    await tester.pumpAndSettle();
    expect(find.text('Aralık maaşı'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Gelir seçenekleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Düzenle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '95000');
    await tester.ensureVisible(find.text('Değişiklikleri Kaydet'));
    await tester.tap(find.text('Değişiklikleri Kaydet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('+₺95.000,00'), findsOneWidget);

    await tester.tap(find.byTooltip('Gelir seçenekleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(find.text('Aralık maaşı'), findsNothing);

    await tester.tap(find.text('Geri Al'));
    await tester.pumpAndSettle();
    expect(find.text('Aralık maaşı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('salary repeats monthly by default, other income does not', (
    tester,
  ) async {
    final repository = InMemoryIncomeRepository();
    await pumpApp(
      tester,
      const Size(360, 740),
      incomeRepository: repository,
    );

    Future<Income> add(String category) async {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelir Ekle'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '100');
      await tester.ensureVisible(find.text(category));
      await tester.tap(find.text(category));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Geliri Kaydet'));
      await tester.tap(find.text('Geliri Kaydet'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return (await repository.getIncomes()).firstWhere(
        (i) => i.description == category,
      );
    }

    final salary = await add('Maaş');
    expect(salary.repeatDay, salary.date.day);
    expect((await add('İade')).repeatDay, isNull);
  });

  testWidgets('a failed save keeps the form open with an error', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const Size(390, 844),
      incomeRepository: _FailingIncomes(),
    );
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelir Ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '100');
    await tester.ensureVisible(find.text('Geliri Kaydet'));
    await tester.tap(find.text('Geliri Kaydet'));
    await tester.pumpAndSettle();
    expect(find.byType(IncomeFormSheet), findsOneWidget);
    expect(find.textContaining('Gelir kaydedilemedi'), findsOneWidget);
    expect(find.text('Gelir kaydedildi.'), findsNothing);
  });

  test('search looks through all months and ignores Turkish letters', () async {
    final container = ProviderContainer(
      overrides: buildMockAppOverrides(refDate),
    );
    addTearDown(container.dispose);
    container.listen(transactionsViewDataProvider, (_, _) {});
    final all = await container.read(expensesStreamProvider.future);
    final older = all.firstWhere((e) => e.date.month != refDate.month);
    final notifier = container.read(transactionsFilterProvider.notifier);

    Set<String> visibleIds() => {
      for (final item
          in container.read(transactionsViewDataProvider).value!.items)
        item.expense.id,
    };

    expect(visibleIds(), isNot(contains(older.id)));
    notifier.setSearchQuery(older.description.toUpperCase());
    expect(visibleIds(), contains(older.id));
    notifier.setSearchAllMonths(false);
    expect(visibleIds(), isNot(contains(older.id)));
  });

  testWidgets('notifications are planned and permission is asked once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final gateway = _RecordingGateway();
    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      notificationGatewayProvider.overrideWithValue(gateway),
    ];
    await pumpApp(tester, const Size(390, 844), extra: overrides);
    expect(gateway.permissionRequests, 1);
    expect(gateway.reminders, isNotEmpty);

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, const Size(390, 844), extra: overrides);
    expect(gateway.permissionRequests, 1);

    await tester.tap(find.byTooltip('Tema Ayarları'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bildirimler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abonelik yenilemeleri'));
    await tester.pumpAndSettle();
    expect(gateway.reminders.map((r) => r.kind).toSet(), {
      ReminderKind.statement,
    });
    final monthly = gateway.reminders.first.when;
    await tester.tap(find.text('Her hafta'));
    await tester.pumpAndSettle();
    expect(gateway.reminders.first.when, isNot(monthly));
    await tester.tap(find.text('Ekstre hatırlatması'));
    await tester.pumpAndSettle();
    expect(gateway.reminders, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reminders are planned again when a new day begins', (
    tester,
  ) async {
    final gateway = _RecordingGateway();
    var today = refDate;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        ...buildMockAppOverrides(refDate, now: () => today),
        notificationGatewayProvider.overrideWithValue(gateway),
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
    Iterable<DateTime> statements() => gateway.reminders
        .where((r) => r.kind == ReminderKind.statement)
        .map((r) => r.when);
    expect(statements(), hasLength(6));

    // Every one of the first plan has been shown by then.
    today = DateTime(2027, 8, 10);
    expect(statements().where((when) => when.isAfter(today)), isEmpty);
    // What coming back to the app does on another day.
    container.invalidate(nowProvider);
    await tester.pumpAndSettle();
    expect(statements(), hasLength(6));
    expect(gateway.reminders.every((r) => r.when.isAfter(today)), isTrue);
  });

  testWidgets('reminders do not wait for the permission answer', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final gateway = _RecordingGateway()..permissionAnswer = Completer<bool>();
    await pumpApp(
      tester,
      const Size(390, 844),
      extra: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationGatewayProvider.overrideWithValue(gateway),
      ],
    );
    expect(gateway.reminders, isNotEmpty);
  });

  group('unsent changes', () {
    late AppDatabase db;
    late FakeAuthService auth;
    late ProviderContainer container;
    late SharedPreferences prefs;

    Future<void> open(RemoteDataSource remote) async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase(NativeDatabase.memory());
      auth = FakeAuthService(initialUser: FakeAuthService.defaultUser);
      final service = SyncService(
        expenseRepository: DriftExpenseRepository(db: db),
        incomeRepository: DriftIncomeRepository(db: db),
        accountRepository: DriftAccountRepository(db: db),
        transferRepository: DriftTransferRepository(db: db),
        fundLotRepository: DriftFundLotRepository(db: db),
        subscriptionRepository: DriftSubscriptionRepository(db: db),
        budgetRepository: DriftBudgetRepository(db: db),
        cpiRepository: DriftCpiRepository(db: db),
        remoteDataSource: remote,
        isAuthenticated: () => true,
      );
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncServiceProvider.overrideWithValue(service),
          nowProvider.overrideWithValue(DateTime(2027, 1, 2)),
          sharedPreferencesProvider.overrideWithValue(prefs),
          authServiceProvider.overrideWithValue(auth as AuthService),
        ],
      );
      await DriftIncomeRepository(db: db).saveIncome(salary());
    }

    setUp(() => open(_OfflineRemote()));

    Future<void> close() async {
      container.dispose();
      auth.dispose();
      await db.close();
    }

    tearDown(close);

    Future<int> storedIncomes() async =>
        (await DriftIncomeRepository(db: db).getIncomes()).length;

    test('signing out offline keeps them until the user agrees', () async {
      final controller = container.read(authControllerProvider.notifier);
      expect(await controller.signOut(), 1);
      expect(auth.currentUser, isNotNull);
      expect(await storedIncomes(), 1);

      expect(await controller.signOut(discardPending: true), 0);
      expect(auth.currentUser, isNull);
      expect(await storedIncomes(), 0);
    });

    test('signing out drops a download that is still running', () async {
      await close();
      final remote = _SlowRemote();
      await open(remote);
      final sync = container.read(syncControllerProvider.notifier).syncNow();
      await remote.asked.future;
      final controller = container.read(authControllerProvider.notifier);
      expect(await controller.signOut(), 0);
      remote.answer.complete();
      await sync;
      expect(await storedIncomes(), 0);
      expect(container.read(syncControllerProvider).phase, SyncPhase.idle);
    });

    test('a due monthly income is added once, even offline', () async {
      container.listen(recurringIncomesRunnerProvider, (_, _) {});
      final repo = container.read(incomeRepositoryProvider);
      await repo.saveIncome(salary().copyWith(repeatDay: 1));
      final sync = container.read(syncControllerProvider.notifier);
      await sync.syncNow();
      await pumpEventQueue();
      await sync.syncNow();
      await pumpEventQueue();

      final incomes = await repo.getIncomes();
      expect(incomes.map((i) => i.date), [
        DateTime(2027, 1, 1),
        DateTime(2026, 12, 1),
      ]);
      expect(incomes.map((i) => i.repeatDay), [1, null]);
    });

    test('an edit carries its own time, not when the app was opened', () async {
      final later = DateTime(2027, 1, 2, 15, 30);
      final open = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncServiceProvider.overrideWithValue(null),
          nowProvider.overrideWithValue(DateTime(2027, 1, 2, 8)),
          clockProvider.overrideWithValue(() => later),
        ],
      );
      addTearDown(open.dispose);
      final repo = open.read(incomeRepositoryProvider);
      await repo.saveIncome(salary());
      expect((await repo.getIncomes()).single.updatedAt, later);
    });

    test('data of another account is cleared before syncing', () async {
      await prefs.setString('local_data_owner_id', 'someone-else');
      await container.read(syncControllerProvider.notifier).syncNow();
      expect(await storedIncomes(), 0);
      expect(prefs.getString('local_data_owner_id'), 'test-user-id');
    });
  });
}
