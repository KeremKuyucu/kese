import 'dart:typed_data';

import 'statement_sheet.dart';

/// Reads cell values from legacy Excel 97-2003 (`.xls`, BIFF8) workbooks.
///
/// Turkish banks still export this format and no maintained Dart package reads
/// it. Only values are read; formatting and formulas are ignored.
List<StatementSheet> readXls(Uint8List bytes) {
  try {
    return _BiffReader(_CompoundFile(bytes).workbook()).sheets();
  } on StatementUnreadableException {
    rethrow;
  } on Object {
    throw const StatementUnreadableException(
      'Excel dosyası açılamadı. Dosya bozuk olabilir.',
    );
  }
}

/// Minimal OLE2 container reader: finds the workbook stream inside the file.
class _CompoundFile {
  _CompoundFile(this._bytes) : _data = ByteData.sublistView(_bytes) {
    if (_bytes.length < 512 || _data.getUint32(0) != 0xD0CF11E0) {
      throw const StatementUnreadableException(
        'Bu dosya Excel biçiminde değil.',
      );
    }
    // The only sizes there are. Others would make the steps below stand still
    // or leave the file.
    final shift = _u16(30);
    if ((shift != 9 && shift != 12) || _u16(32) != 6) {
      throw const FormatException('Sector size');
    }
    _sectorSize = 1 << shift;
    final fatSectors = <int>[
      for (var i = 0; i < 109; i++)
        if (_u32(76 + i * 4) < _endOfChain) _u32(76 + i * 4),
    ];
    var difat = _u32(68);
    for (var left = _u32(72); left > 0 && difat < _endOfChain; left--) {
      final start = _offset(difat);
      final perSector = _sectorSize ~/ 4 - 1;
      for (var i = 0; i < perSector; i++) {
        final sector = _u32(start + i * 4);
        if (sector < _endOfChain) fatSectors.add(sector);
      }
      if (fatSectors.length > _sectorCount) {
        throw const FormatException('Sector table loop');
      }
      difat = _u32(start + perSector * 4);
    }
    for (final sector in fatSectors) {
      for (var i = 0; i < _sectorSize ~/ 4; i++) {
        _fat.add(_u32(_offset(sector) + i * 4));
      }
    }
  }

  static const int _endOfChain = 0xFFFFFFFA;

  final Uint8List _bytes;
  final ByteData _data;
  final List<int> _fat = [];
  late final int _sectorSize;
  static const int _miniSectorSize = 64;

  /// No chain can be longer than this without going round in a circle.
  int get _sectorCount => _bytes.length ~/ _sectorSize + 1;

  int _u16(int at) => _data.getUint16(at, Endian.little);
  int _u32(int at) => _data.getUint32(at, Endian.little);
  int _offset(int sector) => (sector + 1) * _sectorSize;

  Uint8List _chain(int first) {
    final out = BytesBuilder(copy: false);
    var sector = first;
    for (var guard = 0; sector < _endOfChain; guard++) {
      if (guard > _sectorCount) throw const FormatException('FAT loop');
      final start = _offset(sector);
      final end = start + _sectorSize;
      out.add(
        Uint8List.sublistView(
          _bytes,
          start,
          end > _bytes.length ? _bytes.length : end,
        ),
      );
      sector = _fat[sector];
    }
    return out.takeBytes();
  }

  Uint8List workbook() {
    final directory = _chain(_u32(48));
    final entries = ByteData.sublistView(directory);
    int? start;
    var size = 0;
    var miniStreamStart = 0;
    for (var at = 0; at + 128 <= directory.length; at += 128) {
      final nameLength = entries.getUint16(at + 64, Endian.little);
      if (nameLength < 2 || nameLength > 64) continue;
      final name = String.fromCharCodes([
        for (var i = 0; i < nameLength - 2; i += 2)
          entries.getUint16(at + i, Endian.little),
      ]);
      if (at == 0) miniStreamStart = entries.getUint32(116, Endian.little);
      if (name == 'Workbook' || name == 'Book') {
        start = entries.getUint32(at + 116, Endian.little);
        size = entries.getUint32(at + 120, Endian.little);
      }
    }
    if (start == null) {
      throw const StatementUnreadableException(
        'Excel dosyası parolalı veya desteklenmeyen bir biçimde.',
      );
    }
    if (size >= _u32(56)) {
      return Uint8List.sublistView(_chain(start), 0, size);
    }

    // Small streams live in 64-byte pieces inside the root entry's stream.
    final miniFat = ByteData.sublistView(_chain(_u32(60)));
    final miniStream = _chain(miniStreamStart);
    final out = BytesBuilder(copy: false);
    for (var sector = start; sector < _endOfChain && out.length < size;) {
      if (out.length > miniStream.length) {
        throw const FormatException('Mini FAT loop');
      }
      final from = sector * _miniSectorSize;
      out.add(Uint8List.sublistView(miniStream, from, from + _miniSectorSize));
      sector = miniFat.getUint32(sector * 4, Endian.little);
    }
    return Uint8List.sublistView(out.takeBytes(), 0, size);
  }
}

class _BiffReader {
  _BiffReader(this._stream) : _data = ByteData.sublistView(_stream);

  final Uint8List _stream;
  final ByteData _data;
  final List<String> _strings = [];

  List<StatementSheet> sheets() {
    final result = <StatementSheet>[];
    var cells = <int, Map<int, Object>>{};
    (int, int)? formulaCell;
    var isFirstRecord = true;

    var at = 0;
    while (at + 4 <= _stream.length) {
      final id = _data.getUint16(at, Endian.little);
      final length = _data.getUint16(at + 2, Endian.little);
      final start = at + 4;
      at = start + length;
      if (at > _stream.length) break;
      final record = ByteData.sublistView(_stream, start, at);

      void put(int row, int column, Object value) {
        if (column >= _maxColumns) throw const FormatException('Column');
        (cells[row] ??= {})[column] = value;
      }

      int u16(int offset) => record.getUint16(offset, Endian.little);

      switch (id) {
        case 0x0809: // BOF
          if (isFirstRecord && u16(0) != 0x0600) {
            throw const StatementUnreadableException(
              'Excel dosyası çok eski bir sürümde. XLSX veya PDF deneyin.',
            );
          }
          isFirstRecord = false;
          cells = {};
        case 0x002F: // FILEPASS
          throw const StatementUnreadableException(
            'Excel dosyası parolalı. Parolasız bir kopyasını seçin.',
          );
        case 0x00FC: // SST, continued in the records right after it
          final parts = [Uint8List.sublistView(_stream, start, at)];
          while (at + 4 <= _stream.length &&
              _data.getUint16(at, Endian.little) == 0x003C) {
            final size = _data.getUint16(at + 2, Endian.little);
            parts.add(Uint8List.sublistView(_stream, at + 4, at + 4 + size));
            at += 4 + size;
          }
          _strings.addAll(_SharedStrings(parts).read());
        case 0x00FD: // LABELSST
          put(u16(0), u16(2), _strings[record.getUint32(6, Endian.little)]);
        case 0x0203: // NUMBER
          put(u16(0), u16(2), record.getFloat64(6, Endian.little));
        case 0x027E: // RK
          put(u16(0), u16(2), _rk(record.getUint32(6, Endian.little)));
        case 0x00BD: // MULRK
          for (var i = 0; i < (length - 6) ~/ 6; i++) {
            final value = record.getUint32(4 + i * 6 + 2, Endian.little);
            put(u16(0), u16(2) + i, _rk(value));
          }
        case 0x0204: // LABEL
          put(u16(0), u16(2), _inlineString(record, 6));
        case 0x0006: // FORMULA, text results follow in a STRING record
          if (u16(12) == 0xFFFF) {
            formulaCell = (u16(0), u16(2));
          } else {
            put(u16(0), u16(2), record.getFloat64(6, Endian.little));
          }
        case 0x0207: // STRING
          if (formulaCell case (final row, final column)) {
            put(row, column, _inlineString(record, 0));
            formulaCell = null;
          }
        case 0x000A: // EOF
          if (cells.isNotEmpty) {
            result.add(StatementSheet(_toRows(cells)));
            cells = {};
          }
      }
    }
    return result;
  }

  /// The format has no more columns than this.
  static const int _maxColumns = 256;

  int _cellCount = 0;

  List<List<Object?>> _toRows(Map<int, Map<int, Object>> cells) {
    final rowIndexes = cells.keys.toList()..sort();
    final rows = <List<Object?>>[];
    for (final index in rowIndexes) {
      final row = cells[index]!;
      final width = row.keys.reduce((a, b) => a > b ? a : b) + 1;
      _cellCount += width;
      if (_cellCount > maxSheetCells) throw const FormatException('Cells');
      rows.add(List<Object?>.generate(width, (column) => row[column]));
    }
    return rows;
  }

  static double _rk(int raw) {
    final double value;
    if (raw & 2 != 0) {
      value = (raw.toSigned(32) >> 2).toDouble();
    } else {
      final buffer = ByteData(8)..setUint32(4, raw & 0xFFFFFFFC, Endian.little);
      value = buffer.getFloat64(0, Endian.little);
    }
    return raw & 1 != 0 ? value / 100 : value;
  }

  static String _inlineString(ByteData record, int at) {
    final length = record.getUint16(at, Endian.little);
    final isWide = record.getUint8(at + 2) & 1 != 0;
    return String.fromCharCodes([
      for (var i = 0; i < length; i++)
        isWide
            ? record.getUint16(at + 3 + i * 2, Endian.little)
            : record.getUint8(at + 3 + i),
    ]);
  }
}

/// Decodes the shared string table, whose strings may be split anywhere across
/// CONTINUE records. A split inside characters repeats the width flag.
class _SharedStrings {
  _SharedStrings(this._parts);

  final List<Uint8List> _parts;
  int _part = 0;
  int _at = 0;

  bool get _partEnded => _at >= _parts[_part].length;

  int _byte() {
    while (_partEnded) {
      _part++;
      _at = 0;
    }
    return _parts[_part][_at++];
  }

  int _u16() => _byte() | _byte() << 8;
  int _u32() => _u16() | _u16() << 16;

  List<String> read() {
    _u32(); // Total references, not needed.
    final count = _u32();
    return [for (var i = 0; i < count; i++) _string()];
  }

  String _string() {
    final length = _u16();
    final flags = _byte();
    var isWide = flags & 1 != 0;
    final formattingRuns = flags & 8 != 0 ? _u16() : 0;
    final phoneticSize = flags & 4 != 0 ? _u32() : 0;
    final units = <int>[];
    while (units.length < length) {
      if (_partEnded) isWide = _byte() & 1 != 0;
      units.add(isWide ? _u16() : _byte());
    }
    for (var i = 0; i < formattingRuns * 4 + phoneticSize; i++) {
      _byte();
    }
    return String.fromCharCodes(units);
  }
}
