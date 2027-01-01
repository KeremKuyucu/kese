/// Brandfetch configuration for merchant logos.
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
}
