import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/models/account.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/fund_lot.dart';
import '../../domain/models/fund_price.dart';
import '../../domain/models/income.dart';
import '../../domain/models/transfer.dart';
import '../transactions/statement_reader/statement_parser.dart';

/// A fund purchase and what it is worth now.
@immutable
class FundHolding {
  const FundHolding({required this.lot, this.price});

  final FundLot lot;

  /// Last known price, which may be days old. `null` until the first arrives.
  final FundPrice? price;

  /// Without any price the cost stands in, since the money is not gone.
  double get value => switch (price) {
    final price? => lot.units * price.price,
    null => lot.cost,
  };

  /// Profit, or loss when negative. `null` when there is no price yet.
  double? get gain => price == null ? null : value - lot.cost;
}

/// What [holdings] gained together, or `null` when none has a price yet. This
/// is only shown: it is neither income nor part of a budget.
({double amount, double percent})? gainOf(Iterable<FundHolding> holdings) {
  final priced = holdings.where((h) => h.gain != null);
  if (priced.isEmpty) return null;
  final cost = priced.fold<double>(0, (sum, h) => sum + h.lot.cost);
  final amount = priced.fold<double>(0, (sum, h) => sum + h.gain!);
  return (amount: amount, percent: cost > 0 ? amount / cost * 100 : 0);
}

/// The part of the balance of [accountId] that was spent on [lots]. Statements
/// only see money reach the account, not what was bought with it there.
double spentOnFunds(Iterable<FundLot> lots, String accountId) => lots
    .where((lot) => lot.accountId == accountId && lot.paidFromBalance)
    .fold(0, (sum, lot) => sum + lot.cost);

@immutable
class AccountBalance {
  const AccountBalance({
    required this.account,
    required this.cash,
    required this.laterRecords,
    this.funds = const [],
  });

  final Account account;

  /// Last known balance plus what was added by hand since then, without what
  /// was spent on funds.
  final double cash;
  final int laterRecords;
  final List<FundHolding> funds;

  /// Everything in the account, with funds at their last known price.
  double get current => funds.fold(cash, (sum, h) => sum + h.value);
}

/// Counts records entered by hand on top of each account's known balance.
/// Those dated after [today] have not moved any money yet.
List<AccountBalance> computeAccountBalances({
  required List<Account> accounts,
  required List<Expense> expenses,
  required List<Income> incomes,
  required List<Transfer> transfers,
  required DateTime today,
  List<FundLot> lots = const [],
  Map<String, FundPrice> prices = const {},
}) {
  final tomorrow = DateTime(today.year, today.month, today.day + 1);

  AccountBalance balanceOf(Account account) {
    bool isLater(String? accountId, DateTime date, DateTime createdAt) =>
        accountId == account.id &&
        date.isBefore(tomorrow) &&
        _isNewer(account, date, createdAt);

    var current = account.balance;
    var count = 0;
    for (final e in expenses) {
      if (!isLater(e.accountId, e.date, e.createdAt)) continue;
      current -= e.amount;
      count++;
    }
    for (final i in incomes) {
      if (!isLater(i.accountId, i.date, i.createdAt)) continue;
      current += i.amount;
      count++;
    }
    for (final t in transfers) {
      final change = _changeOf(t, account);
      if (change == 0 || !isLater(account.id, t.date, t.createdAt)) continue;

      current += change;
      count++;
    }
    return AccountBalance(
      account: account,
      cash: current - spentOnFunds(lots, account.id),
      laterRecords: count,
      funds: [
        for (final lot in lots)
          if (lot.accountId == account.id)
            FundHolding(lot: lot, price: prices[lot.fundCode]),
      ],
    );
  }

  return [for (final account in accounts) balanceOf(account)];
}

/// Whether a record is newer than the known balance of [account].
bool _isNewer(Account account, DateTime date, DateTime createdAt) {
  final day = DateTime(date.year, date.month, date.day);
  if (day != account.balanceDate) return day.isAfter(account.balanceDate);
  return createdAt.isAfter(account.balanceSetAt);
}

/// What [transfer] adds to [account]; negative when the money left it.
double _changeOf(Transfer transfer, Account account) =>
    (transfer.toAccountId == account.id ? transfer.amount : 0) -
    (transfer.fromAccountId == account.id ? transfer.amount : 0);

/// Money put into one of the user's own pots, negative when taken out of it.
typedef StatementMove = ({AccountKind kind, DateTime date, double amount});

/// What a statement says about the money at one bank.
@immutable
class StatementBalance {
  const StatementBalance({
    required this.bank,
    required this.ibanLast4,
    required this.closing,
    required this.firstDate,
    required this.lastDate,
    this.moves = const [],
  });

  /// `null` when the bank is not known, since no account could be matched.
  static StatementBalance? of(ParsedStatement statement) {
    final bank = statement.bankName;
    if (bank == null) return null;
    final dates = [for (final e in statement.entries) e.date]..sort();
    final iban = statement.iban;
    return StatementBalance(
      bank: bank,
      ibanLast4: iban?.substring(iban.length - 4),
      closing: statement.closingBalance,
      firstDate: dates.first,
      lastDate: dates.last,
      moves: [
        for (final entry in statement.entries)
          if (entry.ownPot case final kind?)
            (kind: kind, date: entry.date, amount: -entry.amount),
      ],
    );
  }

  final String bank;
  final String? ibanLast4;

  /// The bank's own balance after the newest movement.
  final double closing;
  final DateTime firstDate;
  final DateTime lastDate;

  /// Money moved between this account and savings or investments.
  final List<StatementMove> moves;

  bool hasMoves(AccountKind kind) => moves.any((move) => move.kind == kind);
}

/// The bank account [statement] belongs to, or `null` when it is a new one.
Account? findStatementAccount(
  List<Account> accounts,
  StatementBalance statement,
) {
  final banks = accounts.where(
    (a) => a.bank == statement.bank && a.kind == AccountKind.bank,
  );
  final last4 = statement.ibanLast4;
  return last4 == null
      ? banks.firstOrNull
      : banks.where((a) => a.ibanLast4 == last4).firstOrNull ??
            banks.where((a) => a.ibanLast4 == null).firstOrNull;
}

/// Accounts to save after loading a statement.
///
/// The bank account takes over the statement's closing balance, which stays
/// right even when some records were not imported. Records the statement shows
/// must not be newer than the account's new [Account.balanceSetAt], or they
/// would count on top of it. Savings and investments are not listed in a
/// statement; only the transfers to and from them are.
List<Account> planAccountUpdates({
  required List<Account> accounts,
  required StatementBalance statement,
  required List<Transfer> transfers,
  required DateTime now,
  required String newId,
}) {
  final atBank = accounts.where((a) => a.bank == statement.bank).toList();
  final updates = <Account>[];

  final last4 = statement.ibanLast4;
  final known = findStatementAccount(accounts, statement);
  final accountId = known?.id ?? newId;
  if (known == null || !statement.lastDate.isBefore(known.balanceDate)) {
    final account =
        known ??
        Account(
          id: newId,
          name: atBank.every((a) => a.kind != AccountKind.bank)
              ? statement.bank
              : '${statement.bank} •• $last4',
          bank: statement.bank,
          balance: statement.closing,
          balanceDate: statement.lastDate,
          balanceSetAt: now,
          createdAt: now,
          updatedAt: now,
        );
    updates.add(
      account
          .copyWith(ibanLast4: last4)
          .withBalance(
            statement.closing,
            date: statement.lastDate,
            // Loaded again, it says nothing about what was entered meanwhile.
            setAt:
                statement.lastDate == account.balanceDate &&
                    (statement.closing - account.balance).abs() < 0.005
                ? account.balanceSetAt
                : now,
            isFromStatement: true,
          ),
    );
  }

  for (final kind in const [AccountKind.savings, AccountKind.investment]) {
    // With several, the statement does not say which one was meant.
    final pots = atBank.where((a) => a.kind == kind).toList();
    if (pots.length != 1) continue;
    final pot = pots.single;
    final noted = pot.countedStatements;
    final history = noted != null && noted.isFor(pot) ? noted : null;
    final source = history == null
        ? null
        : history.accounts[accountId] ?? _removedAccount(history, accounts);
    // Up to [from], what this bank account moved is part of the balance.
    final from = source?.until ?? history?.since ?? pot.balanceDate;
    final counted = history == null ? pot.countedDayMoves : source?.dayMoves;
    if (statement.lastDate.isBefore(from)) continue;

    final moves = statement.moves.where((move) => move.kind == kind);
    List<StatementMove> movesOn(DateTime day) =>
        moves.where((move) => move.date == day).toList();
    // What the balance does not contain yet.
    final shown = [
      ...moves.where((move) => move.date.isAfter(from)),
      if (counted != null) ..._withoutCounted(movesOn(from), counted),
    ];
    // Hand-set balances keep their date until something really changes them.
    if (shown.isEmpty && counted == null) continue;

    var added = _sum(moves.where((move) => move.date.isAfter(from)));
    if (counted != null && !statement.firstDate.isAfter(from)) {
      added += _sum(movesOn(from)) - counted;
    }
    // The new balance takes over from transfers entered by hand, so it has to
    // include those that this statement does not show.
    for (final transfer in transfers) {
      final change = _changeOf(transfer, pot);
      if (change == 0 || transfer.date.isAfter(statement.lastDate)) continue;
      final isNewer = _isNewer(pot, transfer.date, transfer.createdAt);
      // A statement of another account took it over before.
      final isCounted =
          !isNewer &&
          history != null &&
          transfer.date.isAfter(from) &&
          !transfer.createdAt.isAfter(pot.balanceSetAt);
      if (!isNewer && !isCounted) continue;

      final other = transfer.toAccountId == pot.id
          ? transfer.fromAccountId
          : transfer.toAccountId;
      final isElsewhere =
          other != accountId && accounts.any((a) => a.id == other);
      final index = isElsewhere
          ? -1
          : shown.indexWhere(
              (move) =>
                  (move.amount - change).abs() < 0.005 &&
                  move.date.difference(transfer.date).inDays.abs() <= 1,
            );
      if (index >= 0) shown.removeAt(index);
      if (isNewer && index < 0) added += change;
      if (isCounted && index >= 0) added -= change;
    }

    final balance = pot.balance + added;
    final dayMoves = _sum(movesOn(statement.lastDate));
    // An account whose file ends earlier leaves the date where it is.
    final isLatest = !statement.lastDate.isBefore(pot.balanceDate);
    final setAt = isLatest ? now : pot.balanceSetAt;
    updates.add(
      pot.withBalance(
        balance,
        date: isLatest ? statement.lastDate : pot.balanceDate,
        setAt: setAt,
        isFromStatement: true,
        countedDayMoves: isLatest ? dayMoves : pot.countedDayMoves,
        countedStatements: CountedStatements(
          balance: balance,
          setAt: setAt,
          since: history?.since ?? pot.balanceDate,
          accounts: {
            ...?history?.accounts,
            accountId: (until: statement.lastDate, dayMoves: dayMoves),
          },
        ),
      ),
    );
  }
  return updates;
}

/// What is known of a bank account that was deleted. It may be the one a
/// statement brings back under a new id, so nothing is added twice.
({DateTime until, double dayMoves})? _removedAccount(
  CountedStatements history,
  List<Account> accounts,
) {
  final ids = {for (final account in accounts) account.id};
  return [
    for (final MapEntry(key: id, :value) in history.accounts.entries)
      if (!ids.contains(id)) value,
  ].sortedBy((account) => account.until).lastOrNull;
}

double _sum(Iterable<StatementMove> moves) =>
    moves.fold(0, (sum, move) => sum + move.amount);

/// The [moves] of one day without those that add up to [counted]. Banks list
/// movements in order, so the ones an earlier file had are all at one end.
List<StatementMove> _withoutCounted(List<StatementMove> moves, double counted) {
  for (var length = moves.length; length > 0; length--) {
    for (final start in {0, moves.length - length}) {
      final end = start + length;
      if ((_sum(moves.getRange(start, end)) - counted).abs() < 0.005) {
        return [...moves.take(start), ...moves.skip(end)];
      }
    }
  }
  return moves;
}

final accountBalancesProvider = Provider<List<AccountBalance>>((ref) {
  // Tells when a new day has begun. It stands still while the app stays open,
  // so the day itself comes from the clock.
  ref.watch(nowProvider);
  return computeAccountBalances(
    accounts: ref.watch(accountsStreamProvider).value ?? const [],
    expenses: ref.watch(expensesStreamProvider).value ?? const [],
    incomes: ref.watch(incomesStreamProvider).value ?? const [],
    transfers: ref.watch(transfersStreamProvider).value ?? const [],
    today: ref.watch(clockProvider)(),
    lots: ref.watch(fundLotsStreamProvider).value ?? const [],
    prices: ref.watch(fundPricesStreamProvider).value ?? const {},
  );
});
