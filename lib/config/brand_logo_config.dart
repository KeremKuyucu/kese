/// Configuration and URL builders for automatic merchant logo resolution.
abstract final class BrandLogoConfig {
  /// Public Brandfetch Client ID (`c` query parameter) — safe to expose in
  /// client apps like [SupabaseConfig.publishableKey].
  ///
  /// Can be set directly in `defaultValue`, or supplied at build/run time via
  /// `--dart-define-from-file=.env` or `--dart-define=BRANDFETCH_CLIENT_ID=...`.
  static const String brandfetchClientId = String.fromEnvironment(
    'BRANDFETCH_CLIENT_ID',
    defaultValue: '1idEIXPKDI7NjZBHVfP',
  );

  /// Returns `true` when a non-empty Brandfetch Client ID is available.
  static bool hasClientId([String? override]) {
    return (override ?? brandfetchClientId).trim().isNotEmpty;
  }

  /// Builds the Brandfetch Brand Search API URI for [query].
  static Uri brandfetchSearchUri(String query, {String? clientId}) {
    final effectiveClientId = (clientId ?? brandfetchClientId).trim();
    return Uri.parse(
      'https://api.brandfetch.io/v2/search/'
      '${Uri.encodeComponent(query.trim())}'
      '?c=${Uri.encodeQueryComponent(effectiveClientId)}',
    );
  }

  /// Builds the Brandfetch Logo CDN URL for [domain].
  ///
  /// Uses `fallback/404` so missing brands return HTTP 404 instead of a generic
  /// Brandfetch placeholder, allowing secondary favicon or monogram fallback.
  static String brandfetchLogoUrl(
    String domain, {
    String? clientId,
    int size = 128,
  }) {
    final effectiveClientId = (clientId ?? brandfetchClientId).trim();
    final normalizedDomain = domain.trim().toLowerCase();
    return 'https://cdn.brandfetch.io/domain/'
        '${Uri.encodeComponent(normalizedDomain)}'
        '/w/$size/h/$size/fallback/404/icon.png'
        '?c=${Uri.encodeQueryComponent(effectiveClientId)}';
  }

  /// Builds the Google S2 Favicon fallback URL for [domain].
  static String googleFaviconUrl(String domain, {int size = 128}) {
    final normalizedDomain = domain.trim().toLowerCase();
    return 'https://www.google.com/s2/favicons'
        '?domain=${Uri.encodeQueryComponent(normalizedDomain)}&sz=$size';
  }
}
