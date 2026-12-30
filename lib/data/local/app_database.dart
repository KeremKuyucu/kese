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
  TextColumn get subcategory => text().nullable()();
  TextColumn get bankDescription => text().nullable()();
  TextColumn get installment => text().nullable()();
  TextColumn get subscriptionId => text().nullable()();
  TextColumn get accountId => text().nullable()();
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
  IntColumn get renewalDay => integer().nullable()();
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

/// Local SQLite cache table for `public.incomes` plus offline sync columns.
class IncomeEntries extends Table {
  TextColumn get id => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text().withDefault(const Constant('TRY'))();
  TextColumn get category => text()();
  TextColumn get bankDescription => text().nullable()();
  IntColumn get repeatDay => integer().nullable()();
  TextColumn get accountId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local SQLite cache table for `public.accounts` plus offline sync columns.
class AccountEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  TextColumn get bank => text().nullable()();
  TextColumn get ibanLast4 => text().nullable()();
  RealColumn get balance => real()();
  DateTimeColumn get balanceDate => dateTime()();
  DateTimeColumn get balanceSetAt => dateTime()();
  BoolColumn get isFromStatement => boolean()();
  RealColumn get countedDayMoves => real().nullable()();

  /// JSON of `CountedStatements`. Not on the server.
  TextColumn get countedStatements => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local SQLite cache table for `public.transfers` plus offline sync columns.
class TransferEntries extends Table {
  TextColumn get id => text()();
  DateTimeColumn get date => dateTime()();
  RealColumn get amount => real()();
  TextColumn get fromAccountId => text().nullable()();
  TextColumn get toAccountId => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local SQLite cache table for `public.fund_lots` plus offline sync columns.
class FundLotEntries extends Table {
  TextColumn get id => text()();
  TextColumn get accountId => text()();
  TextColumn get kind => text()();
  TextColumn get fundCode => text()();
  RealColumn get units => real()();
  RealColumn get cost => real()();
  DateTimeColumn get boughtOn => dateTime()();
  BoolColumn get paidFromBalance => boolean()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Last known price of each fund. Not on the server.
class FundPriceEntries extends Table {
  TextColumn get code => text()();

  /// Empty until the first price arrives, never zero.
  RealColumn get price => real().nullable()();
  DateTimeColumn get priceDate => dateTime().nullable()();

  /// When a price last arrived.
  DateTimeColumn get fetchedAt => dateTime().nullable()();

  /// When it was last asked for, whether one arrived or not.
  DateTimeColumn get attemptedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {code};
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

/// Local cache table for automatically resolved merchant logos.
class MerchantLogoCacheEntries extends Table {
  TextColumn get normalizedKey => text()();
  TextColumn get displayName => text().nullable()();
  TextColumn get domain => text().nullable()();
  TextColumn get logoUrl => text().nullable()();
  TextColumn get fallbackLogoUrl => text().nullable()();
  TextColumn get source => text().withDefault(const Constant('not_found'))();
  BoolColumn get notFound => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {normalizedKey};
}

/// How far each table was downloaded, so later syncs ask only for changes.
class SyncCheckpoints extends Table {
  TextColumn get name => text()();

  /// Newest server-side change seen so far.
  DateTimeColumn get cursor => dateTime().nullable()();
  DateTimeColumn get pulledAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {name};
}

/// The server's last change of each record that this device knows of. If the
/// server has another one, someone else changed the record in the meantime.
class SyncVersions extends Table {
  TextColumn get name => text()();
  TextColumn get id => text()();

  /// In microseconds, since equal times must mean the same change.
  IntColumn get changedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {name, id};
}

@DriftDatabase(
  tables: [
    ExpenseEntries,
    IncomeEntries,
    AccountEntries,
    TransferEntries,
    FundLotEntries,
    FundPriceEntries,
    SubscriptionEntries,
    CpiIndexEntries,
    BudgetEntries,
    MerchantLogoCacheEntries,
    SyncCheckpoints,
    SyncVersions,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'finance_tracker'));

  @override
  int get schemaVersion => 13;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.deleteTable('budget_entries');
        await m.createTable(budgetEntries);
      }
      if (from < 3) {
        await m.createTable(merchantLogoCacheEntries);
      }
      if (from < 4) {
        await m.createTable(incomeEntries);
        await m.addColumn(expenseEntries, expenseEntries.subscriptionId);
      }
      // Older versions just created the table with this column included.
      if (from == 4) {
        await m.addColumn(incomeEntries, incomeEntries.repeatDay);
      }
      if (from < 6) {
        await m.addColumn(expenseEntries, expenseEntries.subcategory);
        await m.addColumn(expenseEntries, expenseEntries.bankDescription);
      }
      if (from == 4 || from == 5) {
        await m.addColumn(incomeEntries, incomeEntries.bankDescription);
      }
      if (from < 7) {
        await m.createTable(accountEntries);
        await m.addColumn(expenseEntries, expenseEntries.accountId);
      }
      if (from >= 4 && from < 7) {
        await m.addColumn(incomeEntries, incomeEntries.accountId);
      }
      if (from < 8) {
        await m.createTable(syncCheckpoints);
      }
      if (from < 9) {
        await m.createTable(transferEntries);
      }
      if (from < 10) {
        await m.addColumn(subscriptionEntries, subscriptionEntries.renewalDay);
      }
      if (from >= 7 && from < 11) {
        await m.addColumn(accountEntries, accountEntries.countedStatements);
      }
      if (from < 12) {
        await m.createTable(syncVersions);
      }
      if (from < 13) {
        await m.createTable(fundLotEntries);
        await m.createTable(fundPriceEntries);
      }
    },
  );

  /// Clears cached remote tables on sign-out so account switching stays isolated.
  Future<void> clearRemoteCachedTables() {
    return transaction(() async {
      await delete(expenseEntries).go();
      await delete(incomeEntries).go();
      await delete(accountEntries).go();
      await delete(transferEntries).go();
      await delete(fundLotEntries).go();
      await delete(fundPriceEntries).go();
      await delete(subscriptionEntries).go();
      await delete(cpiIndexEntries).go();
      await delete(budgetEntries).go();
      await delete(syncCheckpoints).go();
      await delete(syncVersions).go();
    });
  }
}
