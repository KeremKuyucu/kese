import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/statement_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/xls_workbook.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/xlsx_workbook.dart';
import 'package:flutter_test/flutter_test.dart';

/// The damage is kept small here: these files are read in a moment even by code
/// that follows them blindly. Real ones could name billions instead.
void main() {
  final sample = File('test/fixtures/isbank_ornek.xls').readAsBytesSync();
  final refused = throwsA(isA<StatementUnreadableException>());

  // The last two would have asked for more cells than fit in any memory.
  final outside = ['XFE1', 'ZZZZ1', 'ZZZZZZZZ1', '${'Z' * 40}1'];

  const endOfChain = 0xFFFFFFFE;
  const unused = 0xFFFFFFFF;

  /// An `.xls` whose workbook is short enough for the 64-byte pieces.
  Uint8List smallXls(
    List<int> workbook, {
    int? declaredSize,
    int cutoff = 4096,
    int secondPiece = endOfChain,
    int miniShift = 6,
  }) {
    final bytes = Uint8List(512 * 5);
    final data = ByteData.sublistView(bytes);
    void u16(int at, int value) => data.setUint16(at, value, Endian.little);
    void u32(int at, int value) => data.setUint32(at, value, Endian.little);
    bytes.setAll(0, [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]);
    u16(30, 9);
    u16(32, miniShift);
    u32(48, 1); // Directory.
    u32(56, cutoff);
    u32(60, 2); // Table of the small pieces.
    u32(68, endOfChain);
    for (var i = 0; i < 109; i++) {
      u32(76 + i * 4, i == 0 ? 0 : unused);
    }
    for (var i = 0; i < 128; i++) {
      u32(512 + i * 4, i == 0 ? 0xFFFFFFFD : (i < 4 ? endOfChain : unused));
      u32(512 * 3 + i * 4, i == 0 ? 1 : (i == 1 ? secondPiece : unused));
    }
    void entry(int index, String name, int start, int size) {
      final at = 1024 + index * 128;
      for (final (i, unit) in name.codeUnits.indexed) {
        u16(at + i * 2, unit);
      }
      u16(at + 64, name.length * 2 + 2);
      u32(at + 116, start);
      u32(at + 120, size);
    }

    entry(0, 'Root Entry', 3, 512);
    entry(1, 'Workbook', 0, declaredSize ?? workbook.length);
    bytes.setAll(512 * 4, workbook);
    return bytes;
  }

  List<int> record(int id, List<int> content) => [
    id & 0xFF, id >> 8, content.length & 0xFF, content.length >> 8, //
    ...content,
  ];

  /// A whole number in a cell.
  List<int> cell(int row, int column, int value) => record(0x027E, [
    row & 0xFF, row >> 8, column & 0xFF, column >> 8, 0, 0, //
    (value << 2 | 2) & 0xFF, value >> 6, 0, 0,
  ]);

  final begin = record(0x0809, [0, 6, 0x10, 0]);
  final end = record(0x000A, const []);

  test('a small .xls is read', () {
    final sheet = readXls(
      smallXls([...begin, ...cell(0, 0, 5), ...cell(0, 2, 7), ...end]),
    ).single;
    expect(sheet.rows, [
      [5, null, 7],
    ]);
  });

  test('an .xls cell outside the sheet is refused', () {
    // 256 columns is all the format has.
    expect(
      () => readXls(smallXls([...begin, ...cell(0, 65535, 7), ...end])),
      refused,
    );
  });

  test('an .xls whose pieces go round in a circle is refused', () {
    expect(
      () => readXls(
        smallXls(
          [...begin, ...cell(0, 0, 5), ...end],
          declaredSize: 0x8000,
          cutoff: 0x10000,
          secondPiece: 0,
        ),
      ),
      refused,
    );
  });

  test('an .xls whose sector table goes round in a circle is refused', () {
    final file = smallXls([...begin, ...cell(0, 0, 5), ...end]);
    final bytes = Uint8List(file.length + 512)..setAll(0, file);
    final data = ByteData.sublistView(bytes);
    // The added sector names itself as the next one, as often as is asked for.
    data.setUint32(68, 4, Endian.little);
    data.setUint32(72, 100, Endian.little);
    data.setUint32(file.length + 127 * 4, 4, Endian.little);
    expect(() => readXls(bytes), refused);
  });

  test('impossible sector sizes are refused', () {
    for (final (at, shift) in [
      (30, 0),
      (30, 40),
      (30, 64),
      (32, 3),
      (32, 64),
    ]) {
      // Pieces of no size, in a circle, would never end.
      final bytes = smallXls([
        ...begin,
        ...cell(0, 0, 5),
        ...end,
      ], secondPiece: 0);
      ByteData.sublistView(bytes).setUint16(at, shift, Endian.little);
      expect(() => readXls(bytes), refused, reason: '$at: $shift');
    }
  });

  test('random damage to an .xls is read or refused, but quickly', () {
    final random = Random(1);
    for (var round = 0; round < 150; round++) {
      final bytes = Uint8List.fromList(sample);
      for (var i = 0; i < 1 + round % 20; i++) {
        // Half of it in the header, where it does the most harm.
        final limit = round.isEven ? 512 : bytes.length;
        bytes[random.nextInt(limit - 8) + 8] = random.nextInt(256);
      }
      final watch = Stopwatch()..start();
      try {
        readXls(bytes);
      } on StatementUnreadableException {
        // Fine too.
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    }
  });

  Uint8List xlsx(String sheet) => Uint8List.fromList(
    ZipEncoder().encode(
      Archive()..addFile(
        ArchiveFile.string(
          'xl/worksheets/sheet1.xml',
          '<worksheet><sheetData>$sheet</sheetData></worksheet>',
        ),
      ),
    ),
  );

  test('an .xlsx cell outside the sheet is refused', () {
    List<StatementSheet> read(String reference) =>
        readXlsx(xlsx('<row r="1"><c r="$reference"><v>7</v></c></row>'));
    expect(read('XFD1').single.rows.single.last, 7);
    for (final reference in outside) {
      expect(() => read(reference), refused, reason: reference);
    }
  });

  test('an .xlsx whose rows are nearly all padding is refused', () {
    final rows = '<row><c r="XFD1"><v>7</v></c></row>' * 400;
    expect(() => readXlsx(xlsx(rows)), refused);
  });

  test('an .xlsx that unpacks to far too much is refused', () {
    final bytes = xlsx('<row r="1"/>${' ' * (40 * 1024 * 1024)}');
    expect(bytes.length, lessThan(1024 * 1024));
    expect(() => readXlsx(bytes), refused);
  });
}
