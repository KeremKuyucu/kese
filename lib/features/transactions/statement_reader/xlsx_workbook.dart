import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'statement_sheet.dart';

/// Reads cell values from `.xlsx` workbooks.
List<StatementSheet> readXlsx(Uint8List bytes) {
  try {
    final archive = ZipDecoder().decodeBytes(bytes);
    XmlDocument? open(String name) {
      final content = archive.findFile(name)?.readBytes();
      return content == null ? null : XmlDocument.parse(utf8.decode(content));
    }

    final strings = [
      for (final item
          in open('xl/sharedStrings.xml')
                  ?.findAllElements('si', namespaceUri: '*') ??
              const <XmlElement>[])
        _text(item),
    ];
    final names = [
      for (final file in archive.files)
        if (RegExp(r'^xl/worksheets/[^/]+\.xml$').hasMatch(file.name))
          file.name,
    ]..sort();

    return [
      for (final name in names)
        StatementSheet([
          for (final row in open(
            name,
          )!.findAllElements('row', namespaceUri: '*'))
            _row(row, strings),
        ]),
    ];
  } on Object {
    throw const StatementUnreadableException(
      'Excel dosyası açılamadı. Dosya bozuk veya parolalı olabilir.',
    );
  }
}

/// Joins text runs, leaving out phonetic hints.
String _text(XmlElement element) => [
  for (final run in element.findAllElements('t', namespaceUri: '*'))
    if (run.parentElement?.localName != 'rPh') run.innerText,
].join();

List<Object?> _row(XmlElement row, List<String> strings) {
  final cells = <Object?>[];
  for (final cell in row.childElements.where((e) => e.localName == 'c')) {
    final column = _columnIndex(cell.getAttribute('r')) ?? cells.length;
    while (cells.length <= column) {
      cells.add(null);
    }
    final value = cell.childElements
        .where((e) => e.localName == 'v')
        .firstOrNull
        ?.innerText;
    cells[column] = switch (cell.getAttribute('t')) {
      's' => value == null ? null : strings[int.parse(value)],
      'inlineStr' => _text(cell),
      'str' || 'd' || 'b' || 'e' => value,
      _ => value == null ? null : num.tryParse(value) ?? value,
    };
  }
  return cells;
}

/// Zero-based column of a reference such as `AB12`.
int? _columnIndex(String? reference) {
  if (reference == null) return null;
  var index = 0;
  for (final unit in reference.codeUnits) {
    if (unit < 0x41 || unit > 0x5A) break;
    index = index * 26 + unit - 0x40;
  }
  return index == 0 ? null : index - 1;
}
