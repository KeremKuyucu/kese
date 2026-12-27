import 'package:flutter/foundation.dart';

import '../../config/brand_logo_config.dart';

/// Origin of a cached or resolved [MerchantLogo] record.
enum MerchantLogoSource {
  localDictionary('local_dictionary'),
  brandfetchSearch('brandfetch_search'),
  aiHint('ai_hint'),
  notFound('not_found'),
  noApiKey('no_api_key'),

  /// The name of a person, which is never looked up.
  person('person');

  const MerchantLogoSource(this.dbValue);

  final String dbValue;

  static MerchantLogoSource fromDbValue(String value) {
    for (final source in MerchantLogoSource.values) {
      if (source.dbValue == value) {
        return source;
      }
    }
    return MerchantLogoSource.notFound;
  }
}

/// Cached merchant logo metadata stored locally in Drift.
@immutable
class MerchantLogo {
  const MerchantLogo({
    required this.normalizedKey,
    this.displayName,
    this.domain,
    this.logoUrl,
    this.fallbackLogoUrl,
    required this.source,
    this.notFound = false,
    required this.updatedAt,
  });

  final String normalizedKey;
  final String? displayName;
  final String? domain;
  final String? logoUrl;
  final String? fallbackLogoUrl;
  final MerchantLogoSource source;
  final bool notFound;
  final DateTime updatedAt;

  /// Resolves the best primary logo URL using Brandfetch CDN when a Client ID
  /// is configured, otherwise falling back to [logoUrl] or Google Favicon.
  String? resolvePrimaryUrl({String? clientId}) {
    if (notFound) return null;
    final cleanDomain = domain?.trim().toLowerCase();
    if (cleanDomain != null &&
        cleanDomain.isNotEmpty &&
        BrandLogoConfig.hasClientId(clientId)) {
      return BrandLogoConfig.brandfetchLogoUrl(
        cleanDomain,
        clientId: clientId,
      );
    }
    if (logoUrl != null && logoUrl!.trim().isNotEmpty) {
      return logoUrl!.trim();
    }
    if (cleanDomain != null && cleanDomain.isNotEmpty) {
      return BrandLogoConfig.googleFaviconUrl(cleanDomain);
    }
    return null;
  }

  /// Resolves the secondary fallback logo URL (Google Favicon API when a
  /// domain is available).
  String? resolveFallbackUrl({String? clientId}) {
    if (notFound) return null;
    final cleanDomain = domain?.trim().toLowerCase();
    if (cleanDomain != null && cleanDomain.isNotEmpty) {
      return BrandLogoConfig.googleFaviconUrl(cleanDomain);
    }
    if (fallbackLogoUrl != null && fallbackLogoUrl!.trim().isNotEmpty) {
      return fallbackLogoUrl!.trim();
    }
    return null;
  }

  bool hasLogo({String? clientId}) =>
      !notFound && resolvePrimaryUrl(clientId: clientId) != null;

  MerchantLogo copyWith({
    String? normalizedKey,
    String? displayName,
    String? domain,
    String? logoUrl,
    String? fallbackLogoUrl,
    MerchantLogoSource? source,
    bool? notFound,
    DateTime? updatedAt,
  }) {
    return MerchantLogo(
      normalizedKey: normalizedKey ?? this.normalizedKey,
      displayName: displayName ?? this.displayName,
      domain: domain ?? this.domain,
      logoUrl: logoUrl ?? this.logoUrl,
      fallbackLogoUrl: fallbackLogoUrl ?? this.fallbackLogoUrl,
      source: source ?? this.source,
      notFound: notFound ?? this.notFound,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Autocomplete suggestion shown when entering a merchant/expense description.
@immutable
class BrandSuggestion {
  const BrandSuggestion({
    required this.displayName,
    required this.domain,
    this.logoUrl,
    this.fallbackLogoUrl,
    this.suggestedCategory,
    required this.isLocal,
  });

  final String displayName;
  final String domain;
  final String? logoUrl;
  final String? fallbackLogoUrl;
  final String? suggestedCategory;
  final bool isLocal;
}
