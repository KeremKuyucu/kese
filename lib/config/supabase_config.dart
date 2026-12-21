/// Supabase project & statement-extraction API configuration.
abstract final class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://brgwnlbgasameiuuoxte.supabase.co',
  );
  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_dYkNlqj0PL3jZsq2Kt0Yyg_pi1gyIdl',
  );
  static const String redirectUri =
      'dev.kuyucu.kese://login-callback';
  static const String extractApiUrl = String.fromEnvironment(
    'EXTRACT_API_URL',
    defaultValue: 'https://kuyucu.dev/api/admin/expenses/extract',
  );
  static const int maxExtractFileSizeBytes = 20 * 1024 * 1024;
}
