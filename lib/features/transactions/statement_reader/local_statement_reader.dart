import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/income.dart';
import '../../accounts/account_balances.dart';
import '../../auth/auth_providers.dart';
import '../statement_draft.dart';
import '../statement_file_picker.dart';
import 'merchant_memory.dart';
import 'pdf_sheet.dart';
import 'statement_classifier.dart';
import 'statement_parser.dart';
import 'statement_sheet.dart';
import 'xls_workbook.dart';
import 'xlsx_workbook.dart';

/// Reads bank statements on the device. Only a censored sample may leave it,
/// and only when the user sends one; see `StatementSample`.
abstract class LocalStatementReader {
  /// Throws [StatementUnreadableException] when the file is not understood.
  Future<StatementReadResult> read(
    PickedStatementFile file, {
    required List<Expense> expenses,
    required List<Income> incomes,
  });
}

class DeviceStatementReader implements LocalStatementReader {
  DeviceStatementReader(this._ref);

  final Ref _ref;

  @override
  Future<StatementReadResult> read(
    PickedStatementFile file, {
    required List<Expense> expenses,
    required List<Income> incomes,
  }) async {
    final statement = parseStatement(await readSheets(file.bytes));
    final result = classifyStatement(
      statement.entries,
      owner: await _rememberOwner(statement),
      memory: MerchantMemory(expenses: expenses, incomes: incomes),
    );
    final dates = [for (final entry in statement.entries) entry.date]..sort();
    return StatementReadResult(
      period:
          AppFormatters.monthYear(dates.first) ==
              AppFormatters.monthYear(dates.last)
          ? AppFormatters.monthYear(dates.last)
          : '${AppFormatters.monthYear(dates.first)} - '
                '${AppFormatters.monthYear(dates.last)}',
      drafts: result.drafts,
      bankName: statement.bankName,
      entryCount: statement.entries.length,
      skippedCount: result.skipped,
      brokenBalances: statement.brokenBalances,
      foreignCurrencyRows: statement.foreignCurrencyRows,
      balance: StatementBalance.of(statement),
    );
  }

  /// Papara and Enpara files do not always say whose account they show, so the
  /// owner found in one statement is kept on the device for the next ones.
  Future<StatementOwner> _rememberOwner(ParsedStatement statement) async {
    final user = _ref.read(currentUserProvider);
    final prefs = _ref.read(sharedPreferencesProvider);
    final nameKey = 'statement_owner_names_${user?.id}';
    final ibanKey = 'statement_owner_ibans_${user?.id}';
    final names = {...?prefs?.getStringList(nameKey), ?statement.ownerName};
    final ibans = {...?prefs?.getStringList(ibanKey), ?statement.iban};
    await prefs?.setStringList(nameKey, names.toList());
    await prefs?.setStringList(ibanKey, ibans.toList());
    final accounts = await _ref.read(accountRepositoryProvider).getAccounts();
    return StatementOwner(
      names: {...names, ?user?.displayName},
      ibans: ibans,
      banks: {
        for (final account in accounts)
          if (account.bank != statement.bankName) ?account.bank,
      },
    );
  }
}

/// Every name the user's own statements and account are known to carry.
final statementOwnerNamesProvider = Provider<Set<String>>((ref) {
  final user = ref.watch(currentUserProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return {
    ...?prefs?.getStringList('statement_owner_names_${user?.id}'),
    ?user?.displayName,
    ?user?.email?.split('@').first,
  };
});

/// Picks the reader from the file's content; bank apps mislabel extensions.
Future<List<StatementSheet>> readSheets(Uint8List bytes) async {
  bool startsWith(List<int> signature) =>
      bytes.length > signature.length &&
      listEquals(bytes.sublist(0, signature.length), signature);

  if (startsWith(const [0x25, 0x50, 0x44, 0x46])) return [await readPdf(bytes)];
  if (startsWith(const [0xD0, 0xCF, 0x11, 0xE0])) return readXls(bytes);
  if (startsWith(const [0x50, 0x4B, 0x03, 0x04])) return readXlsx(bytes);
  throw const StatementUnreadableException(
    'Bu dosya PDF veya Excel biçiminde değil.',
  );
}

final localStatementReaderProvider = Provider<LocalStatementReader>(
  DeviceStatementReader.new,
);
