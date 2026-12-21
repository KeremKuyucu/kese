import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Local SQLite cache table for `public.expenses` plus offline sync columns.
class ExpenseEntries extends Table {
  TextColumn get id => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text().withDefault(const Constant('TRY'))();
  TextColumn get category => text()();
  TextColumn get installment => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local SQLite cache table for `public.subscriptions` plus offline sync columns.
class SubscriptionEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text().withDefault(const Constant('other'))();
  RealColumn get price => real().withDefault(const Constant(0.0))();
  TextColumn get currency => text().withDefault(const Constant('TRY'))();
  TextColumn get billingCycle => text().withDefault(const Constant('monthly'))();
  DateTimeColumn get renewalDate => dateTime()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get paymentMethod => text().nullable()();
  BoolColumn get autoRenew => boolean().withDefault(const Constant(true))();
  TextColumn get url => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local SQLite cache table for `public.cpi_indices`.
class CpiIndexEntries extends Table {
  TextColumn get period => text()();
  RealColumn get indexValue => real()();

  @override
  Set<Column<Object>> get primaryKey => {period};
}

/// Local SQLite cache table matching `public.budgets` plus `isSynced`.
class BudgetEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get budgetType => text().withDefault(const Constant('expense'))();
  RealColumn get amountLimit => real()();
  TextColumn get currency => text().withDefault(const Constant('TRY'))();
  TextColumn get periodType => text().withDefault(const Constant('monthly'))();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  TextColumn get categoryFilterMode =>
      text().withDefault(const Constant('all'))();
  TextColumn get categoriesJson => text().withDefault(const Constant('[]'))();
  TextColumn get colorHex => text().withDefault(const Constant('#4FC3F7'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    ExpenseEntries,
    SubscriptionEntries,
    CpiIndexEntries,
    BudgetEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'finance_tracker'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.deleteTable('budget_entries');
        await m.createTable(budgetEntries);
      }
    },
  );

  /// Clears cached remote tables on sign-out so account switching stays isolated.
  Future<void> clearRemoteCachedTables() {
    return transaction(() async {
      await delete(expenseEntries).go();
      await delete(subscriptionEntries).go();
      await delete(cpiIndexEntries).go();
      await delete(budgetEntries).go();
    });
  }
}
