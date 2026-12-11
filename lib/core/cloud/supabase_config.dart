/// Environment switcher for Alpha (testing) vs Live (production) Supabase projects.
///
/// Build/run with:
///   flutter run                                  -> uses Alpha (default)
///   flutter run --dart-define=APP_ENV=live       -> uses Live
/// Or pass explicit overrides via SUPABASE_URL / SUPABASE_ANON_KEY.
enum AppEnvironment { alpha, live }

class SupabaseConfig {
  SupabaseConfig._();

  static const String _envName =
      String.fromEnvironment('APP_ENV', defaultValue: 'alpha');
  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  static AppEnvironment get environment =>
      _envName.toLowerCase() == 'live' ? AppEnvironment.live : AppEnvironment.alpha;

  static String get environmentLabel =>
      environment == AppEnvironment.live ? 'LIVE' : 'ALPHA';

  static bool get isAlpha => environment == AppEnvironment.alpha;

  // --- ALPHA (Testing) Supabase Project ---
  static const String _alphaUrl = 'https://llavbizqlkidzcywrnzt.supabase.co';
  static const String _alphaAnonKey =
      'sb_publishable_dYq9Un5UkOeqeeae9oBfXw_NZjNU2I6';

  // --- LIVE (Production) Supabase Project (create 2nd project & paste here) ---
  static const String _liveUrl = 'https://pfeqysnzjoeuswmbyxha.supabase.co';
  static const String _liveAnonKey =
      'sb_publishable_zYKEaecU0vtyQjIfjLeJPQ_vK33Vt-E';

  /// Can be disabled in automated widget tests to exercise offline UI flows.
  static bool disableForTests = false;

  static String get url {
    if (_envUrl.isNotEmpty) return _envUrl;
    return environment == AppEnvironment.live ? _liveUrl : _alphaUrl;
  }

  static String get anonKey {
    if (_envAnonKey.isNotEmpty) return _envAnonKey;
    return environment == AppEnvironment.live ? _liveAnonKey : _alphaAnonKey;
  }

  static bool get isConfigured =>
      !disableForTests &&
      url.startsWith('https://') &&
      anonKey.trim().length > 20;
}
