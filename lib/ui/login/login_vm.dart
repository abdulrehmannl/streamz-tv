import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../data/repos/auth_repo.dart';
import '../../routes/app_pages.dart';
import '../../utils/prefs_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LoginVM extends GetxController {
  final AuthRepo _authRepo = AuthRepo();

  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  var isLoading    = false.obs;
  var errorMessage = ''.obs;
  var showPassword = false.obs;

  void togglePasswordVisibility() {
    showPassword.value = !showPassword.value;
  }

  Future<void> login() async {
    if (usernameController.text.trim().isEmpty ||
        passwordController.text.trim().isEmpty) {
      errorMessage.value = 'err_empty_credentials'.tr;
      return;
    }

    isLoading.value    = true;
    errorMessage.value = '';

    if (kIsWeb) {
      await PrefsHelper.saveSession(
        username:  usernameController.text.trim(),
        password:  passwordController.text.trim(),
        serverUrl: '',
      );
      isLoading.value = false;
      _navigateAfterLogin();
      return;
    }

    final response = await _authRepo.login(
      usernameController.text.trim(),
      passwordController.text.trim(),
    );

    isLoading.value = false;

    switch (response.result) {

      case LoginResult.success:
        final user = response.user!;
        await PrefsHelper.saveSession(
          username:  user.username,
          password:  user.password,
          serverUrl: user.serverUrl,
        );
        _navigateAfterLogin();
        break;

      case LoginResult.subscriptionExpired:
        errorMessage.value = 'err_subscription_expired'.tr;
        break;

      case LoginResult.notActivated:
        errorMessage.value = 'err_not_activated'.tr;
        break;

      case LoginResult.invalidCredentials:
        errorMessage.value = 'err_invalid_credentials'.tr;
        break;

      case LoginResult.noInternet:
        errorMessage.value = 'err_no_internet'.tr;
        break;
    }
  }

  Future<void> _navigateAfterLogin() async {
    final termsAccepted = await PrefsHelper.isTermsAccepted();
    if (termsAccepted) {
      Get.offAllNamed(Routes.HOME);
    } else {
      Get.offAllNamed(Routes.TERMS);
    }
  }

  Future<void> changeLanguage(String langCode, String countryCode) async {
    final locale = Locale(langCode, countryCode);
    Get.updateLocale(locale);
    final String langName = (langCode == 'es') ? 'Spanish' : 'English';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', langName);
    Get.back();
  }

  @override
  void onClose() {
    usernameController.dispose();
    passwordController.dispose();
    super.onClose();
  }
}