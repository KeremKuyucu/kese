import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_finance_tracker/core/router/app_router.dart';
import 'package:flutter_finance_tracker/core/theme/app_theme.dart';
import 'package:flutter_finance_tracker/data/remote/statement_sample_sender.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_file_picker.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_import_screen.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/pdf_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/statement_sample.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

final _now = DateTime(2026, 12, 27);

class _FakePicker implements StatementFilePicker {
  _FakePicker(this.file);

  PickedStatementFile? file;

  @override
  Future<PickedStatementFile?> pickStatementFile() async => file;
}

class _FakeSender implements StatementSampleSender {
  Object? error;
  final List<({String bankName, StatementSample sample})> sent = [];

  @override
  Future<void> send({
    required String bankName,
    required StatementSample sample,
  }) async {
    if (error case final error?) throw error;
    sent.add((bankName: bankName, sample: sample));
  }
}

/// An Excel file with one column of [lines], whose layout is not supported.
PickedStatementFile _unsupportedFile(List<String> lines) {
  final rows = [
    for (final line in lines)
      '<row><c t="inlineStr"><is><t>$line</t></is></c></row>',
  ].join();
  final archive = Archive()
    ..addFile(
      ArchiveFile.string(
        'xl/worksheets/sheet1.xml',
        '<worksheet><sheetData>$rows</sheetData></worksheet>',
      ),
    );
  return PickedStatementFile(
    bytes: Uint8List.fromList(ZipEncoder().encode(archive)),
    fileName: 'ornek.xlsx',
  );
}

void main() {
  final censor = StatementCensor(ownerNames: {'Vadeli Örnek'}, now: _now);

  group('StatementCensor', () {
    test('hides people, shops, numbers and amounts', () {
      const secrets = {
        'Sayın Ayşe Örnek': 'Sayın xxx xxx',
        'IBAN: TR11 0006 4000 0011 1111 1111 11':
            'IBAN: TR00 0000 0000 0000 0000 0000 00',
        'Müşteri numarası 123456789': 'Müşteri numarası 000000000',
        'MIGROS TİCARET A.Ş. KADIKÖY': 'xxx xxx xxx.xxx. xxx',
        '1.234.567,89 TL': '0.000,00 TL',
        '-45,90': '-000,00',
        'ayse@ornek.com': 'xxx@xxx.com',
        '0532 111 22 33': '0000 000 00 00',
        // Letters and digits outside the usual ones.
        'Иван ٣٤٥': 'xxx 000',
      };
      for (final MapEntry(:key, :value) in secrets.entries) {
        expect(censor.text(key), value);
      }
    });

    test('keeps what shows the layout', () {
      for (final text in [
        'İşlem Tarihi',
        'Açıklama',
        'İşlem Tutarı (TL)',
        'Kullanılabilir Bakiye',
        '25.12.2026 15:34:56',
        '24/12/2026-18:42:56',
        '2026-12-24',
        '3 Ekim 2026',
        'Gelen Transfer',
      ]) {
        expect(censor.text(text), text);
      }
    });

    test('hides dates of birth and look-alikes of dates', () {
      expect(censor.text('Doğum: 03.05.1990'), 'xxx: 00.00.0000');
      expect(censor.text('3 Ayşe 2026'), '0 xxx 0000');
    });

    test('hides numbers that only look like dates', () {
      for (final (text, hidden) in [
        ('48-92-25-0012', '00-00-00-0000'),
        ('0012-10-12-25', '0000-00-00-00'),
        ('10-12-25-10-12-25', '00-00-00-00-00-00'),
        ('48-92-25', '00-00-00'),
        ('31.02.2026', '00.00.0000'),
        ('12.13.2026', '00.00.0000'),
        ('2026-92-25', '0000-00-00'),
        ('2026-10-12-0012', '0000-00-00-0000'),
        ('0012-2026-10-12', '0000-0000-00-00'),
        ('10-12.25', '00-000.00'),
      ]) {
        expect(censor.text(text), hidden, reason: text);
      }
      for (final text in [
        '01.12.2026-31.12.2026',
        '01/12/26 - 31/12/26',
        '2026-12-31',
        '1-12-2026',
      ]) {
        expect(censor.text(text), text);
      }
    });

    test('hides the owner even when the name is a bank word', () {

      expect(censor.text('Vadeli Hesap'), 'xxx Hesap');
    });

    test('Excel numbers only keep their kind', () {
      final cells = censor.sheetRow([46381, -1234.56, 98, null]).cells;
      expect([for (final c in cells) c.text], ['00000', '-000.00', '000', '']);
      expect(cells.first.isNumber, isTrue);
    });

    test('a date split into PDF words stays', () {
      PdfWord word(String text, double left) =>
          PdfWord(text, left: left, right: left + 10, y: 5);
      final row = censor.pdfLine([
        word('3', 0),
        word('Ekim', 12),
        word('2026', 24),
        word('Ayşe', 90),
      ]);
      expect(row.preview, '3 Ekim 2026 | xxx');
    });
  });

  test('a long statement is cut and does not leak', () async {
    final bytes = File('test/fixtures/isbank_ornek.xls').readAsBytesSync();
    final sample = await buildStatementSample(
      bytes,
      ownerNames: const {},
      now: _now,
    );
    expect(sample.fileType, 'xls');
    final json = jsonEncode([for (final row in sample.rows) row.toJson()]);
    expect(json, contains('Bakiye'));
    expect(json, isNot(matches(RegExp(r'TR[1-9]|\d{4} ?[1-9]\d{3} ?\d{4}'))));

    final long = await buildStatementSample(
      _unsupportedFile([for (var i = 0; i < 200; i++) 'Satır $i']).bytes,
      ownerNames: const {},
      now: _now,
    );
    expect(long.rows, hasLength(48));
  });

  group('sending', () {
    late _FakePicker picker;
    late _FakeSender sender;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      picker = _FakePicker(
        _unsupportedFile(['Sayın Ayşe Örnek', 'Dönem Borcu 1.250,00 TL']),
      );
      sender = _FakeSender();
      final router = GoRouter(
        initialLocation: AppRoutes.statementImport,
        routes: [
          GoRoute(
            path: AppRoutes.statementImport,
            builder: (_, _) => const StatementImportScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...buildMockAppOverrides(_now),
            statementFilePickerProvider.overrideWithValue(picker),
            statementSampleSenderProvider.overrideWithValue(sender),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    testWidgets('says it is censored first, previews, then sends', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Bankan listede yok mu?'), findsOneWidget);
      expect(find.textContaining('otomatik gizlenir'), findsOneWidget);

      await tap(tester, 'Dosya Seç ve Sansürle');
      expect(find.text('Sayın xxx xxx'), findsOneWidget);
      expect(find.text('xxx 0.000,00 TL'), findsNothing);
      expect(sender.sent, isEmpty);

      // The bank's name is needed.
      await tap(tester, 'Sansürlü Hâlini Gönder');
      expect(find.text('Hangi banka olduğunu yaz.'), findsOneWidget);
      expect(sender.sent, isEmpty);

      await tester.enterText(find.byType(TextFormField), ' Örnek Bank ');
      await tester.pumpAndSettle();
      // A tapped row is hidden completely.
      await tap(tester, 'Sayın xxx xxx');
      expect(find.text('xxx xxx xxx'), findsOneWidget);
      await tap(tester, 'Sansürlü Hâlini Gönder');

      expect(find.textContaining('Teşekkürler!'), findsOneWidget);
      expect(find.text('Örnek Ekstre Gönder'), findsNothing);
      final sent = sender.sent.single;
      expect(sent.bankName, 'Örnek Bank');
      expect(
        [for (final row in sent.sample.rows) row.preview],
        ['xxx xxx xxx', 'Dönem Borcu 0.000,00 TL'],
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('offers the file that could not be read', (tester) async {
      await open(tester);
      await tap(tester, 'Dosya seçmek için dokunun');
      expect(
        find.text('Bu dosyanın düzeni henüz desteklenmiyor.'),
        findsOneWidget,
      );
      // The file is already chosen, so it is not picked again.
      picker.file = null;
      await tap(tester, 'Bu Dosyayı Sansürle');
      expect(find.text('Sayın xxx xxx'), findsOneWidget);
    });

    testWidgets('keeps the sample when sending fails', (tester) async {
      await open(tester);
      sender.error = Exception('offline');
      await tap(tester, 'Dosya Seç ve Sansürle');
      await tester.enterText(find.byType(TextFormField), 'Örnek Bank');
      await tester.pumpAndSettle();
      await tap(tester, 'Sansürlü Hâlini Gönder');
      expect(find.textContaining('Gönderilemedi.'), findsOneWidget);
      expect(find.text('Sayın xxx xxx'), findsOneWidget);
    });

    testWidgets('returns when no file is picked', (tester) async {
      await open(tester);
      picker.file = null;
      await tap(tester, 'Dosya Seç ve Sansürle');
      expect(find.text('Örnek Ekstre Gönder'), findsNothing);
      expect(find.text('Bankan listede yok mu?'), findsOneWidget);
    });
  });
}
