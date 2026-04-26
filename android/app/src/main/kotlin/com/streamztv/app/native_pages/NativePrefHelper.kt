package com.streamztv.app.native_pages

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

object NativePrefHelper {
    private const val PREFS_NAME        = "StreamzTV_Prefs"
    private const val FLUTTER_PREFS     = "FlutterSharedPreferences"
    private const val FLUTTER_PREFIX    = "flutter."
    private const val PREFS_ENCRYPTED   = "StreamzTV_Encrypted_Prefs"

    private fun getPrefs(ctx: Context): SharedPreferences =
        ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun getFlutterPrefs(ctx: Context): SharedPreferences =
        ctx.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)

    private fun getEncryptedPrefs(ctx: Context): SharedPreferences {
        return try {
            val masterKey = MasterKey.Builder(ctx)
                .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                .build()

            EncryptedSharedPreferences.create(
                ctx,
                PREFS_ENCRYPTED,
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
            )
        } catch (e: Exception) {
            Log.e("NativePrefHelper", "Failed to create encrypted prefs, falling back to regular", e)
            getPrefs(ctx)
        }
    }

    fun saveLogin(ctx: Context, serverUrl: String, user: String, pass: String) {
        val encryptedPrefs = getEncryptedPrefs(ctx)
        encryptedPrefs.edit()
            .putString("server",   serverUrl)
            .putString("username", user)
            .putString("password", pass)
            .apply()

        getPrefs(ctx).edit()
            .putString("server",   serverUrl)
            .putString("username", user)
            .putString("password", "__encrypted__")
            .apply()
    }

    fun getServerUrl(ctx: Context): String {
        val flutter = getFlutterPrefs(ctx).getString("${FLUTTER_PREFIX}server", "") ?: ""
        if (flutter.isNotEmpty()) return flutter
        val encrypted = getEncryptedPrefs(ctx).getString("server", "") ?: ""
        if (encrypted.isNotEmpty()) return encrypted
        return getPrefs(ctx).getString("server", "") ?: ""
    }

    fun getAppLanguage(ctx: Context): String {
        return getFlutterPrefs(ctx).getString("${FLUTTER_PREFIX}language", "English") ?: "English"
    }

    fun getUsername(ctx: Context): String {
        val flutter = getFlutterPrefs(ctx).getString("${FLUTTER_PREFIX}username", "") ?: ""
        if (flutter.isNotEmpty()) return flutter
        val encrypted = getEncryptedPrefs(ctx).getString("username", "") ?: ""
        if (encrypted.isNotEmpty()) return encrypted
        return getPrefs(ctx).getString("username", "") ?: ""
    }

    fun getPassword(ctx: Context): String {
        val flutter = getFlutterPrefs(ctx).getString("${FLUTTER_PREFIX}password", "") ?: ""
        if (flutter.isNotEmpty()) return flutter
        val encrypted = getEncryptedPrefs(ctx).getString("password", "") ?: ""
        if (encrypted.isNotEmpty()) return encrypted
        return getPrefs(ctx).getString("password", "") ?: ""
    }

    fun isLoggedIn(ctx: Context): Boolean = getUsername(ctx).isNotEmpty()

    fun clearLogin(ctx: Context) {
        getPrefs(ctx).edit().clear().apply()
        try {
            getEncryptedPrefs(ctx).edit().clear().apply()
        } catch (e: Exception) {
            Log.e("NativePrefHelper", "Failed to clear encrypted prefs", e)
        }
    }

    fun saveServerList(ctx: Context, json: String) =
        getPrefs(ctx).edit().putString("server_list", json).apply()
    fun getServerList(ctx: Context): String =
        getPrefs(ctx).getString("server_list", "[]") ?: "[]"

    fun saveEpgUrl(ctx: Context, url: String) =
        getPrefs(ctx).edit().putString("epg_url", url).apply()
    fun getEpgUrl(ctx: Context): String = getPrefs(ctx).getString("epg_url", "") ?: ""

    fun saveEpgUrl2(ctx: Context, url: String) =
        getPrefs(ctx).edit().putString("epg_url2", url).apply()
    fun getEpgUrl2(ctx: Context): String = getPrefs(ctx).getString("epg_url2", "") ?: ""

    // ── VOD FAVORITES ────────────────────────────────────────────────────────
    fun loadVodFavorites(ctx: Context): List<String> {
        val s = getPrefs(ctx).getString("vod_favorites", "") ?: ""
        return if (s.isEmpty()) emptyList() else s.split(",")
    }
    fun isVodFavorite(ctx: Context, id: String): Boolean = loadVodFavorites(ctx).contains(id)
    fun toggleVodFavorite(ctx: Context, id: String): Boolean {
        val favs = loadVodFavorites(ctx).toMutableSet()
        val isNowFav = if (favs.contains(id)) { favs.remove(id); false } else { favs.add(id); true }
        getPrefs(ctx).edit().putString("vod_favorites", favs.joinToString(",")).apply()
        return isNowFav
    }

    // ── SERIES FAVORITES ─────────────────────────────────────────────────────
    fun loadSeriesFavorites(ctx: Context): List<String> {
        val s = getPrefs(ctx).getString("series_favorites", "") ?: ""
        return if (s.isEmpty()) emptyList() else s.split(",")
    }
    fun isSeriesFavorite(ctx: Context, id: String): Boolean = loadSeriesFavorites(ctx).contains(id)
    fun toggleSeriesFavorite(ctx: Context, id: String): Boolean {
        val favs = loadSeriesFavorites(ctx).toMutableSet()
        val isNowFav = if (favs.contains(id)) { favs.remove(id); false } else { favs.add(id); true }
        getPrefs(ctx).edit().putString("series_favorites", favs.joinToString(",")).apply()
        return isNowFav
    }
}
