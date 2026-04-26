import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsVM extends GetxController {

  // ── General ───────────────────────────────────
  var autoStartOnBoot          = false.obs;
  var autoStartOnWake          = false.obs;
  var turnOnLastChannel        = false.obs;
  var pictureInPicture         = false.obs;
  var confirmExitBySecondPress = false.obs;

  // ── Appearance ────────────────────────────────
  var isDarkTheme = true.obs;

  // ── Playback ──────────────────────────────────
  var bufferSize       = 'Medium'.obs;
  var preferredQuality = 'Auto'.obs;

  // ── Parental Controls ─────────────────────────
  var parentalEnabled = false.obs;
  // Stores the SHA-256 hash of the PIN — never the raw PIN.
  var _pinHash        = '';
  var pinConfirmed    = false.obs;

  // ── Language ──────────────────────────────────
  var language = 'English'.obs;

  // ── Settings page nav ─────────────────────────
  var selectedMenu = 'General'.obs;

  // ── PIN hashing ───────────────────────────────
  // SHA-256 hash with a fixed app-level salt.
  // This prevents reading the PIN from storage even if the prefs file
  // is extracted from a rooted device.
  static const _salt = 'streamztv_parental_v1';

  static String _hashPin(String pin) {
    final bytes  = utf8.encode('$_salt:$pin');
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  @override
  void onInit() {
    super.onInit();
    loadSettings();
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();

    autoStartOnBoot.value          = prefs.getBool('autoStartOnBoot')          ?? false;
    autoStartOnWake.value          = prefs.getBool('autoStartOnWake')          ?? false;
    turnOnLastChannel.value        = prefs.getBool('turnOnLastChannel')        ?? false;
    pictureInPicture.value         = prefs.getBool('pictureInPicture')         ?? false;
    confirmExitBySecondPress.value = prefs.getBool('confirmExitBySecondPress') ?? false;

    isDarkTheme.value              = prefs.getBool('isDarkTheme')              ?? true;

    bufferSize.value               = prefs.getString('bufferSize')             ?? 'Medium';
    preferredQuality.value         = prefs.getString('preferredQuality')       ?? 'Auto';

    parentalEnabled.value          = prefs.getBool('parentalEnabled')          ?? false;

    // Load stored hash (may be empty if no PIN set, or a plain PIN from
    // an older build — migrate plain PINs to hashed on first load).
    final stored = prefs.getString('parentalPin') ?? '';
    if (stored.isNotEmpty) {
      // If the stored value is not a 64-char SHA-256 hex, it's a legacy
      // plain-text PIN — hash it now and re-save.
      if (stored.length != 64) {
        _pinHash = _hashPin(stored);
        await prefs.setString('parentalPin', _pinHash);
      } else {
        _pinHash = stored;
      }
      pinConfirmed.value = true;
    } else {
      _pinHash       = '';
      pinConfirmed.value = false;
    }

    language.value = prefs.getString('language') ?? 'English';
    _applyLanguage();
    _applyTheme();
  }

  // ── Batched save — all writes in parallel instead of sequential ──
  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool('autoStartOnBoot',          autoStartOnBoot.value),
      prefs.setBool('autoStartOnWake',          autoStartOnWake.value),
      prefs.setBool('turnOnLastChannel',        turnOnLastChannel.value),
      prefs.setBool('pictureInPicture',         pictureInPicture.value),
      prefs.setBool('confirmExitBySecondPress', confirmExitBySecondPress.value),
      prefs.setBool('isDarkTheme',              isDarkTheme.value),
      prefs.setString('bufferSize',             bufferSize.value),
      prefs.setString('preferredQuality',       preferredQuality.value),
      prefs.setBool('parentalEnabled',          parentalEnabled.value),
      // Store the hash, never the raw PIN
      prefs.setString('parentalPin',            _pinHash),
      prefs.setString('language',               language.value),
    ]);
  }

  // ── General toggles ───────────────────────────
  void toggleAutoStartOnBoot(bool v)          { autoStartOnBoot.value          = v; _save(); }
  void toggleAutoStartOnWake(bool v)          { autoStartOnWake.value          = v; _save(); }
  void toggleTurnOnLastChannel(bool v)        { turnOnLastChannel.value        = v; _save(); }
  void togglePictureInPicture(bool v)         { pictureInPicture.value         = v; _save(); }
  void toggleConfirmExit(bool v)              { confirmExitBySecondPress.value = v; _save(); }

  // ── Appearance ────────────────────────────────
  void toggleTheme(bool v) {
    isDarkTheme.value = v;
    _applyTheme();
    _save();
  }

  void _applyTheme() {
    Get.changeThemeMode(isDarkTheme.value ? ThemeMode.dark : ThemeMode.light);
  }

  // ── Playback ──────────────────────────────────
  void setBufferSize(String v)       { bufferSize.value       = v; _save(); }
  void setPreferredQuality(String v) { preferredQuality.value = v; _save(); }

  // ── Parental Controls ─────────────────────────
  void toggleParental(bool v) { parentalEnabled.value = v; _save(); }

  /// Set a new PIN. Returns true on success, false if validation fails.
  /// newPin and confirmPin must match and be >= 4 digits.
  bool setPin(String newPin, String confirmPin) {
    if (newPin.length < 4 || newPin != confirmPin) return false;
    _pinHash              = _hashPin(newPin);
    pinConfirmed.value    = true;
    parentalEnabled.value = true;
    _save();
    return true;
  }

  void clearPin() {
    _pinHash              = '';
    pinConfirmed.value    = false;
    parentalEnabled.value = false;
    _save();
  }

  /// Check a PIN attempt. Hashes the input and compares against stored hash.
  bool checkPin(String input) => _hashPin(input) == _pinHash;

  // ── Language ──────────────────────────────────
  void setLanguage(String lang) {
    language.value = lang;
    _applyLanguage();
    _save();
  }

  void _applyLanguage() {
    final locale = language.value == 'Spanish'
        ? const Locale('es', 'MX')
        : const Locale('en', 'US');
    Get.updateLocale(locale);
  }
}