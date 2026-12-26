import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'statement_reader/statement_sheet.dart';

/// File picked by the user or injected by tests.
@immutable
class PickedStatementFile {
  const PickedStatementFile({required this.bytes, required this.fileName});

  final Uint8List bytes;
  final String fileName;
}

/// Abstraction for picking a statement file so widget tests can bypass native
/// file dialogs cleanly.
abstract class StatementFilePicker {
  Future<PickedStatementFile?> pickStatementFile();
}

class PlatformStatementFilePicker implements StatementFilePicker {
  const PlatformStatementFilePicker();

  static const int _maxBytes = 20 * 1024 * 1024;

  @override
  Future<PickedStatementFile?> pickStatementFile() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Ekstre Dosyası Seç',
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'xls', 'xlsx'],
    );
    if (picked == null) {
      return null;
    }
    final bytes = await picked.readAsBytes();
    if (bytes.length > _maxBytes) {
      throw const StatementUnreadableException(
        'Dosya boyutu 20 MB sınırını aşıyor.',
      );
    }
    return PickedStatementFile(bytes: bytes, fileName: picked.name);
  }
}

final statementFilePickerProvider = Provider<StatementFilePicker>((ref) {
  return const PlatformStatementFilePicker();
});
