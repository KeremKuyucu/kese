import 'package:flutter_finance_tracker/core/constants/popular_brands.dart';
import 'package:flutter_finance_tracker/core/utils/merchant_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MerchantNormalizer', () {
    test('cleans POS prefixes, legal suffixes, cities, and store codes', () {
      expect(
        MerchantNormalizer.normalize('POS*TRENDYOL.COM ISTANBUL').normalizedKey,
        'trendyol',
      );
      expect(
        MerchantNormalizer.normalize('IYZICO*GETIR').normalizedKey,
        'getir',
      );
      expect(
        MerchantNormalizer.normalize('PAYTR*HEPSIBURADA').normalizedKey,
        'hepsiburada',
      );
      expect(
        MerchantNormalizer.normalize('APPLE.COM/BILL').normalizedKey,
        'apple',
      );
      expect(
        MerchantNormalizer.normalize('GOOGLE *YOUTUBE').normalizedKey,
        'youtube',
      );
      expect(
        MerchantNormalizer.normalize(
          'MIGROS TICARET A.S. ISTANBUL',
        ).normalizedKey,
        'migros',
      );
      expect(
        MerchantNormalizer.normalize('BIM BIRLESIK MAGAZALAR A.S.').normalizedKey,
        'bim',
      );
      expect(
        MerchantNormalizer.normalize(
          'LC WAIKIKI MAGAZACILIK HIZ. TIC. A.S.',
        ).normalizedKey,
        'lc waikiki',
      );
      expect(
        MerchantNormalizer.normalize(
          'STARBUCKS COFFEE #1245 BESIKTAS',
        ).normalizedKey,
        'starbucks coffee',
      );
    });

    test('handles Turkish diacritics and computes clean initials', () {
      expect(MerchantNormalizer.foldTurkish('ŞOK İŞ BİM'), 'sok is bim');
      final kadikoy = MerchantNormalizer.normalize('Kahve Dünyası Kadıköy');
      expect(kadikoy.normalizedKey, 'kahve dunyasi');
      expect(kadikoy.initials, 'KD');

      final iski = MerchantNormalizer.normalize('İSKİ Su Faturası');
      expect(iski.initials, 'İS');

      final localShop = MerchantNormalizer.normalize('Ahmet Usta Kasap');
      expect(localShop.isGenericTerm, isFalse);
      expect(localShop.initials, 'AU');
    });

    test('detects purely generic expense descriptions', () {
      expect(
        MerchantNormalizer.normalize('Eczane Vitamin & İlaç').isGenericTerm,
        isTrue,
      );
      expect(
        MerchantNormalizer.normalize('Sinema & Bilet').isGenericTerm,
        isTrue,
      );
      expect(
        MerchantNormalizer.normalize('Elektrik Faturası').isGenericTerm,
        isTrue,
      );
      expect(
        MerchantNormalizer.normalize('Kadıköy Restoran').isGenericTerm,
        isFalse,
      );
    });

    test('sanitizes valid domains and rejects invalid values', () {
      expect(
        MerchantNormalizer.sanitizeDomain('https://www.Migros.com.tr/sepet'),
        'migros.com.tr',
      );
      expect(MerchantNormalizer.sanitizeDomain('not a domain'), isNull);
      expect(MerchantNormalizer.sanitizeDomain('localhost'), isNull);
      expect(MerchantNormalizer.sanitizeDomain(''), isNull);
    });
  });

  group('PopularBrands', () {
    test('matches Turkish bank statement descriptions accurately', () {
      expect(PopularBrands.match('migros')?.domain, 'migros.com.tr');
      expect(PopularBrands.match('bim market')?.domain, 'bim.com.tr');
      expect(PopularBrands.match('sok')?.domain, 'sokmarket.com.tr');
      expect(PopularBrands.match('a101')?.domain, 'a101.com.tr');
      expect(
        PopularBrands.match('kahve dunyasi')?.domain,
        'kahvedunyasi.com',
      );
      expect(PopularBrands.match('lc waikiki kazak')?.domain, 'lcw.com');
      expect(
        PopularBrands.match('', rawFolded: 'apple.com/bill')?.domain,
        'apple.com',
      );
    });

    test('avoids false substring matches on unrelated Turkish words', () {
      expect(PopularBrands.match('abim hediye'), isNull);
      expect(PopularBrands.match('sokak lezzeti'), isNull);
      expect(PopularBrands.match('ahmet usta kasap'), isNull);
    });

    test('ranks autocomplete search results sensibly', () {
      final results = PopularBrands.search('mig');
      expect(results, isNotEmpty);
      expect(results.first.displayName, 'Migros');
      expect(results.first.suggestedCategory, 'Pazar / Market');
    });
  });
}
