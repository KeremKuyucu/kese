import 'package:flutter/foundation.dart';

import '../../../core/utils/merchant_normalizer.dart';
import 'local_statement_reader.dart';
import 'pdf_sheet.dart';
import 'statement_sheet.dart';

/// One piece of text of a sample, already censored.
@immutable
class SampleCell {
  const SampleCell(this.text, {this.isNumber = false, this.left, this.right});

  final String text;

  /// Whether the Excel cell held a number instead of text.
  final bool isNumber;

  /// Where a word of a PDF starts and ends.
  final double? left;
  final double? right;

  SampleCell get hidden =>
      SampleCell(hideText(text), isNumber: isNumber, left: left, right: right);

  Map<String, dynamic> toJson() => {
    't': text,
    if (isNumber) 'n': true,
    if (left case final left?) 'l': left.round(),
    if (right case final right?) 'r': right.round(),
  };
}

@immutable
class SampleRow {
  const SampleRow(this.cells, {this.y});

  final List<SampleCell> cells;

  /// How far down the page a line of a PDF is.
  final double? y;

  SampleRow get hidden => SampleRow([for (final c in cells) c.hidden], y: y);

  /// The row as shown to the user.
  String get preview {
    final text = StringBuffer();
    final shown = [
      for (final cell in cells)
        if (cell.text.isNotEmpty) cell,
    ];
    for (final (index, cell) in shown.indexed) {
      if (index > 0) {
        final previous = shown[index - 1].right;
        final gap = previous == null || cell.left == null
            ? double.infinity
            : cell.left! - previous;
        text.write(gap < 8 ? ' ' : ' | ');
      }
      text.write(cell.text);
    }
    return text.toString();
  }

  Map<String, dynamic> toJson() => {
    if (y case final y?) 'y': y.round(),
    'c': [for (final cell in cells) cell.toJson()],
  };
}

/// The censored layout of a statement from a bank that is not supported yet.
@immutable
class StatementSample {
  const StatementSample({required this.fileType, required this.rows});

  /// `pdf`, `xls` or `xlsx`.
  final String fileType;
  final List<SampleRow> rows;
}

/// Hides every word and digit. Words get one length, so that a short list of
/// names cannot be matched against them.
String hideText(String text) => text
    .replaceAll(RegExp(r'\p{L}+', unicode: true), 'xxx')
    .replaceAll(RegExp(r'\p{N}', unicode: true), '0');

/// The top shows the layout and the end how a table closes; more movements
/// would only reveal more about the user.
const int _firstRows = 40;
const int _lastRows = 8;

/// Reads [bytes] and hides everything personal, on the device.
Future<StatementSample> buildStatementSample(
  Uint8List bytes, {
  required Set<String> ownerNames,
  required DateTime now,
}) async {
  final censor = StatementCensor(ownerNames: ownerNames, now: now);
  final isPdf = bytes.length > 4 && bytes[0] == 0x25 && bytes[1] == 0x50;
  final rows = isPdf
      ? [
          for (final page in await readPdfWords(bytes))
            for (final line in groupPdfLines(page)) censor.pdfLine(line),
        ]
      : [
          for (final sheet in await readSheets(bytes))
            for (final row in sheet.rows)
              if (row.any((cell) => '${cell ?? ''}'.trim().isNotEmpty))
                censor.sheetRow(row),
        ];
  if (rows.isEmpty) {
    throw const StatementUnreadableException('Dosyada okunabilir yazı yok.');
  }
  return StatementSample(
    fileType: isPdf ? 'pdf' : (bytes[0] == 0x50 ? 'xlsx' : 'xls'),
    rows: rows.length <= _firstRows + _lastRows
        ? rows
        : [...rows.take(_firstRows), ...rows.skip(rows.length - _lastRows)],
  );
}

/// Hides every letter and digit except words that banks print on every
/// statement and recent dates.
///
/// Knowing what may stay is safer than recognizing what has to go: a name or a
/// shop nobody thought of is hidden as well.
class StatementCensor {
  StatementCensor({required Set<String> ownerNames, required this._now})
    : _ownerWords = {
        for (final name in ownerNames)
          ..._word.allMatches(name).map((m) => _fold(m.group(0)!)),
      };

  final Set<String> _ownerWords;
  final DateTime _now;

  static final RegExp _word = RegExp(r'\p{L}+', unicode: true);

  /// What is looked at as a whole: dates, times, amounts, then single words
  /// and numbers.
  static final RegExp _token = RegExp(
    r'(?<date>(?<!\d)\d{1,2}(?<sep>[./-])\d{1,2}\k<sep>(?:\d{4}|\d{2})'
    r'(?!\k<sep>?\d))|'
    r'(?<iso>(?<!\d|\d-)\d{4}-\d{2}-\d{2}(?!-?\d))|'
    r'(?<named>(?<!\d)\d{1,2} \p{L}+ \d{4}(?!\d))|'
    r'(?<time>(?<![\d:])\d{2}:\d{2}(?::\d{2})?(?![\d:]))|'
    r'(?<money>(?<![\d.,])\d+(?:[.,]\d{3})*[.,]\d{2}(?![\d.,]*\d))|'
    r'(?<word>\p{L}+)|'
    r'(?<digit>\p{N})',
    unicode: true,
  );

  SampleRow sheetRow(List<Object?> row) => SampleRow([
    for (final cell in row)
      cell is num
          ? SampleCell(_number(cell), isNumber: true)
          : SampleCell(text('${cell ?? ''}'.trim())),
  ]);

  /// Censors the whole line at once, since `3 Ekim 2026` is three words.
  SampleRow pdfLine(List<PdfWord> line) {
    final texts = text(line.map((word) => word.text).join(' ')).split(' ');
    return SampleRow([
      for (final (index, word) in line.indexed)
        SampleCell(texts[index], left: word.left, right: word.right),
    ], y: line.first.y);
  }

  String text(String value) => value.replaceAllMapped(_token, (match) {
    final token = match.group(0)!;
    final named = match as RegExpMatch;
    if (named.namedGroup('time') != null) return token;
    if (named.namedGroup('sep') case final separator?) {
      final [day, month, year] = [
        for (final part in token.split(separator)) int.parse(part),
      ];
      // `0012-10-12-25` is a number with a date's look at its end.
      final isPart = RegExp(
        '\\d${RegExp.escape(separator)}\$',
      ).hasMatch(value.substring(0, match.start));
      return !isPart && _isDate(year < 100 ? 2000 + year : year, month, day)
          ? token
          : _hideDigits(token);
    }
    if (named.namedGroup('iso') != null) {
      final [year, month, day] = [
        for (final part in token.split('-')) int.parse(part),
      ];
      return _isDate(year, month, day) ? token : _hideDigits(token);
    }
    if (named.namedGroup('named') != null) {
      final parts = token.split(' ');
      return _months.contains(_fold(parts[1])) &&
              _isRecent(int.parse(parts.last))
          ? token
          : parts
                .map((p) => _word.hasMatch(p) ? _wordText(p) : _hideDigits(p))
                .join(' ');
    }
    if (named.namedGroup('money') != null) return _hideMoney(token);
    if (named.namedGroup('word') != null) return _wordText(token);
    return '0';
  });

  /// Whether this is a day of the calendar, and a recent one.
  bool _isDate(int year, int month, int day) {
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day && _isRecent(year);
  }

  /// A date of birth must not stay just because it is a date.

  bool _isRecent(int year) => year > _now.year - 10 && year <= _now.year + 1;

  String _wordText(String word) {
    final folded = _fold(word);
    if (!_ownerWords.contains(folded) && _isBankWord(folded)) return word;
    return hideText(word);
  }

  static String _hideDigits(String text) => text.replaceAll(RegExp(r'\d'), '0');

  /// Keeps how amounts are written, but not how long they are.
  static String _hideMoney(String text) {
    final decimals = text.substring(text.length - 3);
    final whole = text.substring(0, text.length - 3);
    final separator = RegExp('[.,]').firstMatch(whole)?.group(0);
    return (separator == null ? '000' : '0${separator}000') +
        _hideDigits(decimals);
  }

  /// Excel counts days since 1900, so five digits are probably a date.
  static String _number(num value) {
    final sign = value < 0 ? '-' : '';
    final isWhole = value == value.roundToDouble();
    if (!isWhole) return '${sign}000.00';
    return value.abs() >= 10000 && value.abs() < 100000
        ? '${sign}00000'
        : '${sign}000';
  }

  static String _fold(String value) => MerchantNormalizer.foldTurkish(value);

  static bool _isBankWord(String word) =>
      _exactWords.contains(word) || _stems.hasMatch(word);

  static const Set<String> _months = {
    'ocak', 'subat', 'mart', 'nisan', 'mayis', 'haziran', 'temmuz', //
    'agustos', 'eylul', 'ekim', 'kasim', 'aralik',
  };

  static const Set<String> _exactWords = {
    // Banks and wallets.
    'akbank', 'albaraka', 'anadolubank', 'bbva', 'denizbank', 'emlak', //
    'enpara', 'fibabanka', 'finansbank', 'garanti', 'halkbank', 'hsbc', //
    'ing', 'ininal', 'isbank', 'isbankasi', 'kuveyt', 'odeabank', //
    'papara', 'paycell', 'qnb', 'sekerbank', 'teb', 'tosla', 'turkiye', //
    'vakif', 'vakifbank', 'vakiflar', 'yapi', 'yapikredi', 'ziraat', //
    // Short words, where an ending could make a name.
    'ad', 'adi', 'soyad', 'soyadi', 'no', 'nu', 'tc', 'tr', 'tl', 'try', //
    'usd', 'eur', 'gbp', 'iban', 'tckn', 'vkn', 'atm', 'pos', 'eft', //
    'fast', 'bsmv', 'kkdf', 'kur', 'kod', 'kodu', 'tip', 'tipi', 'tur', //
    'turu', 'net', 'brut', 'fis', 'saat', 'saati', 'sira', 'son', 'ilk', //
    'gun', 'gunu', 'ay', 'yil', 'sayin', 'sayfa', 'ek', 'as', 'com', //
    'www', 'http', 'https', 'araligi', 'bilgileri', 'para', 'alici', //
    'karsi', 'taraf', 've', 'ile', 'icin', 'veya', 'olan', 'itibariyla', //
    'yeri', 'sonu', 'basi', 'bireysel', 'anonim', 'merkez', 'mersis', //
    'sicil', 'swift', 'bic', 'is', //
    // Headers of files in English.
    'date', 'time', 'description', 'amount', 'balance', 'debit', //
    'credit', 'type', 'reference', 'account', 'statement', 'currency', //
    'transaction', 'number', 'name', 'branch', 'total', 'page',
  };

  /// Words that take endings: `hesap`, `hesabınız`, `hesapları`.
  static final RegExp _stems = RegExp(
    '^(?:aciklama|adres|alacak|bakiye|banka|baslangic|belge|birim|bitis|'
    'borc|cekme|cekim|dekont|detay|devir|devr|donem|doviz|ekstre|'
    'faiz|fatura|gelen|giden|gelir|gider|gonderen|harcama|hareket|havale|'
    'hesab|hesap|iade|iptal|islem|kanal|kart|kimlik|komisyon|kredi|'
    'kullanilabilir|limit|liste|masraf|mevduat|miktar|musteri|mutabakat|'
    'nakit|numara|odeme|odenen|olusturma|onceki|ozet|rapor|referans|'
    'sirket|sorgu|sube|tarih|tarif|telefon|toplam|transfer|tutar|ucret|'
    'unvan|vade|valor|vergi|virman|yatan|yatirim|yatirma|yatirilan|zaman)'
    '(?:[aeiu]|[sy][aeiu]|[iu]n|n[iu]n|l[ae]r|l[ae]r[iu]|[iu]?n[iu]z|'
    's[iu]n[iu]|[dt][ae]n?|l[iu]|s[iu]z|[iu]?m|[iu]n[ae]|[iu]n[iu]|'
    '[iu]m[ae]|[iu]md[ae]n|l[ae]r[iu]n[iu]z|[iu]n[iu]z[iu]n)?\$',
  );
}
