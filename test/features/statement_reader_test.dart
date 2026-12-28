import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/transfer.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_draft.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/merchant_memory.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/duplicate_finder.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/local_statement_reader.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/pdf_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/statement_classifier.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/statement_parser.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_reader/statement_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

final _created = DateTime(2026);

Expense _expense(
  DateTime date,
  String description,
  double amount,
  String cat,
) => Expense(
  id: '$date$description$amount',
  date: date,
  description: description,
  amount: amount,
  category: cat,
  createdAt: _created,
  updatedAt: _created,
);

ParsedStatement _papara(List<List<Object?>> rows) => parseStatement([
  StatementSheet([
    [
      'İşlem Zamanı',
      'İşlem Tipi',
      'Açıklama',
      'Para Birimi',
      'Tutar',
      'İşlem Ücreti',
      'İşlem Sonu Bakiye',
    ],
    ...rows,
    ['confidential@papara.com', 'confidential@papara.com'],
  ]),
]);

({List<StatementDraft> drafts, int skipped}) _classify(
  List<StatementEntry> entries, {
  MerchantMemory? memory,
}) => classifyStatement(
  entries,
  owner: const StatementOwner(
    names: {'Ayşe Örnek'},
    ibans: {'TR110006400000111111111111'},
  ),
  memory: memory ?? MerchantMemory(),
);

StatementEntry _entry(String type, String description, double amount) =>
    StatementEntry(
      date: DateTime(2026, 12, 5),
      description: description,
      amount: amount,
      type: type,
      balance: 0,
    );

void main() {
  test('reads an .xls whose text spans several records', () async {
    final bytes = File('test/fixtures/isbank_ornek.xls').readAsBytesSync();
    final statement = parseStatement(await readSheets(bytes));

    expect(statement.bankName, 'İş Bankası');
    expect(statement.ownerName, 'AYŞE ÖRNEK');
    expect(statement.iban, 'TR110006400000111111111111');
    expect(statement.entries, hasLength(400));
    expect(statement.brokenBalances, 0);
    expect(statement.entries.first.type, 'POS');
    expect(
      statement.entries.last.description,
      'ÖRNEK İŞYERİ ŞUBE 0399 İSTANBUL 4016 ${'x' * (399 % 37)}',
    );
  });

  test('reads an .xlsx with shared and inline text', () async {
    final archive = Archive();
    void add(String name, String content) =>
        archive.addFile(ArchiveFile.string(name, content));
    const ns =
        'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"';
    add(
      'xl/sharedStrings.xml',
      '<sst $ns><si><t>Tarih</t></si><si><r><t>Açık</t></r><r><t>lama</t></r>'
          '</si></sst>',
    );
    add(
      'xl/worksheets/sheet1.xml',
      '<worksheet $ns><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c>'
          '<c r="B1" t="s"><v>1</v></c>'
          '<c r="D1" t="inlineStr"><is><t>Tutar</t></is></c>'
          '<c r="E1" t="inlineStr"><is><t>Bakiye</t></is></c></row>'
          '<row r="2"><c r="A2"><v>46361</v></c>'
          '<c r="B2" t="inlineStr"><is><t>Şok</t></is></c>'
          '<c r="D2"><v>-12.5</v></c><c r="E2"><v>87.5</v></c></row>'
          '</sheetData></worksheet>',
    );
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final entry = parseStatement(await readSheets(bytes)).entries.single;
    expect(entry.date, DateTime(2026, 12, 5));
    expect(entry.description, 'Şok');
    expect(entry.amount, -12.5);
  });

  test('files that are not a statement are refused', () async {
    await expectLater(
      readSheets(Uint8List.fromList(utf8.encode('merhaba dünya'))),
      throwsA(isA<StatementUnreadableException>()),
    );
    expect(
      () => parseStatement([
        const StatementSheet([
          ['Ad', 'Soyad'],
        ]),
      ]),
      throwsA(isA<StatementUnreadableException>()),
    );
  });

  group('parseStatement', () {
    test('reads Turkish amounts and checks the balance', () {
      final statement = _papara([
        [
          '25.12.2026 15:34:55',
          'Papara Card',
          'A',
          'TRY',
          '-999,99',
          '0',
          '1.276,31',
        ],
        [
          '20.12.2026 10:00:00',
          'Papara Card',
          'B',
          'TRY',
          '-1.362,80',
          '0',
          '2.276,30',
        ],
        [
          '19.12.2026 10:00:00',
          'Birikim Hesabı',
          'C',
          'TRY',
          '5.680',
          '0',
          '3.639,10',
        ],
      ]);
      expect(statement.bankName, 'Papara');
      expect(statement.entries.map((e) => e.amount), [-999.99, -1362.8, 5680]);
      expect(statement.brokenBalances, 0);
    });

    test('a missing row breaks the balance', () {
      final statement = _papara([
        ['25.12.2026', 'Papara Card', 'A', 'TRY', '-10', '0', '60'],
        ['24.12.2026', 'Papara Card', 'B', 'TRY', '-10', '0', '70'],
        // -10 on the 23rd is missing.
        ['22.12.2026', 'Papara Card', 'D', 'TRY', '-10', '0', '90'],
        ['21.12.2026', 'Papara Card', 'E', 'TRY', '-10', '0', '100'],
      ]);
      expect(statement.brokenBalances, 1);
    });

    test('amounts that never match the balance are refused', () {
      expect(
        () => _papara([
          ['25.12.2026', 'Papara Card', 'A', 'TRY', '10', '0', '60'],
          ['24.12.2026', 'Papara Card', 'B', 'TRY', '10', '0', '75'],
          ['23.12.2026', 'Papara Card', 'C', 'TRY', '10', '0', '95'],
        ]),
        throwsA(isA<StatementUnreadableException>()),
      );
    });

    test('an unreadable debit or credit is not taken for an empty one', () {
      ParsedStatement read(Object? debit, Object? credit) => parseStatement([
        StatementSheet([
          ['Tarih', 'Açıklama', 'Borç', 'Alacak', 'Bakiye'],
          ['03.12.2026', 'Market', debit, credit, '400,00'],
          ['02.12.2026', 'Maaş', '', '1.000,00', '1.000,00'],
        ]),
      ]);
      for (final empty in [null, '', ' ', '-', '–', '0,00', 0]) {
        expect(read('600,00', empty).entries.first.amount, -600);
        expect(read(empty, '600,00').entries.first.amount, 600);
      }
      for (final unreadable in ['6OO,00', '600,00 (iptal)', '#####']) {
        expect(
          () => read(unreadable, ''),
          throwsA(isA<StatementUnreadableException>()),
          reason: unreadable,
        );
        expect(
          () => read('', unreadable),
          throwsA(isA<StatementUnreadableException>()),
          reason: unreadable,
        );
      }
    });

    test('the closing balance of a day that adds up either way', () {
      // Paid and got back: from either end the balances follow.
      double closing(String first, String second) => _papara([
        [first, 'Papara Card', 'A', 'TRY', '50', '0', '150'],
        [second, 'Papara Card', 'B', 'TRY', '-50', '0', '100'],
      ]).closingBalance;

      expect(closing('24.12.2026 15:00:00', '24.12.2026 10:00:00'), 150);
      expect(closing('24.12.2026 10:00:00', '24.12.2026 15:00:00'), 100);
      expect(closing('25.12.2026', '24.12.2026'), 150);
      expect(closing('24.12.2026', '25.12.2026'), 100);
      // Every bank that was tested puts the newest movement first.
      expect(closing('24.12.2026', '24.12.2026'), 150);
    });

    test('Excel dates keep their time for that', () {
      final statement = parseStatement([
        const StatementSheet([
          ['Tarih', 'Açıklama', 'Tutar', 'Bakiye'],
          [46380.25, 'A', 50, 150],
          [46380.75, 'B', -50, 100],
        ]),
      ]);
      expect(statement.closingBalance, 100);
      expect(statement.entries.first.date, DateTime(2026, 12, 24));
    });

    test('accounts in other currencies are refused', () {
      expect(
        () => parseStatement([
          const StatementSheet([
            ['Mevcut Bakiye:', '1.089,43 USD'],
            ['Tarih', 'Açıklama', 'Tutar', 'Bakiye'],
            ['01.12.2026', 'X', '-1', '9'],
          ]),
        ]),
        throwsA(isA<StatementUnreadableException>()),
      );
    });
  });

  test('PDF rows survive a header right above and wrapped text', () {
    PdfWord w(String text, double left, double right, double y) =>
        PdfWord(text, left: left, right: right, y: y);
    final sheet = buildPdfSheet([
      [
        w('Sayın', 40, 60, 50),
        w('AYŞE', 63, 85, 50),
        w('İşlem', 300, 320, 50),
        w('Yeri', 323, 340, 50),
        w('ÖRNEK', 40, 65, 60),
        w('Tarih', 42, 65, 100),
        w('Açıklama', 122, 162, 100),
        w('Tutar', 428, 453, 100),
        w('Bakiye', 523, 553, 100),
        // First row, ten points below the header.
        w('03/12/26', 42, 78, 110),
        w('Market', 122, 150, 110),
        w('-', 407, 410, 108),
        w('600,00', 413, 440, 110),
        w('TL', 443, 453, 110),
        w('400,00', 513, 540, 110),
        w('TL', 543, 553, 110),
        // Second row, its text above and below the date.
        w('01/12/26', 42, 78, 137),
        w('Gelen', 122, 144, 132),
        w('Transfer,', 147, 182, 132),
        w('MEHMET', 185, 215, 132),
        w('YILMAZ', 122, 150, 143),
        w('1.000,00', 405, 440, 137),
        w('TL', 443, 453, 137),
        w('1.000,00', 505, 540, 137),
        w('TL', 543, 553, 137),
        w('Enpara', 90, 110, 800),
      ],
    ]);
    final statement = parseStatement([sheet]);
    expect(statement.bankName, 'Enpara');
    expect(statement.ownerName, 'AYŞE ÖRNEK');
    expect(statement.entries.map((e) => e.amount), [-600, 1000]);
    expect(statement.entries.first.description, 'Market');
    expect(statement.entries.last.type, 'Gelen Transfer');
    expect(statement.entries.last.description, 'MEHMET YILMAZ');
  });

  group('a PDF', () {
    PdfWord w(String text, double left, double right, double y) =>
        PdfWord(text, left: left, right: right, y: y);
    List<PdfWord> header(double y) => [
      w('Tarih', 42, 65, y),
      w('Açıklama', 122, 162, y),
      w('Tutar', 428, 453, y),
      w('Bakiye', 523, 553, y),
    ];
    List<PdfWord> row(
      String date,
      String text,
      String amount,
      String balance,
      double y, {
      String? sign,
    }) => [
      w(date, 42, 85, y),
      w(text, 122, 150, y),
      if (sign != null) w(sign, 407, 410, y),
      w(amount, 413, 453, y),
      w(balance, 513, 553, y),
    ];
    ParsedStatement read(List<List<PdfWord>> pages) =>
        parseStatement([buildPdfSheet(pages)]);

    test('may have dates outside its table', () {
      final first = [
        ...header(100),
        ...row('03.12.2026', 'Market', '-600,00', '400,00', 120),
        ...row('02.12.2026', 'Kafe', '-50,00', '1.000,00', 140),
      ];
      final last = row('01.12.2026', 'Maaş', '1.050,00', '1.050,00', 130);
      final printed = [
        w('21.12.2026', 42, 85, 800),
        w('14:30', 88, 110, 800),
        w('Enpara', 250, 280, 800),
        w('08502223672', 283, 330, 800),
        w('Sayfa', 520, 540, 800),
        w('1/2', 543, 553, 800),
      ];
      final onTop = [w('21.12.2026', 42, 85, 40), w('Ekstre', 122, 150, 40)];
      // Not below the first column, but the first thing on its line.
      final indented = [w('21.12.2026', 250, 293, 800)];
      for (final pages in [
        [
          [...first, ...printed],
          last,
        ],
        [
          first,
          [...onTop, ...last],
        ],
        [
          first,
          [...onTop, ...header(100), ...last],
        ],
        [
          [...first, ...indented],
          [...last, ...printed],
        ],
        [
          // Close enough to be taken for a part of the last movement.
          [...first, for (final p in printed) w(p.text, p.left, p.right, 160)],
          last,
        ],
      ]) {
        final statement = read(pages);
        expect(
          [for (final e in statement.entries) (e.description, e.amount)],
          [('Market', -600), ('Kafe', -50), ('Maaş', 1050)],
        );
        expect(statement.brokenBalances, 0);
      }
      expect(read([[...first, ...printed], last]).bankName, 'Enpara');
    });

    test('is refused when a movement could not be read', () {
      for (final (amount, balance, y) in [
        ('1,050.00', '1,050.00', 160.0),
        // On another line than its date.
        ('1.050,00', '1.050,00', 172.0),
      ]) {
        expect(
          () => read([
            [
              ...header(100),
              ...row('03.12.2026', 'Market', '-600,00', '400,00', 120),
              ...row('02.12.2026', 'Kafe', '-50,00', '1.000,00', 140),
              w('01.12.2026', 42, 85, 160),
              w('Maaş', 122, 150, 160),
              w(amount, 413, 453, y),
              w(balance, 513, 553, y),
            ],
          ]),
          throwsA(isA<StatementUnreadableException>()),
        );
      }
    });

    test('may use other minus signs', () {
      for (final minus in ['−', '–']) {
        final statement = read([
          [
            ...header(100),
            ...row('03.12.2026', 'Market', '600,00', '400,00', 120, sign: minus),
            ...row('02.12.2026', 'Kafe', '${minus}50,00', '1.000,00', 140),
            ...row('01.12.2026', 'Maaş', '1.050,00', '1.050,00', 160),
          ],
        ]);
        expect(statement.entries.map((e) => e.amount), [-600, -50, 1050]);
        expect(statement.entries.first.description, 'Market');
      }
    });
  });

  group('classifyStatement', () {
    test('own transfers, holds and cancelled payments are left out', () {
      final result = _classify([
        _entry('FAST', 'AYŞE ÖRNEK*0829**1*FAST', 500),
        _entry('FAST Para Transferi', 'İş-TR110006400000111111111111', -50),
        _entry('FAST Para Transferi', 'İş Bankası Hesabım-TR99', -50),
        _entry('Birikim Hesabı', 'Tatil-Para Yatırma', -100),
        _entry('Blokaj', 'BLK KAYD- 22.50-MAĞAZA', 0),
        _entry('Papara Card', 'Spotify-İptal (Spotify P1)', 15),
        _entry('Papara Card', 'Spotify-Spotify P1', -15),
      ]);
      expect(result.drafts, isEmpty);
      expect(result.skipped, 7);
    });

    test('the user\'s name in a note does not make it an own transfer', () {
      final result = _classify([
        _entry('EFT', 'ŞİRKET A.Ş.*AYŞE ÖRNEK ARALIK MAAŞ', 45000),
        _entry('FAST', 'MEHMET YILMAZ*AYŞE ÖRNEK KİRA', -20000),
        _entry('FAST', 'AYŞE ÖRNEK-Enpara hesabı', -100),
      ]);
      expect(result.skipped, 1);
      expect(
        [
          for (final d in result.drafts)
            (d.description, d.category, d.isSelected, d.isPerson),
        ],
        [
          ('ŞİRKET A.Ş.', 'Maaş', true, false),
          ('MEHMET YILMAZ', 'Finans', false, true),
        ],
      );
    });

    test('people need a decision, shops, refunds and salaries do not', () {
      final result = _classify([
        _entry('POS', 'BİM', -40),
        _entry('FAST', 'MEHMET YILMAZ*0010*X*FAST', -300),
        _entry('FAST', 'ALİ ÖRNEK*0010*X*FAST', 1000),
        _entry(
          'Havale',
          'ÖRNEK KİTABEVİ TİCARET ANONİM ŞİRKETİ*TR1*Sipariş',
          -90,
        ),
        _entry('Havale', 'ÜCRET H261 90,00 TRY ÜZ.', -4),
        _entry('Papara Cashback', 'YouTube-Cashback kazandın.', 50),
        _entry('EFT', 'ŞİRKET A.Ş.*ARALIK MAAŞ', 20000),
        _entry('Para Çekme', '1 NUMARALI BANKAMATİK', -200),
      ]).drafts;
      expect(
        [
          for (final d in result)
            (d.description, d.category, d.subcategory, d.isSelected),
        ],
        [
          ('BİM', 'Market', 'Süpermarket', true),
          ('MEHMET YILMAZ', 'Finans', 'Kişiye Transfer', false),
          ('ALİ ÖRNEK', 'Aile Desteği', null, false),
          ('Örnek Kitabevi', 'Eğitim', 'Kırtasiye & Kitap', true),
          ('Havale ücreti', 'Finans', 'Ücret & Vergi', true),
          ('YouTube', 'İade', null, true),
          ('ŞİRKET A.Ş.', 'Maaş', null, true),
          ('Nakit çekim', 'Finans', 'Nakit Çekim', false),
        ],
      );
    });

    test('a name the user saved before is selected again', () {
      final draft = _classify(
        [_entry('FAST', 'ALİ ÖRNEK*0010*X*FAST', 1000)],
        memory: MerchantMemory(
          incomes: [
            Income(
              id: 'i',
              date: DateTime(2026, 11),
              description: 'Ali',
              bankDescription: 'ALİ ÖRNEK',
              amount: 900,
              category: 'Burs',
              createdAt: _created,
              updatedAt: _created,
            ),
          ],
        ),
      ).drafts.single;
      expect(
        (draft.description, draft.category, draft.isSelected, draft.note),
        ('Ali', 'Burs', true, null),
      );
    });

    test('hidden names stay readable', () {
      final draft = _classify([
        _entry('Para Transferi', 'B*** B*** K***-', -300),
      ]).drafts.single;
      expect(draft.description, 'B*** B*** K***');
    });
  });

  test('categories follow past choices before known words', () {
    final memory = MerchantMemory(expenses: [
      _expense(DateTime(2026, 11), 'BIM A.S./1/R1/AA ANKARA 1', 1, 'Market'),
      _expense(DateTime(2026, 10), 'ORNEK BUFE ANKARA 1', 1, 'Ulaşım'),
      _expense(DateTime(2026, 11), 'ORNEK BUFE ANKARA 2', 1, 'Eğlence'),
    ]);
    String categoryOf(String text) => memory.suggest(text).category;
    expect(categoryOf('ORNEK BUFE ANKARA 9'), 'Eğlence');
    expect(categoryOf('BIM A.S./1/R1/AA ANKARA 1'), 'Market');
    expect(categoryOf('YEMEKPAY/YEMEK SEPETI 4016'), 'Yeme-İçme');
    expect(categoryOf('BILINMEYEN YER'), 'Diğer');
  });

  group('MerchantMemory', () {
    Expense bank(int day, String bankText, String name, String category) =>
        _expense(
          DateTime(2026, 11, day),
          name,
          1,
          category,
        ).copyWith(bankDescription: bankText);

    test('one rename is enough, also when newer records lack it', () {
      final memory = MerchantMemory(
        expenses: [
          bank(1, 'ORNEK PETROL ANKARA 1517', 'Burger King', 'Yeme-İçme'),
          bank(9, 'ORNEK PETROL ANKARA 1647', 'Ornek Petrol', 'Ulaşım'),
        ],
      );
      final suggestion = memory.suggest('ORNEK PETROL ANKARA 4016');
      expect(suggestion.name, 'Burger King');
      expect(suggestion.category, 'Yeme-İçme');
    });

    test('renaming one branch leaves the other branches alone', () {
      final memory = MerchantMemory(
        expenses: [
          bank(1, 'KAMPUS MM MIGROS ANKARA 1517', 'Kampüs', 'Market'),
        ],
      );
      expect(memory.suggest('KAMPUS MM MIGROS ANKARA 1647').name, 'Kampüs');
      expect(memory.suggest('SAHIL MM MIGROS ANKARA 1517').name, 'Migros');
    });

    test('a correction wins, a shop with mixed use keeps the usual one', () {
      MerchantMemory of(List<String> categories) => MerchantMemory(
        expenses: [
          for (final (i, category) in categories.indexed)
            bank(i + 1, 'PARAM/GETIR ANKARA 1647', 'Getir', category),
        ],
      );
      String category(List<String> c) =>
          of(c).suggest('PARAM/GETIR ANKARA 1647').category;
      expect(category(['Market', 'Market', 'Yeme-İçme']), 'Yeme-İçme');
      expect(
        category(['Yeme-İçme', 'Yeme-İçme', 'Market', 'Yeme-İçme', 'Market']),
        'Yeme-İçme',
      );
    });
  });

  test('money from the user\'s own bank is skipped', () {
    ({List<StatementDraft> drafts, int skipped}) read(Set<String> banks) =>
        classifyStatement(
          _papara([
            [
              '25.12.2026 10:00:00',
              'Gelen Transfer',
              'Enpara',
              'TRY',
              1000.0,
              0.0,
              1500.0,
            ],
            [
              '24.12.2026 10:00:00',
              'Gelen Transfer',
              'Ziraat Bankası',
              'TRY',
              500.0,
              0.0,
              500.0,
            ],
          ]).entries,
          owner: StatementOwner(banks: banks),
          memory: MerchantMemory(),
        );
    expect(read({}).drafts, hasLength(2));
    final result = read({'Enpara', 'İş Bankası'});
    expect(result.skipped, 1);
    expect(result.drafts.single.description, 'Ziraat Bankası');
  });

  test('a saved transfer explains both of its sides', () {
    final day = DateTime(2026, 12, 5);
    StatementDraft draft(double amount, {bool isIncome = false}) =>
        StatementDraft(
          date: day,
          description: 'NAYS',
          amount: amount,
          category: 'Diğer',
          isIncome: isIncome,
        );
    expect(
      findDuplicates(
        [draft(700), draft(700), draft(700, isIncome: true), draft(5)],
        expenses: const [],
        incomes: const [],
        transfers: [
          Transfer(
            id: 't',
            date: day,
            amount: 700,
            fromAccountId: 'a',
            createdAt: _created,
            updatedAt: _created,
          ),
        ],
      ),
      {0: 't', 2: 't'},
    );
  });

  test('each saved record explains one draft', () {
    final day = DateTime(2026, 12, 5);
    StatementDraft draft(
      String description,
      double amount, {
      bool isIncome = false,
      String category = 'Diğer',
    }) => StatementDraft(
      date: day,
      description: description,
      amount: amount,
      category: category,
      isIncome: isIncome,
    );

    expect(
      findDuplicates(
        [
          draft('BİM 1517', 40),
          draft('ŞOK 1517', 40),
          draft('MJET TERMINAL', 106.85),
          draft('KYK', 4000, isIncome: true, category: 'Burs'),
          draft('Cashback', 50, isIncome: true, category: 'İade'),
        ],
        expenses: [
          _expense(day, 'ŞOK 1517', 40, 'Market'),
          _expense(day, 'Migros otogar', 106.85, 'Market'),
        ],
        incomes: [
          for (final (amount, name) in [(4000.0, 'Kredi'), (50.0, 'Harçlık')])
            Income(
              id: name,
              date: DateTime(2026, 12, 8),
              description: name,
              amount: amount,
              category: 'Burs',
              createdAt: _created,
              updatedAt: _created,
            ),
        ],
        transfers: const [],
      ).keys,
      {1, 2, 3},
    );
  });

  group('findDuplicates', () {
    final day = DateTime(2026, 12, 5);
    StatementDraft draft(
      String description, {
      double amount = 700,
      bool isIncome = false,
      bool isPerson = false,
      String category = 'Diğer',
    }) => StatementDraft(
      date: day,
      description: description,
      amount: amount,
      category: category,
      isIncome: isIncome,
      isPerson: isPerson,
    );
    Expense saved(String id, String name, {String? bank, String? account}) =>
        Expense(
          id: id,
          date: day,
          description: name,
          bankDescription: bank,
          accountId: account,
          amount: 700,
          category: 'Diğer',
          createdAt: _created,
          updatedAt: _created,
        );
    Transfer moved(String id, {String? from, String? to}) => Transfer(
      id: id,
      date: day,
      amount: 700,
      fromAccountId: from,
      toAccountId: to,
      createdAt: _created,
      updatedAt: _created,
    );
    Map<int, String> find(
      List<StatementDraft> drafts, {
      List<Expense> expenses = const [],
      List<Transfer> transfers = const [],
    }) => findDuplicates(
      drafts,
      expenses: expenses,
      incomes: const [],
      transfers: transfers,
      accountId: 'this',
      otherAccountIds: const {'other'},
    );

    test('ignores Turkish letters when it compares names', () {
      expect(
        find(
          [draft('KIRTASİYE'), draft('FIRIN')],
          expenses: [saved('f', 'Fırın')],
        ),
        {1: 'f'},
      );
    });

    test('does not take a purchase for a transfer', () {
      final transfer = moved('t', from: 'this', to: 'other');
      expect(find([draft('Migros', category: 'Market')], transfers: [transfer]),
          isEmpty);
      // The one that went to somebody is the transfer, wherever it is listed.
      expect(
        find(
          [draft('Bilinmeyen'), draft('AYŞE ÖRNEK', isPerson: true)],
          transfers: [transfer],
        ),
        {1: 't'},
      );
      expect(find([draft('Bilinmeyen')], transfers: [transfer]), {0: 't'});
    });

    test('looks at the accounts of a transfer', () {
      final out = [draft('Bilinmeyen')];
      final back = [draft('Bilinmeyen', isIncome: true)];
      final here = moved('t', from: 'other', to: 'this');
      expect(find(out, transfers: [here]), isEmpty);
      expect(find(back, transfers: [here]), {0: 't'});
      expect(find(out, transfers: [moved('t', from: 'other')]), isEmpty);
      expect(find(out, transfers: [moved('t', to: 'this')]), isEmpty);
      expect(find(out, transfers: [moved('t', to: 'other')]), {0: 't'});
      expect(find(out, transfers: [moved('t', from: 'removed')]), {0: 't'});
    });

    test('leaves out what another bank listed', () {
      final drafts = [draft('Migros', category: 'Market')];
      List<String> ids(Expense expense) =>
          find(drafts, expenses: [expense]).values.toList();

      expect(ids(saved('a', 'Migros', bank: 'MIGROS', account: 'other')), []);
      expect(ids(saved('b', 'Kafe', account: 'other')), []);
      // Typed in by hand, perhaps with the wrong account.
      expect(ids(saved('c', 'Migros', account: 'other')), ['c']);
      expect(ids(saved('d', 'Kafe', account: 'this')), ['d']);
      expect(ids(saved('e', 'Kafe')), ['e']);
      expect(ids(saved('f', 'Kafe', account: 'removed')), ['f']);
    });
  });
}
