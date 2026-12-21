import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../config/brand_logo_config.dart';
import '../../core/constants/popular_brands.dart';
import '../../core/utils/merchant_normalizer.dart';
import '../../domain/models/merchant_logo.dart';
import '../../domain/repositories/merchant_logo_repository.dart';
import '../../data/remote/brand_logo_remote_datasource.dart';

/// Request item for batch merchant logo resolution (e.g. after AI import).
@immutable
class MerchantLookupRequest {
  const MerchantLookupRequest({
    required this.description,
    this.merchantNameHint,
    this.domainHint,
  });

  final String description;
  final String? merchantNameHint;
  final String? domainHint;
}

/// Hybrid merchant logo resolution engine:
/// 1. In-memory cache
/// 2. Local curated Turkish & global brand dictionary (instant, zero API)
/// 3. Optional AI domain hint (from statement extraction)
/// 4. Local Drift SQLite cache
/// 5. Brandfetch Brand Search API (with relevance check & offline safety)
class MerchantLogoService {
  MerchantLogoService({
    required this._repository,
    required this._remote,
    String clientId = BrandLogoConfig.brandfetchClientId,
    DateTime Function()? clock,
  }) : _clientId = clientId.trim(),
       _clock = clock ?? DateTime.now;

  final MerchantLogoRepository _repository;
  final BrandLogoRemoteDataSource _remote;
  final String _clientId;
  final DateTime Function() _clock;

  static const Duration notFoundTtl = Duration(days: 14);

  final Map<String, MerchantLogo> _memoryCache = {};
  final Map<String, Future<MerchantLogo>> _inFlight = {};

  /// Attempts an instant synchronous lookup using memory cache, local popular
  /// brand dictionary, or a valid AI domain hint.
  ///
  /// Returns `null` when an async Drift/Brandfetch lookup is required.
  MerchantLogo? resolveSync(
    String rawDescription, {
    String? aiMerchantName,
    String? aiDomainHint,
  }) {
    final hintText = aiMerchantName?.trim();
    final primaryInput = (hintText != null && hintText.isNotEmpty)
        ? hintText
        : rawDescription;
    final normalized = MerchantNormalizer.normalize(primaryInput);
    final rawFolded = MerchantNormalizer.foldTurkish(rawDescription);

    if (normalized.isEmpty) {
      return MerchantLogo(
        normalizedKey: '',
        source: MerchantLogoSource.notFound,
        notFound: true,
        updatedAt: _clock(),
      );
    }

    final memoryHit = _memoryCache[normalized.normalizedKey];
    if (memoryHit != null && !_isStale(memoryHit)) {
      return memoryHit;
    }

    // Layer 2: Local popular brand dictionary (zero API).
    final brand = PopularBrands.match(
      normalized.normalizedKey,
      rawFolded: rawFolded,
    );
    if (brand != null) {
      final now = _clock();
      final logo = MerchantLogo(
        normalizedKey: normalized.normalizedKey,
        displayName: brand.displayName,
        domain: brand.domain,
        logoUrl: _primaryUrlForDomain(brand.domain),
        fallbackLogoUrl: BrandLogoConfig.googleFaviconUrl(brand.domain),
        source: MerchantLogoSource.localDictionary,
        notFound: false,
        updatedAt: now,
      );
      _memoryCache[normalized.normalizedKey] = logo;
      unawaited(_safeUpsert(logo));
      return logo;
    }

    // Also try matching with rawDescription if aiMerchantName was different.
    if (primaryInput != rawDescription) {
      final rawNormalized = MerchantNormalizer.normalize(rawDescription);
      final rawBrand = PopularBrands.match(
        rawNormalized.normalizedKey,
        rawFolded: rawFolded,
      );
      if (rawBrand != null) {
        final now = _clock();
        final logo = MerchantLogo(
          normalizedKey: normalized.normalizedKey,
          displayName: rawBrand.displayName,
          domain: rawBrand.domain,
          logoUrl: _primaryUrlForDomain(rawBrand.domain),
          fallbackLogoUrl: BrandLogoConfig.googleFaviconUrl(rawBrand.domain),
          source: MerchantLogoSource.localDictionary,
          notFound: false,
          updatedAt: now,
        );
        _memoryCache[normalized.normalizedKey] = logo;
        unawaited(_safeUpsert(logo));
        return logo;
      }
    }

    // Layer 2.5: Valid domain hint from AI statement parser.
    final sanitizedDomain = MerchantNormalizer.sanitizeDomain(aiDomainHint);
    if (sanitizedDomain != null) {
      final now = _clock();
      final logo = MerchantLogo(
        normalizedKey: normalized.normalizedKey,
        displayName: (hintText != null && hintText.isNotEmpty)
            ? hintText
            : rawDescription.trim(),
        domain: sanitizedDomain,
        logoUrl: _primaryUrlForDomain(sanitizedDomain),
        fallbackLogoUrl: BrandLogoConfig.googleFaviconUrl(sanitizedDomain),
        source: MerchantLogoSource.aiHint,
        notFound: false,
        updatedAt: now,
      );
      _memoryCache[normalized.normalizedKey] = logo;
      unawaited(_safeUpsert(logo));
      return logo;
    }

    return null;
  }

  /// Full layered resolution including Drift cache and Brandfetch Search API.
  Future<MerchantLogo> resolve(
    String rawDescription, {
    String? aiMerchantName,
    String? aiDomainHint,
  }) async {
    final syncHit = resolveSync(
      rawDescription,
      aiMerchantName: aiMerchantName,
      aiDomainHint: aiDomainHint,
    );
    if (syncHit != null) {
      return syncHit;
    }

    final hintText = aiMerchantName?.trim();
    final primaryInput = (hintText != null && hintText.isNotEmpty)
        ? hintText
        : rawDescription;
    final normalized = MerchantNormalizer.normalize(primaryInput);
    final key = normalized.normalizedKey;

    final existingFuture = _inFlight[key];
    if (existingFuture != null) {
      return existingFuture;
    }

    final future = _resolveAsync(normalized);
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  Future<MerchantLogo> _resolveAsync(NormalizedMerchant normalized) async {
    final key = normalized.normalizedKey;
    final now = _clock();

    // Layer 3: Local Drift cache.
    final cached = await _repository.getByKey(key);
    if (cached != null && !_isStale(cached)) {
      _memoryCache[key] = cached;
      return cached;
    }

    // Generic expense term (e.g. "Eczane Vitamin & İlaç", "Sinema & Bilet"):
    // skip remote API call and render category icon.
    if (normalized.isGenericTerm) {
      final genericResult = MerchantLogo(
        normalizedKey: key,
        source: MerchantLogoSource.notFound,
        notFound: true,
        updatedAt: now,
      );
      _memoryCache[key] = genericResult;
      return genericResult;
    }

    // No Brandfetch Client ID configured yet.
    if (!BrandLogoConfig.hasClientId(_clientId)) {
      final noKeyResult = MerchantLogo(
        normalizedKey: key,
        source: MerchantLogoSource.noApiKey,
        notFound: true,
        updatedAt: now,
      );
      _memoryCache[key] = noKeyResult;
      await _safeUpsert(noKeyResult);
      return noKeyResult;
    }

    // Layer 4: Brandfetch Brand Search API.
    try {
      final match = await _remote.findBestBrand(normalized.cleanQuery);
      if (match != null) {
        final resolved = MerchantLogo(
          normalizedKey: key,
          displayName: match.displayName,
          domain: match.domain,
          logoUrl: match.logoUrl ?? _primaryUrlForDomain(match.domain),
          fallbackLogoUrl:
              match.fallbackLogoUrl ??
              BrandLogoConfig.googleFaviconUrl(match.domain),
          source: MerchantLogoSource.brandfetchSearch,
          notFound: false,
          updatedAt: now,
        );
        _memoryCache[key] = resolved;
        await _safeUpsert(resolved);
        return resolved;
      }

      // Confirmed no match from Brandfetch -> cache negative result with TTL.
      final negative = MerchantLogo(
        normalizedKey: key,
        source: MerchantLogoSource.notFound,
        notFound: true,
        updatedAt: now,
      );
      _memoryCache[key] = negative;
      await _safeUpsert(negative);
      return negative;
    } catch (_) {
      // Transient network/timeout error: do NOT cache permanent `notFound`
      // so the lookup retries once connectivity returns.
      return MerchantLogo(
        normalizedKey: key,
        source: MerchantLogoSource.notFound,
        notFound: true,
        updatedAt: now,
      );
    }
  }

  /// Resolves multiple merchants concurrently with deduplication by normalized key.
  Future<void> resolveBatch(
    Iterable<MerchantLookupRequest> requests, {
    int maxConcurrency = 4,
  }) async {
    final uniqueByKey = <String, MerchantLookupRequest>{};
    for (final request in requests) {
      final hintText = request.merchantNameHint?.trim();
      final primaryInput = (hintText != null && hintText.isNotEmpty)
          ? hintText
          : request.description;
      final normalized = MerchantNormalizer.normalize(primaryInput);
      if (normalized.isEmpty) continue;
      uniqueByKey.putIfAbsent(normalized.normalizedKey, () => request);
    }

    final items = uniqueByKey.values.toList();
    if (items.isEmpty) return;

    var nextIndex = 0;
    final workerCount = maxConcurrency < 1
        ? 1
        : (items.length < maxConcurrency ? items.length : maxConcurrency);

    Future<void> worker() async {
      while (true) {
        if (nextIndex >= items.length) return;
        final current = items[nextIndex++];
        await resolve(
          current.description,
          aiMerchantName: current.merchantNameHint,
          aiDomainHint: current.domainHint,
        );
      }
    }

    await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);
  }

  /// Saves a user-selected autocomplete suggestion into memory and Drift cache.
  Future<void> cacheSuggestion(
    BrandSuggestion suggestion, {
    String? rawInput,
  }) async {
    final now = _clock();
    final source = suggestion.isLocal
        ? MerchantLogoSource.localDictionary
        : MerchantLogoSource.brandfetchSearch;
    final primaryUrl = suggestion.logoUrl ?? _primaryUrlForDomain(suggestion.domain);
    final fallbackUrl =
        suggestion.fallbackLogoUrl ??
        BrandLogoConfig.googleFaviconUrl(suggestion.domain);

    final toSave = <MerchantLogo>[];
    final nameKey = MerchantNormalizer.normalize(
      suggestion.displayName,
    ).normalizedKey;
    if (nameKey.isNotEmpty) {
      final entry = MerchantLogo(
        normalizedKey: nameKey,
        displayName: suggestion.displayName,
        domain: suggestion.domain,
        logoUrl: primaryUrl,
        fallbackLogoUrl: fallbackUrl,
        source: source,
        notFound: false,
        updatedAt: now,
      );
      _memoryCache[nameKey] = entry;
      toSave.add(entry);
    }

    if (rawInput != null && rawInput.trim().isNotEmpty) {
      final rawKey = MerchantNormalizer.normalize(rawInput).normalizedKey;
      if (rawKey.isNotEmpty && rawKey != nameKey) {
        final rawEntry = MerchantLogo(
          normalizedKey: rawKey,
          displayName: suggestion.displayName,
          domain: suggestion.domain,
          logoUrl: primaryUrl,
          fallbackLogoUrl: fallbackUrl,
          source: source,
          notFound: false,
          updatedAt: now,
        );
        _memoryCache[rawKey] = rawEntry;
        toSave.add(rawEntry);
      }
    }

    if (toSave.isNotEmpty) {
      await _repository.upsertAll(toSave);
    }
  }

  /// Searches local popular dictionary and Drift cache immediately for autocomplete.
  Future<List<BrandSuggestion>> searchLocalAutocomplete(
    String input, {
    int limit = 5,
  }) async {
    final folded = MerchantNormalizer.foldTurkish(input).trim();
    if (folded.length < 2) return const [];

    final seenDomains = <String>{};
    final results = <BrandSuggestion>[];

    for (final brand in PopularBrands.search(input, limit: limit)) {
      if (!seenDomains.add(brand.domain)) continue;
      results.add(
        BrandSuggestion(
          displayName: brand.displayName,
          domain: brand.domain,
          logoUrl: _primaryUrlForDomain(brand.domain),
          fallbackLogoUrl: BrandLogoConfig.googleFaviconUrl(brand.domain),
          suggestedCategory: brand.suggestedCategory,
          isLocal: true,
        ),
      );
      if (results.length >= limit) {
        return results;
      }
    }

    final cached = await _repository.searchCached(folded, limit: limit);
    for (final item in cached) {
      final domain = item.domain;
      if (domain == null || !seenDomains.add(domain)) continue;
      results.add(
        BrandSuggestion(
          displayName: item.displayName ?? domain,
          domain: domain,
          logoUrl: item.resolvePrimaryUrl(clientId: _clientId),
          fallbackLogoUrl: item.resolveFallbackUrl(clientId: _clientId),
          isLocal: item.source == MerchantLogoSource.localDictionary,
        ),
      );
      if (results.length >= limit) {
        break;
      }
    }

    return results;
  }

  /// Searches remote Brandfetch autocomplete suggestions (returns empty on error).
  Future<List<BrandSuggestion>> searchRemoteAutocomplete(
    String input, {
    int limit = 5,
  }) {
    return _remote.searchBrands(input, limit: limit);
  }

  bool _isStale(MerchantLogo logo) {
    if (logo.source == MerchantLogoSource.noApiKey &&
        BrandLogoConfig.hasClientId(_clientId)) {
      return true;
    }
    if (logo.notFound &&
        _clock().difference(logo.updatedAt) > notFoundTtl) {
      return true;
    }
    return false;
  }

  String _primaryUrlForDomain(String domain) {
    if (BrandLogoConfig.hasClientId(_clientId)) {
      return BrandLogoConfig.brandfetchLogoUrl(domain, clientId: _clientId);
    }
    return BrandLogoConfig.googleFaviconUrl(domain);
  }

  Future<void> _safeUpsert(MerchantLogo logo) async {
    try {
      await _repository.upsert(logo);
    } catch (_) {
      // Cache persistence is best-effort for background fire-and-forget writes.
    }
  }
}
