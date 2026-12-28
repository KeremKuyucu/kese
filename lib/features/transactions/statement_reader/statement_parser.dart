import '../../../core/utils/merchant_normalizer.dart';
import '../../../domain/models/account.dart';
import 'statement_sheet.dart';

/// One movement of an account; [amount] is negative when money left it.
class StatementEntry {
  const StatementEntry({
    required this.date,
    required this.description,
    required this.amount,
    required this.type,
    required this.balance,
  });

  final DateTime date;
  final String description;
  final double amount;
  final String type;
  final double balance;

  /// The user's own savings or investments this moved money to or from.
  AccountKind? get ownPot {
    if (_fold(type).startsWith('birikim hesab')) return AccountKind.savings;
    return RegExp('yatirim hesab|portfoy').hasMatch(_fold(description))
        ? AccountKind.investment
        : null;
  }
}

class ParsedStatement {
  const ParsedStatement({
    required this.bankName,
    required this.entries,
    required this.closingBalance,
    required this.brokenBalances,
    required this.foreignCurrencyRows,
    required this.ownerName,
    required this.iban,
  });

  /// `null` when the layout was understood but the bank was not recognized.
  final String? bankName;
  final List<StatementEntry> entries;

  /// Balance after the newest movement.
  final double closingBalance;

  /// Rows whose balance does not follow from the row before.
  final int brokenBalances;
  final int foreignCurrencyRows;
  final String? ownerName;
  final String? iban;
}

/// Banks whose files were tested, with the names printed on their statements.
const Map<String, List<String>> _bankMarkers = {
  'İş Bankası': ['turkiye is bankasi', 'isbank com tr'],
  'Enpara': ['enpara'],
  'Papara': ['papara com'],
};

List<String> get supportedBanks => _bankMarkers.keys.toList();

/// Turns a table into account movements.
///
/// Works from column names, so banks with the usual "date, description, amount,
/// balance" layout are read without a definition of their own. The running
/// balance proves that no row was missed or misread; without it nothing is
/// returned.
ParsedStatement parseStatement(List<StatementSheet> sheets) {
  for (final sheet in sheets) {
    for (var i = 0; i < sheet.rows.length; i++) {
      final columns = _Columns.from(sheet.rows[i]);
      if (columns != null) return _parse(sheet, i, columns);
    }
  }
  throw const StatementUnreadableException(
    'Bu dosyanın düzeni henüz desteklenmiyor.',
  );
}

ParsedStatement _parse(StatementSheet sheet, int headerRow, _Columns columns) {
  final entries = <StatementEntry>[];
  final times = <DateTime>[];
  final around = StringBuffer();
  var foreign = 0;

  for (var i = 0; i < sheet.rows.length; i++) {
    if (i == headerRow) continue;
    final row = sheet.rows[i];
    final date = i < headerRow ? null : _date(_cell(row, columns.date));
    final amount = date == null ? null : columns.amountOf(row);
    final balance = date == null
        ? null
        : parseStatementAmount(_cell(row, columns.balance));
    if (date == null) {
      around.writeln(row.nonNulls.join(' | '));
      continue;
    }
    if (amount == null || balance == null) {
      throw const StatementUnreadableException(
        'Dosyadaki bazı satırların tutarı okunamadı.',
      );
    }
    final currency = columns.currency == null
        ? ''
        : '${_cell(row, columns.currency!) ?? ''}'.trim().toUpperCase();
    if (currency.isNotEmpty && currency != 'TRY' && currency != 'TL') {
      foreign++;
      continue;
    }
    var description = _clean(_cell(row, columns.description));
    var type = columns.type == null ? '' : _clean(_cell(row, columns.type!));
    // Enpara's PDF puts the type in front of the description instead.
    final prefix = RegExp(r'^((?:Gelen|Giden) Transfer|Encard Harcaması), ')
        .firstMatch(description);
    if (type.isEmpty && prefix != null) {
      type = prefix.group(1)!;
      description = description.substring(prefix.end);
    }
    entries.add(
      StatementEntry(
        date: date,
        description: description,
        amount: amount,
        type: type,
        balance: balance,
      ),
    );
    times.add(date.add(_timeOfDay(_cell(row, columns.date))));
  }

  final text = around.toString();
  final folded = _fold(text);
  if (RegExp(r'bakiye\S* [\d ]+ (?:usd|eur|gbp|xau)\b').hasMatch(folded)) {
    throw const StatementUnreadableException(
      'Şimdilik yalnızca TL hesaplar destekleniyor.',
    );
  }
  if (entries.isEmpty) {
    throw const StatementUnreadableException('Dosyada hesap hareketi yok.');
  }
  final (:broken, :isNewestFirst) = _checkBalances(entries, times);
  if (broken * 2 > entries.length) {
    throw const StatementUnreadableException(
      'Dosya okundu ama tutarlar bakiyeyle uyuşmadı.',
    );
  }

  return ParsedStatement(
    bankName: _bankMarkers.entries
        .where((bank) => bank.value.any(folded.contains))
        .firstOrNull
        ?.key,
    entries: entries,
    closingBalance: (isNewestFirst ? entries.first : entries.last).balance,
    brokenBalances: broken,
    foreignCurrencyRows: foreign,
    ownerName: _ownerName(text, entries),
    iban: RegExp(r'TR\d{2}(?: ?\d{4}){5} ?\d{2}')
        .firstMatch(text)
        ?.group(0)
        ?.replaceAll(' ', ''),
  );
}

/// Files list the newest movement either first or last.
({int broken, bool isNewestFirst}) _checkBalances(
  List<StatementEntry> entries,
  List<DateTime> times,
) {
  var newestFirst = 0;
  var oldestFirst = 0;
  for (var i = 0; i + 1 < entries.length; i++) {
    final a = entries[i];
    final b = entries[i + 1];
    if ((b.balance + a.amount - a.balance).abs() > 0.011) newestFirst++;
    if ((a.balance + b.amount - b.balance).abs() > 0.011) oldestFirst++;
  }
  // Equal counts say nothing, so the dates and times decide. Without a
  // difference there either, it is as in the files of every bank tested.
  final isNewestFirst = newestFirst == oldestFirst
      ? !times.first.isBefore(times.last)
      : newestFirst < oldestFirst;
  return (
    broken: isNewestFirst ? newestFirst : oldestFirst,
    isNewestFirst: isNewestFirst,
  );
}

String? _ownerName(String text, List<StatementEntry> entries) {
  const name = r'([\p{L}]{2,}(?:\s+[\p{L}]{2,}){1,3})';
  final labeled = RegExp(
    '(?:Sayın|Ad\\s*soyad|Hesap sahibi)[:| ]+$name',
    caseSensitive: false,
    unicode: true,
  );
  for (final line in text.split('\n')) {
    final match = labeled.firstMatch(line)?.group(1);
    if (match != null) return _clean(match);
  }
  // Enpara's Excel names the owner only in transfers to their own investment
  // account.
  for (final entry in entries) {
    final match = RegExp(
      '^Yatırım hesabı\\p{L}*, $name\$',
      unicode: true,
    ).firstMatch(entry.description);
    if (match != null) return match.group(1);
  }
  return null;
}

class _Columns {
  const _Columns({
    required this.date,
    required this.description,
    required this.balance,
    this.amount,
    this.debit,
    this.credit,
    this.type,
    this.currency,
  });

  final int date;
  final int description;
  final int balance;
  final int? amount;
  final int? debit;
  final int? credit;
  final int? type;
  final int? currency;

  static _Columns? from(List<Object?> row) {
    final labels = [for (final cell in row) cell is String ? _fold(cell) : ''];
    int? find(bool Function(String label) test) {
      final index = labels.indexWhere((l) => l.isNotEmpty && test(l));
      return index < 0 ? null : index;
    }

    final date = find(
      (l) =>
          l.startsWith('tarih') || RegExp(r'^islem (tarih|zaman)').hasMatch(l),
    );
    final description = find((l) => l.startsWith('aciklama'));
    final balance = find((l) => l.contains('bakiye') && !l.startsWith('ek '));
    final amount = find((l) => RegExp(r'^(islem )?tutar').hasMatch(l));
    final debit = find((l) => l.startsWith('borc'));
    final credit = find((l) => l.startsWith('alacak'));
    if (date == null ||
        description == null ||
        balance == null ||
        (amount == null && (debit == null || credit == null))) {
      return null;
    }
    return _Columns(
      date: date,
      description: description,
      balance: balance,
      amount: amount,
      debit: debit,
      credit: credit,
      type: find((l) => RegExp(r'\b(tipi|turu)$').hasMatch(l)),
      currency: find((l) => l == 'para birimi' || l.startsWith('doviz')),
    );
  }

  double? amountOf(List<Object?> row) {
    if (amount case final column?) {
      return parseStatementAmount(_cell(row, column));
    }
    final out = _sideOf(_cell(row, debit!));
    final inn = _sideOf(_cell(row, credit!));
    return out == null || inn == null ? null : inn.abs() - out.abs();
  }

  /// A debit or credit, of which one is always left empty.
  static double? _sideOf(Object? value) =>
      RegExp(r'^[\s–−-]*$').hasMatch('${value ?? ''}')
      ? 0
      : parseStatementAmount(value);

}

Object? _cell(List<Object?> row, int column) =>
    column < row.length ? row[column] : null;

String _clean(Object? value) =>
    '${value ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();

String _fold(String value) =>
    MerchantNormalizer.foldTurkish(value)
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .trim();

DateTime? _date(Object? value) {
  // Excel stores real dates as days since 1899-12-30.
  if (value is num) {
    return value > 36526 && value < 73051
        ? DateTime(1899, 12, 30 + value.floor())
        : null;
  }
  final match = RegExp(r'^\s*(\d{1,2})[./-](\d{1,2})[./-](\d{4}|\d{2})(?!\d)')
      .firstMatch('${value ?? ''}');
  if (match == null) return null;
  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);
  final date = DateTime(year < 100 ? 2000 + year : year, month, day);
  return date.month == month && date.day == day ? date : null;
}

/// The time in the cell of a date, zero when there is none.
Duration _timeOfDay(Object? value) {
  if (value is num) {
    return Duration(seconds: ((value - value.floor()) * 86400).round());
  }
  final match = RegExp(r'\b(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(
    '${value ?? ''}',
  );
  if (match == null) return Duration.zero;
  return Duration(
    hours: int.parse(match.group(1)!),
    minutes: int.parse(match.group(2)!),
    seconds: int.parse(match.group(3) ?? '0'),
  );
}

/// Reads amounts such as `-1.362,80`, `6.366`, `478,54` or `- 600,00 TL`.
double? parseStatementAmount(Object? value) {
  if (value is num) return value.toDouble();
  var text = '${value ?? ''}'
      .replaceAll(RegExp(r'TRY|TL|₺|\s'), '')
      .replaceAll('−', '-');
  if (!RegExp(r'^[+-]?\d[\d.,]*$').hasMatch(text)) return null;
  if (text.lastIndexOf(',') > text.lastIndexOf('.')) {
    text = text.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^[+-]?\d{1,3}(\.\d{3})+$').hasMatch(text)) {
    text = text.replaceAll('.', '');
  } else {
    text = text.replaceAll(',', '');
  }
  return double.tryParse(text);
}
