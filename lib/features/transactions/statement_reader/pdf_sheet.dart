import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/utils/merchant_normalizer.dart';
import 'statement_sheet.dart';

/// Reads the transaction table of a text based PDF.
///
/// PDFs have no cells, only words with positions. Columns come from the table
/// header, rows from the dates in the first column.
Future<StatementSheet> readPdf(Uint8List bytes) async =>
    buildPdfSheet(await readPdfWords(bytes));

/// The words of every page with their positions.
Future<List<List<PdfWord>>> readPdfWords(Uint8List bytes) async {
  final PdfDocument document;
  try {
    await pdfrxFlutterInitialize();
    document = await PdfDocument.openData(bytes);
  } on PdfPasswordException {
    throw const StatementUnreadableException(
      'PDF parolalı. Parolasız bir kopyasını seçin.',
    );
  } on Object catch (error) {
    debugPrint('PDF açılamadı: $error');
    throw const StatementUnreadableException(
      'PDF açılamadı. Dosya bozuk olabilir.',
    );
  }
  try {
    final pages = <List<PdfWord>>[];
    for (final page in document.pages) {
      final text = await page.loadText();
      if (text != null) pages.add(_words(text, page.height));
    }
    if (pages.every((words) => words.isEmpty)) {
      throw const StatementUnreadableException(
        'Bu PDF taranmış bir görüntü, içinde okunabilir yazı yok.',
      );
    }
    return pages;
  } finally {
    await document.dispose();
  }
}

List<PdfWord> _words(PdfPageRawText raw, double pageHeight) {
  final text = raw.fullText;
  final words = <PdfWord>[];
  var start = 0;
  for (var i = 0; i <= text.length; i++) {
    if (i < text.length && text[i].trim().isNotEmpty) continue;
    if (i > start) {
      final first = raw.charRects[start];
      final last = raw.charRects[i - 1];
      words.add(
        PdfWord(
          text.substring(start, i),
          left: first.left,
          right: last.right,
          y: pageHeight - first.bottom,
        ),
      );
    }
    start = i + 1;
  }
  return words;
}

/// A word on a page; [y] grows downwards.
@immutable
class PdfWord {
  const PdfWord(
    this.text, {
    required this.left,
    required this.right,
    required this.y,
  });

  final String text;
  final double left;
  final double right;
  final double y;
}

class _Column {
  _Column(this.left, this.right, this.label);

  final double left;
  final double right;
  final String label;

  late final String _folded = MerchantNormalizer.foldTurkish(label);

  bool get isMoney =>
      _folded.contains('tutar') ||
      _folded.contains('bakiye') ||
      _folded.contains('borc') ||
      _folded.contains('alacak');
  bool get isDescription => _folded.startsWith('aciklama');

  double distanceTo(PdfWord word) {
    if (word.right < left) return left - word.right;
    if (word.left > right) return word.left - right;
    return 0;
  }
}

/// Banks also write a minus as `−` or `–`.
final RegExp _money = RegExp(r'^[+\-−–]?\d{1,3}(?:\.?\d{3})*,\d{2}$');
final RegExp _sign = RegExp(r'^[+\-−–]$');
final RegExp _date = RegExp(r'^\d{2}[./-]\d{2}[./-]\d{2,4}');

/// Times and page numbers, which say nothing about an amount.
final RegExp _timeOrPage = RegExp(
  r'^\d{1,2}(?::\d{2}){1,2}$|^\d{1,2}(?:/\d{1,2})?$',
);

String _withPlainMinus(String text) => text.replaceFirst(RegExp('^[−–]'), '-');

bool _isFirstColumnDate(PdfWord word, List<_Column> columns) =>
    _date.hasMatch(word.text) && columns.first.distanceTo(word) <= 25;

/// The dates that begin a movement.

///
/// A date printed at the edge of a page may stand in the first column too, but
/// has no amount. Anything near a date that could be one makes it a movement:
/// a row must not get lost only because it could not be read.
List<PdfWord> _findAnchors(List<PdfWord> words, List<_Column> columns) {
  final dates = [
    for (final word in words)
      if (_isFirstColumnDate(word, columns)) word,
  ];
  final withAmount = <PdfWord>{};
  if (dates.isEmpty) return dates;
  for (final word in words) {
    if (_date.hasMatch(word.text) || _timeOrPage.hasMatch(word.text)) continue;
    final isUnderMoney = columns.any(
      (column) => column.isMoney && column.distanceTo(word) <= 25,
    );
    // Elsewhere a footer may have phone and registry numbers.
    if (!word.text.contains(
      isUnderMoney ? RegExp(r'\d') : RegExp(r'\d[.,]\d{2}'),
    )) {
      continue;
    }
    final nearest = dates.reduce(
      (a, b) => (b.y - word.y).abs() < (a.y - word.y).abs() ? b : a,
    );
    if ((nearest.y - word.y).abs() <= 30) withAmount.add(nearest);
  }
  return dates.where(withAmount.contains).toList();
}

/// Rebuilds table rows from positioned words.
@visibleForTesting
StatementSheet buildPdfSheet(List<List<PdfWord>> pages) {
  final rows = <List<Object?>>[];
  List<_Column>? columns;

  for (final words in pages) {
    final header = _findHeader(words);
    if (header != null) {
      columns = header.columns;
      rows
        ..addAll(
          _plainLines(
            words.where((w) => w.y < header.top),
            indent: header.columns.length,
          ),
        )
        ..add([for (final column in header.columns) column.label]);
    }
    if (columns == null) {
      rows.addAll(_plainLines(words));
      continue;
    }
    final body = [
      for (final word in words)
        if (header == null || word.y > header.bottom) word,
    ];
    final anchors = _findAnchors(body, columns);
    // Lines with a date that is no movement are not part of the table either.
    bool isStray(PdfWord word) =>
        _isFirstColumnDate(word, columns!) && !anchors.contains(word);
    final others = {
      for (final line in groupPdfLines(body))
        if (line.any(isStray)) ...line,
    };
    final table = _tableRows(
      [
        for (final word in body)
          if (!others.contains(word)) word,
      ],
      anchors,
      columns,
    );
    // A lost first or last row would not show up in the running balance.
    final dated = _findAnchors([
      for (final word in words)
        if (word.y > (header?.top ?? 0)) word,
    ], columns);
    if (dated.length != table.length) {
      throw const StatementUnreadableException(
        'PDF tablosundaki bazı satırlar ayrıştırılamadı.',
      );
    }
    final tableEnd = anchors.fold(0.0, (y, w) => w.y + 30 > y ? w.y + 30 : y);
    rows
      ..addAll(table)
      ..addAll(
        _plainLines(
          body.where((w) => w.y > tableEnd || others.contains(w)),
          // A date that begins such a line must not be taken for a movement.
          indent: columns.length,
        ),
      );
  }
  return StatementSheet(rows);
}

/// Text outside the table: every line split at wide gaps, then every piece
/// joined with the one right below it, because long names wrap. [indent] is the
/// number of columns to leave empty.
List<List<Object?>> _plainLines(Iterable<PdfWord> words, {int indent = 0}) {
  final empty = List<Object?>.filled(indent, null);
  final lines = <List<PdfWord>>[];
  for (final line in groupPdfLines(words)) {
    final pieces = <PdfWord>[];
    for (final word in line) {
      if (pieces.isNotEmpty && word.left - pieces.last.right < 8) {
        final last = pieces.removeLast();
        pieces.add(
          PdfWord(
            '${last.text} ${word.text}',
            left: last.left,
            right: word.right,
            y: last.y,
          ),
        );
      } else {
        pieces.add(word);
      }
    }
    lines.add(pieces);
  }
  return [
    for (final line in lines) [...empty, for (final piece in line) piece.text],
    for (var i = 0; i + 1 < lines.length; i++)
      for (final piece in lines[i])
        for (final below in lines[i + 1])
          if ((below.left - piece.left).abs() < 3)
            [...empty, '${piece.text} ${below.text}'],
  ];
}

/// Groups words that sit on the same text line, left to right.
List<List<PdfWord>> groupPdfLines(Iterable<PdfWord> words) {
  final sorted = words.toList()..sort((a, b) => a.y.compareTo(b.y));
  final lines = <List<PdfWord>>[];
  for (final word in sorted) {
    if (lines.isEmpty || word.y - lines.last.first.y > 3.5) {
      lines.add([word]);
    } else {
      lines.last.add(word);
    }
  }
  for (final line in lines) {
    line.sort((a, b) => a.left.compareTo(b.left));
  }
  return lines;
}

({List<_Column> columns, double top, double bottom})? _findHeader(
  List<PdfWord> words,
) {
  for (final anchor in words) {
    if (!MerchantNormalizer.foldTurkish(anchor.text).startsWith('aciklama')) {
      continue;
    }
    // The first movement may sit right below the header.
    final firstRow = words
        .where((w) => w.y > anchor.y + 3 && _date.hasMatch(w.text))
        .fold(double.infinity, (y, w) => w.y < y ? w.y : y);
    final band = [
      for (final word in words)
        if ((word.y - anchor.y).abs() <= 10 && word.y < firstRow - 4) word,
    ];
    final folded = band.map((w) => MerchantNormalizer.foldTurkish(w.text));
    if (!folded.any((t) => t.startsWith('tarih') || t.startsWith('zaman')) ||
        !folded.any((t) => t.startsWith('bakiye')) ||
        !folded.any((t) => t.startsWith('tutar'))) {
      continue;
    }
    // Stacked header words overlap sideways; words of one label sit closer
    // together than one letter, neighbouring columns further apart.
    band.sort((a, b) => a.left.compareTo(b.left));
    final groups = <List<PdfWord>>[];
    var right = double.negativeInfinity;
    for (final word in band) {
      final letter = (word.right - word.left) / word.text.length;
      if (word.left - right < letter) {
        groups.last.add(word);
      } else {
        groups.add([word]);
      }
      if (word.right > right) right = word.right;
    }
    return (
      columns: [
        for (final group in groups)
          _Column(
            group.first.left,
            group.map((w) => w.right).reduce((a, b) => a > b ? a : b),
            groupPdfLines(group).expand((l) => l).map((w) => w.text).join(' '),
          ),
      ],
      top: band.map((w) => w.y).reduce((a, b) => a < b ? a : b),
      bottom: band.map((w) => w.y).reduce((a, b) => a > b ? a : b),
    );
  }
  return null;
}

List<List<Object?>> _tableRows(
  List<PdfWord> words,
  List<PdfWord> anchors,
  List<_Column> columns,
) {
  if (anchors.isEmpty) return const [];

  final cells = [
    for (final _ in anchors)
      List<List<PdfWord>>.generate(columns.length, (_) => []),
  ];
  int nearestRow(double y) {
    var best = 0;
    for (var i = 1; i < anchors.length; i++) {
      if ((anchors[i].y - y).abs() < (anchors[best].y - y).abs()) best = i;
    }
    return best;
  }

  // Amounts are right aligned and may be far from their header's left edge.
  final used = <PdfWord>{};
  for (final word in words.where((w) => _money.hasMatch(w.text))) {
    final column = _nearest(columns, word);
    if (!column.isMoney || column.distanceTo(word) > 25) continue;
    final row = nearestRow(word.y);
    if ((anchors[row].y - word.y).abs() > 6) continue;
    var value = PdfWord(
      _withPlainMinus(word.text),
      left: word.left,
      right: word.right,
      y: word.y,
    );
    for (final other in words) {
      if ((other.y - word.y).abs() > 5) continue;
      final gapBefore = word.left - other.right;
      if (_sign.hasMatch(other.text) && gapBefore > -1 && gapBefore < 8) {
        used.add(other);
        value = PdfWord(
          '${_withPlainMinus(other.text)}${word.text}',

          left: other.left,
          right: word.right,
          y: word.y,
        );
      }
      final gapAfter = other.left - word.right;
      if (other.text == 'TL' && gapAfter > -1 && gapAfter < 8) used.add(other);
    }
    used.add(word);
    cells[row][columns.indexOf(column)].add(value);
  }

  // Everything else is left aligned: it belongs to the last column that starts
  // before it. Long descriptions wrap around the line holding the date.
  final texts = <int, List<PdfWord>>{};
  for (final word in words) {
    if (used.contains(word)) continue;
    var column = 0;
    for (var i = 1; i < columns.length; i++) {
      if (columns[i].left - 6 <= word.left) column = i;
    }
    // A wide description may run underneath the next header.
    if (column > 0 && columns[column].isMoney && !_money.hasMatch(word.text)) {
      final description = columns.lastIndexWhere(
        (c) => c.isDescription,
        column,
      );
      if (description >= 0) column = description;
    }
    (texts[column] ??= []).add(word);
  }
  for (final MapEntry(key: column, value: columnWords) in texts.entries) {
    final maxDistance = columns[column].isDescription ? 30 : 6;
    for (final line in groupPdfLines(columnWords)) {
      final row = nearestRow(line.first.y);
      if ((anchors[row].y - line.first.y).abs() > maxDistance) continue;
      cells[row][column].addAll(line);
    }
  }

  return [
    for (final row in cells)
      [for (final cell in row) cell.map((w) => w.text).join(' ')],
  ];
}

_Column _nearest(List<_Column> columns, PdfWord word) =>
    columns.reduce((a, b) => b.distanceTo(word) < a.distanceTo(word) ? b : a);
