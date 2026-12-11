import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/hive_database.dart';
import '../services/app_settings_service.dart';
import 'supabase_config.dart';

class CloudAuthResult {
  final bool success;
  final String? errorMessage;
  final bool requiresEmailConfirmation;
  final String? shopId;

  const CloudAuthResult({
    required this.success,
    this.errorMessage,
    this.requiresEmailConfirmation = false,
    this.shopId,
  });
}

/// Manages Supabase initialization, shop login, and multi-tenant shop registration.
class CloudAuthService {
  CloudAuthService._();
  static final CloudAuthService instance = CloudAuthService._();

  static const String _shopIdKey = 'active_shop_id';
  static const String _userEmailKey = 'active_user_email';
  static const String _userNameKey = 'active_user_name';

  bool _initialized = false;

  bool get isReady => _initialized && SupabaseConfig.isConfigured;

  SupabaseClient get client => Supabase.instance.client;

  User? get currentUser => isReady ? client.auth.currentUser : null;

  bool get isSignedIn => isReady && currentUser != null && activeShopId != null;

  String? get activeShopId {
    if (!HiveDatabase.settingsBox.isOpen) return null;
    final val = HiveDatabase.settingsBox.get(_shopIdKey) as String?;
    return (val == null || val.isEmpty) ? null : val;
  }

  String get activeUserEmail =>
      (HiveDatabase.settingsBox.get(_userEmailKey) as String?) ?? '';

  String get activeUserName =>
      (HiveDatabase.settingsBox.get(_userNameKey) as String?) ?? '';

  Future<void> init() async {
    if (_initialized || !SupabaseConfig.isConfigured) return;
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: _HiveSupabaseLocalStorage(),
        pkceAsyncStorage: _HiveGotrueAsyncStorage(),
      ),
    );
    _initialized = true;

    // Refresh active shop membership if already signed in
    if (currentUser != null && activeShopId == null) {
      await _loadActiveShopMembership();
    }
  }

  Future<String?> _loadActiveShopMembership() async {
    final user = currentUser;
    if (user == null) return null;

    final rows = await client
        .from('shop_members')
        .select('shop_id, display_name')
        .eq('user_id', user.id)
        .eq('is_active', true)
        .limit(1);

    if (rows.isEmpty) return null;
    final row = rows.first;
    final shopId = row['shop_id'] as String?;
    final displayName = (row['display_name'] as String?) ?? '';

    if (shopId != null && shopId.isNotEmpty) {
      await HiveDatabase.settingsBox.put(_shopIdKey, shopId);
      await HiveDatabase.settingsBox.put(_userEmailKey, user.email ?? '');
      await HiveDatabase.settingsBox.put(_userNameKey, displayName);
    }
    return shopId;
  }

  Future<CloudAuthResult> signIn({
    required String email,
    required String password,
  }) async {
    if (!isReady) {
      return const CloudAuthResult(
        success: false,
        errorMessage: 'Supabase is not configured yet.',
      );
    }

    try {
      final response = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (response.user == null) {
        return const CloudAuthResult(
          success: false,
          errorMessage: 'Invalid email or password.',
        );
      }

      final shopId = await _loadActiveShopMembership();
      if (shopId == null) {
        return const CloudAuthResult(
          success: false,
          errorMessage: 'No active shop found for this account.',
        );
      }

      return CloudAuthResult(success: true, shopId: shopId);
    } on AuthException catch (e) {
      return CloudAuthResult(success: false, errorMessage: e.message);
    } catch (e) {
      debugPrint('Cloud sign-in failed: $e');
      return CloudAuthResult(success: false, errorMessage: e.toString());
    }
  }

  Future<CloudAuthResult> createShopAccount({
    required String shopName,
    required String ownerName,
    required String email,
    required String password,
    required AppCurrency currency,
    String phone = '',
    String address1 = '',
    String trn = '',
  }) async {
    if (!isReady) {
      return const CloudAuthResult(
        success: false,
        errorMessage: 'Supabase is not configured yet.',
      );
    }

    try {
      final authResponse = await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': ownerName.trim()},
      );

      if (authResponse.user == null) {
        return const CloudAuthResult(
          success: false,
          errorMessage: 'Could not create account.',
        );
      }

      // If email confirmation is turned ON in Supabase Auth, session will be null
      if (authResponse.session == null) {
        return const CloudAuthResult(
          success: true,
          requiresEmailConfirmation: true,
        );
      }

      final shopId = await client.rpc(
        'create_shop_and_membership',
        params: {
          'p_name': shopName.trim(),
          'p_owner_name': ownerName.trim(),
          'p_phone': phone.trim(),
          'p_address1': address1.trim(),
          'p_trn': trn.trim(),
          'p_currency_code': currency.code,
          'p_tax_name': currency.defaultTaxName,
          'p_vat_enabled': currency.defaultTaxEnabled,
          'p_vat_rate': currency.defaultTaxRate,
        },
      ) as String;

      await HiveDatabase.settingsBox.put(_shopIdKey, shopId);
      await HiveDatabase.settingsBox.put(_userEmailKey, email.trim());
      await HiveDatabase.settingsBox.put(_userNameKey, ownerName.trim());

      return CloudAuthResult(success: true, shopId: shopId);
    } on AuthException catch (e) {
      return CloudAuthResult(success: false, errorMessage: e.message);
    } catch (e) {
      debugPrint('Cloud create shop failed: $e');
      return CloudAuthResult(success: false, errorMessage: e.toString());
    }
  }

  Future<void> signOut() async {
    await HiveDatabase.settingsBox.delete(_shopIdKey);
    await HiveDatabase.settingsBox.delete(_userEmailKey);
    await HiveDatabase.settingsBox.delete(_userNameKey);
    if (isReady) {
      await client.auth.signOut();
    }
  }
}

/// Persists Supabase auth sessions in Hive so macOS/Windows/Mobile never
/// hit SharedPreferences or Keychain sandbox issues.
class _HiveSupabaseLocalStorage extends LocalStorage {
  static const String _sessionKey = 'supabase_persist_session';

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async =>
      HiveDatabase.settingsBox.containsKey(_sessionKey);

  @override
  Future<String?> accessToken() async =>
      HiveDatabase.settingsBox.get(_sessionKey) as String?;

  @override
  Future<void> removePersistedSession() async =>
      HiveDatabase.settingsBox.delete(_sessionKey);

  @override
  Future<void> persistSession(String persistSessionString) async =>
      HiveDatabase.settingsBox.put(_sessionKey, persistSessionString);
}

class _HiveGotrueAsyncStorage extends GotrueAsyncStorage {
  @override
  Future<String?> getItem({required String key}) async =>
      HiveDatabase.settingsBox.get('supabase_pkce_$key') as String?;

  @override
  Future<void> removeItem({required String key}) async =>
      HiveDatabase.settingsBox.delete('supabase_pkce_$key');

  @override
  Future<void> setItem({required String key, required String value}) async =>
      HiveDatabase.settingsBox.put('supabase_pkce_$key', value);
}
