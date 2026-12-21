import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/supabase_config.dart';
import '../auth/auth_providers.dart';
import 'statement_extract_service.dart';

/// Abstraction for picking a statement file so widget tests can bypass native
/// file dialogs cleanly.
abstract class StatementFilePicker {
  Future<PickedStatementFile?> pickStatementFile();
}

class PlatformStatementFilePicker implements StatementFilePicker {
  const PlatformStatementFilePicker();

  static const List<String> _allowedExtensions = [
    'png',
    'jpg',
    'jpeg',
    'webp',
    'pdf',
    'xls',
    'xlsx',
  ];

  @override
  Future<PickedStatementFile?> pickStatementFile() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Ekstre Dosyası Seç',
      type: FileType.custom,
      allowedExtensions: _allowedExtensions,
    );
    if (picked == null) {
      return null;
    }
    final mimeType = inferStatementMimeType(picked.name);
    if (mimeType == null) {
      throw const StatementExtractException(
        'Desteklenmeyen dosya türü. PNG, JPG, WEBP, PDF, XLS veya XLSX seçin.',
      );
    }
    final bytes = await picked.readAsBytes();
    if (bytes.length > SupabaseConfig.maxExtractFileSizeBytes) {
      throw const StatementExtractException(
        'Dosya boyutu 20 MB sınırını aşıyor.',
      );
    }
    return PickedStatementFile(
      bytes: bytes,
      fileName: picked.name,
      mimeType: mimeType,
    );
  }
}

final statementFilePickerProvider = Provider<StatementFilePicker>((ref) {
  return const PlatformStatementFilePicker();
});

final statementExtractServiceProvider = Provider<StatementExtractService>((
  ref,
) {
  return HttpStatementExtractService(
    getAccessToken: () => ref.read(authServiceProvider).currentAccessToken,
  );
});
