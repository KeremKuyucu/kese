import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/config/supabase_config.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_extract_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_extract_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

class _FakeFilePicker implements StatementFilePicker {
  _FakeFilePicker(this.file);

  final PickedStatementFile? file;

  @override
  Future<PickedStatementFile?> pickStatementFile() async => file;
}

class _FakeExtractService implements StatementExtractService {
  _FakeExtractService(this.response);

  final StatementExtractResponse response;
  String? lastCustomTerms;
  int? lastRedactedRegions;

  @override
  Future<StatementExtractResponse> extract({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? customRedactTerms,
    int redactedRegionsCount = 0,
  }) async {
    lastCustomTerms = customRedactTerms;
    lastRedactedRegions = redactedRegionsCount;
    return response;
  }
}

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  group('HttpStatementExtractService', () {
    test('sends JWT Bearer header and multipart payload to kuyucu.dev', () async {
      late http.BaseRequest captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'period': '2026-12',
              'expenses': [
                {
                  'date': '2026-12-20',
                  'description': 'Zara Giyim',
                  'amount': 1250.5,
                  'category': 'Giyim',
                  'installment': '2/4',
                },
              ],
            },
            'redaction': {
              'applied': true,
              'method': 'pdf_text_redaction',
              'summary': {'totalRedactions': 5},
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = HttpStatementExtractService(
        getAccessToken: () => 'test-jwt-123',
        httpClient: client,
      );

      final result = await service.extract(
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        fileName: 'ekstre.pdf',
        mimeType: 'application/pdf',
        customRedactTerms: 'Kerem, Kadıköy',
        redactedRegionsCount: 2,
      );

      expect(captured.method, 'POST');
      expect(captured.url.toString(), SupabaseConfig.extractApiUrl);
      expect(captured.headers['Authorization'], 'Bearer test-jwt-123');
      expect(result.period, '2026-12');
      expect(result.expenses.length, 1);
      expect(result.expenses.first.description, 'Zara Giyim');
      expect(result.expenses.first.installment, '2/4');
      expect(result.redaction?.totalRedactions, 5);
    });

    test('maps 401 and 422 responses and rejects files over 20 MB', () async {
      final unauthService = HttpStatementExtractService(
        getAccessToken: () => 'expired-token',
        httpClient: MockClient(
          (_) async => http.Response('{"error":"Unauthorized"}', 401),
        ),
      );
      await expectLater(
        unauthService.extract(
          bytes: Uint8List.fromList([1]),
          fileName: 'a.pdf',
          mimeType: 'application/pdf',
        ),
        throwsA(
          isA<StatementExtractException>().having(
            (e) => e.statusCode,
            'statusCode',
            401,
          ),
        ),
      );

      final scannedPdfService = HttpStatementExtractService(
        getAccessToken: () => 'valid',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({'error': 'Bu PDF metin katmanı içermiyor.'}),
            422,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      await expectLater(
        scannedPdfService.extract(
          bytes: Uint8List.fromList([1]),
          fileName: 'scan.pdf',
          mimeType: 'application/pdf',
        ),
        throwsA(
          isA<StatementExtractException>().having(
            (e) => e.message,
            'message',
            contains('metin katmanı'),
          ),
        ),
      );

      final oversize = Uint8List(SupabaseConfig.maxExtractFileSizeBytes + 1);
      await expectLater(
        scannedPdfService.extract(
          bytes: oversize,
          fileName: 'big.pdf',
          mimeType: 'application/pdf',
        ),
        throwsA(isA<StatementExtractException>()),
      );
    });
  });

  testWidgets(
    'QuickAddSheet opens StatementImportScreen, extracts, flags duplicate, and imports selected',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeExtract = _FakeExtractService(
        StatementExtractResponse(
          period: '2026-12',
          expenses: [
            // Matches seed expense on refDate: Migros Haftalık Market (1485.40)
            ExtractedExpenseDraft(
              date: refDate,
              description: 'Migros Haftalık Market',
              amount: 1485.40,
              category: 'Pazar / Market',
            ),
            ExtractedExpenseDraft(
              date: refDate,
              description: 'LC Waikiki Kazak',
              amount: 799.90,
              category: 'Giyim',
            ),
          ],
          redaction: const ExtractRedactionInfo(
            applied: true,
            method: 'pdf_text_redaction',
            totalRedactions: 3,
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          ...buildMockAppOverrides(refDate),
          statementFilePickerProvider.overrideWithValue(
            _FakeFilePicker(
              PickedStatementFile(
                bytes: Uint8List.fromList([37, 80, 68, 70]),
                fileName: 'aralik_ekstre.pdf',
                mimeType: 'application/pdf',
              ),
            ),
          ),
          statementExtractServiceProvider.overrideWithValue(fakeExtract),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FinanceTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Launch from QuickAddSheet
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ekstre Yükle & Ayrıştır'));
      await tester.pumpAndSettle();

      expect(find.text('Dosya seçmek için dokunun'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Enter custom redaction terms and pick file
      await tester.enterText(find.byType(TextField), 'Kerem, Kadıköy');
      await tester.tap(find.text('Dosya seçmek için dokunun'));
      await tester.pumpAndSettle();
      expect(find.text('aralik_ekstre.pdf'), findsOneWidget);

      // Run extraction
      await tester.tap(find.text('Ekstreyi Ayrıştır'));
      await tester.pumpAndSettle();

      expect(fakeExtract.lastCustomTerms, 'Kerem, Kadıköy');
      expect(find.text('3 kişisel bilgi sansürlendi'), findsOneWidget);
      expect(find.text('Mevcut olabilir'), findsOneWidget);
      expect(find.text('LC Waikiki Kazak'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Duplicate is auto-deselected, so only 1 (LC Waikiki Kazak) is saved
      await tester.tap(find.textContaining('Seçilenleri Kaydet (1'));
      await tester.pumpAndSettle();

      final saved = await container.read(expenseRepositoryProvider).getExpenses();
      expect(saved.any((e) => e.description == 'LC Waikiki Kazak'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
