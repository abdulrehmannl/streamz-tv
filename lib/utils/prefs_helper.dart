import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Central helper for all SharedPreferences / SecureStorage access.
///
/// SECURITY:
///   Credentials (username, password) are stored in FlutterSecureStorage
///   (Android Keystore / iOS Keychain), NOT in plain SharedPreferences.
///   Everything else (settings, cache metadata, history) stays in
///   SharedPreferences — those are not sensitive.
///
/// Login is considered active when [_kUsername] in secure storage is non-empty.
class PrefsHelper {
  // ── Secure storage instance ───────────────────────────────────
  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  // ── Secure keys (credentials only) ───────────────────────────
  static const _kUsername  = 'session_username';
  static const _kPassword  = 'session_password';

  // ── Plain SharedPreferences keys ─────────────────────────────
  static const _kServerUrl       = 'session_server_url';
  static const _kTermsAccepted   = 'terms_accepted';
  static const _kFavorites       = 'favorite_channels';

  // ── Session ───────────────────────────────────────────────────

  /// Save credentials securely and server URL in regular prefs.
  static Future<void> saveSession({
    required String username,
    required String password,
    required String serverUrl,
  }) async {
    // Credentials → encrypted secure storage
    await _secure.write(key: _kUsername, value: username.trim());
    await _secure.write(key: _kPassword, value: password.trim());

    // Server URL is not a credential — regular prefs is fine
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrl, serverUrl.trim());
  }

  /// Returns true if a non-empty username is stored (i.e. user is logged in).
  static Future<bool> isLoggedIn() async {
    final username = await _secure.read(key: _kUsername) ?? '';
    return username.isNotEmpty;
  }

  /// Returns a map with username / password / serverUrl, or empty strings.
  static Future<Map<String, String>> getSession() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'username':  await _secure.read(key: _kUsername)    ?? '',
      'password':  await _secure.read(key: _kPassword)    ?? '',
      'serverUrl': prefs.getString(_kServerUrl)           ?? '',
    };
  }

  /// Clears session data and ALL account-specific caches — call on logout.
  /// Channel cache and EPG cache belong to the logged-in account.
  /// If a different account logs in, they must see their own channels.
  static Future<void> clearSession() async {
    await _secure.delete(key: _kUsername);
    await _secure.delete(key: _kPassword);

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kServerUrl);

    // Clear channel cache timestamp — forces fresh download on next login
    await prefs.remove('cached_channels_time');

    // Clear VOD/Series timestamps from SharedPrefs (SQLite cleared by new sync)
    await prefs.remove('cached_vod_time');
    await prefs.remove('cached_series_time');

    // Delete old file-based caches if they still exist
    try {
      final dir = await _getDocsDir();
      for (final name in [
        'channels_cache.json', 'epg_cache.json', 'epg_cache_ts',
        'vod_cache.json', 'series_cache.json'
      ]) {
        final f = File('${dir.path}/$name');
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
  }

  /// Helper — get app documents directory path
  static Future<Directory> _getDocsDir() async {
    // Import is at top of file via path_provider
    return await getApplicationDocumentsDirectory();
  }

  // ── Terms ─────────────────────────────────────────────────────

  static Future<bool> isTermsAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kTermsAccepted) ?? false;
  }

  static Future<void> setTermsAccepted(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kTermsAccepted, value);
  }



  // ── Favorites ─────────────────────────────────────────────────

  static Future<void> saveFavorites(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kFavorites, ids.toList());
  }

  static Future<Set<String>> loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_kFavorites) ?? []).toSet();
  }

}