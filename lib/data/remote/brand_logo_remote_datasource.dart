import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/brand_logo_config.dart';
import '../../core/utils/brand_logo_urls.dart';
import '../../core/utils/merchant_normalizer.dart';
import '../../domain/models/merchant_logo.dart';

/// Remote contract for looking up merchant brands by name.
abstract class BrandLogoRemoteDataSource {
  /// Returns autocomplete brand suggestions for [query].
  /// Swallows transient errors and returns an empty list.
  Future<List<BrandSuggestion>> searchBrands(String query, {int limit = 5});

  /// Finds the single best matching brand for [query], or `null` when no
  /// relevant match exists.
  ///
  /// Throws on network/timeout/server errors so callers can avoid permanently
  /// caching transient offline failures as `notFound`.
  Future<BrandSuggestion?> findBestBrand(String query);
}

/// No-op implementation used in headless tests or when remote lookup is disabled.
class NoopBrandLogoRemoteDataSource implements BrandLogoRemoteDataSource {
  const NoopBrandLogoRemoteDataSource();

  @override
  Future<List<BrandSuggestion>> searchBrands(
    String query, {
    int limit = 5,
  }) async => const [];

  @override
  Future<BrandSuggestion?> findBestBrand(String query) async => null;
}

/// Brandfetch Brand Search API client (`api.brandfetch.io/v2/search/{query}`).
class BrandfetchRemoteDataSource implements BrandLogoRemoteDataSource {
  BrandfetchRemoteDataSource({String? clientId, http.Client? httpClient})
    : _clientId = (clientId ?? BrandLogoConfig.brandfetchClientId).trim(),
      _httpClient = httpClient ?? http.Client();

  final String _clientId;
  final http.Client _httpClient;

  static const Duration _timeout = Duration(seconds: 6);
  static final RegExp _splitTokens = RegExp(r'[^a-z0-9]+');

  @override
  Future<List<BrandSuggestion>> searchBrands(
    String query, {
    int limit = 5,
  }) async {
    final trimmed = query.trim();
    if (!BrandLogoUrls.hasClientId(_clientId) || trimmed.length < 2) {
      return const [];
    }
    try {
      return await _fetchSuggestions(trimmed, limit: limit);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<BrandSuggestion?> findBestBrand(String query) async {
    final trimmed = query.trim();
    if (!BrandLogoUrls.hasClientId(_clientId) || trimmed.length < 2) {
      return null;
    }

    final candidates = await _fetchSuggestions(trimmed, limit: 5);
    for (final candidate in candidates) {
      if (_isRelevantMatch(query: trimmed, candidate: candidate)) {
        return candidate;
      }
    }
    return null;
  }

  Future<List<BrandSuggestion>> _fetchSuggestions(
    String query, {
    required int limit,
  }) async {
    final uri = BrandLogoUrls.brandfetchSearchUri(
      query,
      clientId: _clientId,
    );
    final response = await _httpClient.get(uri).timeout(_timeout);

    if (response.statusCode == 404) {
      return const [];
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'Brandfetch search failed (HTTP ${response.statusCode})',
        uri,
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      return const [];
    }

    final seenDomains = <String>{};
    final suggestions = <BrandSuggestion>[];

    for (final item in decoded) {
      if (item is! Map) continue;
      final domain = MerchantNormalizer.sanitizeDomain(
        item['domain'] as String?,
      );
      if (domain == null || !seenDomains.add(domain)) continue;

      final rawName = (item['name'] as String?)?.trim();
      final displayName = (rawName != null && rawName.isNotEmpty)
          ? rawName
          : domain;

      suggestions.add(
        BrandSuggestion(
          displayName: displayName,
          domain: domain,
          logoUrl: BrandLogoUrls.brandfetchLogoUrl(
            domain,
            clientId: _clientId,
          ),
          fallbackLogoUrl: BrandLogoUrls.googleFaviconUrl(domain),
          isLocal: false,
        ),
      );

      if (suggestions.length >= limit) {
        break;
      }
    }

    return suggestions;
  }

  /// Rejects unrelated fuzzy matches from Brandfetch (e.g. local shops like
  /// `"Ahmet Usta Kasap"` matching an unrelated company).
  static bool _isRelevantMatch({
    required String query,
    required BrandSuggestion candidate,
  }) {
    final foldedQuery = MerchantNormalizer.foldTurkish(query).trim();
    final queryTokens = foldedQuery
        .split(_splitTokens)
        .where((t) => t.length >= 2)
        .toList();
    if (queryTokens.isEmpty) return false;

    final foldedName = MerchantNormalizer.foldTurkish(
      candidate.displayName,
    ).trim();
    final domainStem = candidate.domain.split('.').first.toLowerCase();
    final compactQuery = queryTokens.join();
    final compactName = foldedName.replaceAll(_splitTokens, '');
    final compactDomain = domainStem.replaceAll(_splitTokens, '');

    if (compactName == compactQuery || compactDomain == compactQuery) {
      return true;
    }

    // Check primary query token against name or domain stem with length ratio.
    final primary = queryTokens.first;
    if (primary.length >= 3) {
      for (final target in [compactName, compactDomain]) {
        if (target.isEmpty) continue;
        if (target.startsWith(primary) || primary.startsWith(target)) {
          final shorter = target.length < primary.length
              ? target.length
              : primary.length;
          final longer = target.length > primary.length
              ? target.length
              : primary.length;
          if (longer > 0 && shorter / longer >= 0.6) {
            return true;
          }
        }
      }
    }

    // At least half of the query's significant tokens must match name or domain.
    final candidateText = '$foldedName $domainStem';
    var matchedCount = 0;
    for (final token in queryTokens) {
      if (candidateText.contains(token)) {
        matchedCount += 1;
      }
    }
    return matchedCount * 2 >= queryTokens.length && matchedCount > 0;
  }
}
