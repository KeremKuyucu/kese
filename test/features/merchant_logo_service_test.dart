import 'dart:convert';

import 'package:flutter_finance_tracker/data/remote/brand_logo_remote_datasource.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/features/merchants/merchant_logo_service.dart';
import 'package:flutter_finance_tracker/features/transactions/statement_extract_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/in_memory_repositories.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12, 0);

  test('local dictionary hits synchronously with zero remote calls', () async {
    var remoteCalls = 0;
    final remote = BrandfetchRemoteDataSource(
      clientId: 'test-client-id',
      httpClient: MockClient((_) async {
        remoteCalls++;
        return http.Response('[]', 200);
      }),
    );
    final repo = InMemoryMerchantLogoRepository();
    final service = MerchantLogoService(
      repository: repo,
      remote: remote,
      clientId: 'test-client-id',
      clock: () => now,
    );

    final result = service.resolveSync('MIGROS TICARET A.S. ISTANBUL');
    expect(result, isNotNull);
    expect(result!.domain, 'migros.com.tr');
    expect(result.source, MerchantLogoSource.localDictionary);
    expect(result.notFound, isFalse);
    expect(remoteCalls, 0);
  });

  test('Brandfetch hit is cached and never calls API twice', () async {
    var remoteCalls = 0;
    final remote = BrandfetchRemoteDataSource(
      clientId: 'test-client-id',
      httpClient: MockClient((request) async {
        remoteCalls++;
        expect(request.url.queryParameters['c'], 'test-client-id');
        return http.Response(
          jsonEncode([
            {'name': 'Espressolab Roastery', 'domain': 'roasterybrand.com'},
          ]),
          200,
        );
      }),
    );
    final repo = InMemoryMerchantLogoRepository();
    final service = MerchantLogoService(
      repository: repo,
      remote: remote,
      clientId: 'test-client-id',
      clock: () => now,
    );

    final first = await service.resolve('Roasterybrand Kadıköy');
    expect(first.domain, 'roasterybrand.com');
    expect(first.source, MerchantLogoSource.brandfetchSearch);
    expect(remoteCalls, 1);

    // Second lookup on a fresh service instance hits Drift/repo cache.
    final secondService = MerchantLogoService(
      repository: repo,
      remote: remote,
      clientId: 'test-client-id',
      clock: () => now,
    );
    final second = await secondService.resolve('ROASTERYBRAND ISTANBUL');
    expect(second.domain, 'roasterybrand.com');
    expect(remoteCalls, 1);
  });

  test('relevance filter rejects unrelated Brandfetch match and caches notFound', () async {
    var remoteCalls = 0;
    final remote = BrandfetchRemoteDataSource(
      clientId: 'test-client-id',
      httpClient: MockClient((_) async {
        remoteCalls++;
        return http.Response(
          jsonEncode([
            {'name': 'Totally Random Corp', 'domain': 'randomcorp.io'},
          ]),
          200,
        );
      }),
    );
    final repo = InMemoryMerchantLogoRepository();
    final service = MerchantLogoService(
      repository: repo,
      remote: remote,
      clientId: 'test-client-id',
      clock: () => now,
    );

    final result = await service.resolve('Ahmet Usta Kasap');
    expect(result.notFound, isTrue);
    expect(result.domain, isNull);
    expect(remoteCalls, 1);

    final cached = await repo.getByKey('ahmet usta kasap');
    expect(cached, isNotNull);
    expect(cached!.notFound, isTrue);
    expect(cached.source, MerchantLogoSource.notFound);
  });

  test('network error does not persist permanent notFound', () async {
    var shouldFail = true;
    final remote = BrandfetchRemoteDataSource(
      clientId: 'test-client-id',
      httpClient: MockClient((_) async {
        if (shouldFail) {
          throw Exception('SocketException: offline');
        }
        return http.Response(
          jsonEncode([
            {'name': 'Kese Coffee', 'domain': 'kesecoffee.com'},
          ]),
          200,
        );
      }),
    );
    final repo = InMemoryMerchantLogoRepository();
    final service = MerchantLogoService(
      repository: repo,
      remote: remote,
      clientId: 'test-client-id',
      clock: () => now,
    );

    final offlineResult = await service.resolve('Kese Coffee');
    expect(offlineResult.notFound, isTrue);
    expect(await repo.getByKey('kese coffee'), isNull);

    shouldFail = false;
    final onlineResult = await service.resolve('Kese Coffee');
    expect(onlineResult.notFound, isFalse);
    expect(onlineResult.domain, 'kesecoffee.com');
  });

  test('noApiKey entry upgrades automatically when Client ID is added', () async {
    final repo = InMemoryMerchantLogoRepository();
    final noKeyService = MerchantLogoService(
      repository: repo,
      remote: const NoopBrandLogoRemoteDataSource(),
      clientId: '',
      clock: () => now,
    );

    final withoutKey = await noKeyService.resolve('Yeni Kahve Evi');
    expect(withoutKey.source, MerchantLogoSource.noApiKey);
    expect(withoutKey.notFound, isTrue);

    final withKeyService = MerchantLogoService(
      repository: repo,
      remote: BrandfetchRemoteDataSource(
        clientId: 'live-client-id',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode([
              {'name': 'Yeni Kahve Evi', 'domain': 'yenikahveevi.com'},
            ]),
            200,
          ),
        ),
      ),
      clientId: 'live-client-id',
      clock: () => now,
    );

    final upgraded = await withKeyService.resolve('Yeni Kahve Evi');
    expect(upgraded.source, MerchantLogoSource.brandfetchSearch);
    expect(upgraded.domain, 'yenikahveevi.com');
    expect(upgraded.notFound, isFalse);
  });

  test('resolveBatch deduplicates repeated merchants', () async {
    var remoteCalls = 0;
    final remote = BrandfetchRemoteDataSource(
      clientId: 'test-client-id',
      httpClient: MockClient((_) async {
        remoteCalls++;
        return http.Response(
          jsonEncode([
            {'name': 'Atolye Kitap', 'domain': 'atolyekitap.com'},
          ]),
          200,
        );
      }),
    );
    final repo = InMemoryMerchantLogoRepository();
    final service = MerchantLogoService(
      repository: repo,
      remote: remote,
      clientId: 'test-client-id',
      clock: () => now,
    );

    await service.resolveBatch(const [
      MerchantLookupRequest(description: 'ATOLYE KITAP ISTANBUL'),
      MerchantLookupRequest(description: 'POS*ATOLYE KITAP #102'),
      MerchantLookupRequest(description: 'MIGROS TICARET A.S.'),
    ]);

    expect(remoteCalls, 1);
    expect((await repo.getByKey('atolye kitap'))?.domain, 'atolyekitap.com');
    expect((await repo.getByKey('migros'))?.domain, 'migros.com.tr');
  });

  test('ExtractedExpenseDraft parses optional merchant hints safely', () {
    final withHints = ExtractedExpenseDraft.fromJson({
      'date': '2026-12-20',
      'description': 'POS*KAHVEDUNYASI KADIKOY',
      'amount': 215,
      'category': 'Yeme-İçme',
      'merchant_name': 'Kahve Dünyası',
      'merchant_domain': 'https://www.kahvedunyasi.com/',
    });
    expect(withHints.merchantName, 'Kahve Dünyası');
    expect(withHints.merchantDomain, 'kahvedunyasi.com');

    final legacy = ExtractedExpenseDraft.fromJson({
      'date': '2026-12-20',
      'description': 'Zara Giyim',
      'amount': 1250.5,
      'category': 'Giyim',
    });
    expect(legacy.merchantName, isNull);
    expect(legacy.merchantDomain, isNull);
  });
}
