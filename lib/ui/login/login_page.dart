import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'login_vm.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const _accent  = Color(0xFF4B9EFF);
  static const _surface = Color(0xFF1E1E1E);
  static const _textDim = Color(0xFF616161);

  late final List<FocusNode> _nodes = List.generate(5, (i) => FocusNode(
    debugLabel: 'Node $i',
    onKeyEvent: (node, event) => _handleKey(node, event, i),
  ));
  int _focusIndex = 1; // start on username
  bool _usernameEditing = false;
  bool _passwordEditing = false;
  int _lastFocusedAboveLogin = 2; // track if came from password(2) or eye(3)

  static const int _iLang     = 0;
  static const int _iUsername = 1;
  static const int _iPassword = 2;
  static const int _iEye      = 3;
  static const int _iLogin    = 4;

  KeyEventResult _handleKey(FocusNode node, KeyEvent event, int index) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final isEnter = key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.numpadEnter;

    if (index == _iUsername && _usernameEditing) {
      if (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape) {
        setState(() => _usernameEditing = false);
      }
      return KeyEventResult.ignored;
    }
    if (index == _iPassword && _passwordEditing) {
      if (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape) {
        setState(() => _passwordEditing = false);
      }
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.arrowUp) {
      if (index == _iLang) return KeyEventResult.handled;
      if (index == _iUsername) { _moveFocus(_iLang); return KeyEventResult.handled; }
      if (index == _iPassword) { _moveFocus(_iUsername); return KeyEventResult.handled; }
      if (index == _iEye) { _moveFocus(_iUsername); return KeyEventResult.handled; }
      if (index == _iLogin) { _moveFocus(_lastFocusedAboveLogin); return KeyEventResult.handled; }
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (index == _iLang) { _moveFocus(_iUsername); return KeyEventResult.handled; }
      if (index == _iUsername) { _moveFocus(_iPassword); return KeyEventResult.handled; }
      if (index == _iPassword) { _lastFocusedAboveLogin = _iPassword; _moveFocus(_iLogin); return KeyEventResult.handled; }
      if (index == _iEye) { _lastFocusedAboveLogin = _iEye; _moveFocus(_iLogin); return KeyEventResult.handled; }
      if (index == _iLogin) return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (index == _iEye) { _moveFocus(_iPassword); return KeyEventResult.handled; }
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (index == _iPassword) { _moveFocus(_iEye); return KeyEventResult.handled; }
    }
    if (isEnter) {
      if (index == _iUsername) {
        setState(() => _usernameEditing = true);
        return KeyEventResult.ignored;
      }
      if (index == _iPassword) {
        setState(() => _passwordEditing = true);
        return KeyEventResult.ignored;
      }
      if (index == _iEye) {
        Get.find<LoginVM>().togglePasswordVisibility();
        return KeyEventResult.handled;
      }
      if (index == _iLang) {
        _showLanguageDialog();
        return KeyEventResult.handled;
      }
      if (index == _iLogin) {
        Get.find<LoginVM>().login();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void initState() {
    super.initState();
    // After first frame, focus username
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _moveFocus(_iUsername);
    });
  }

  @override
  void dispose() {
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _moveFocus(int index) {
    if (index < 0 || index >= _nodes.length) return;
    setState(() => _focusIndex = index);
    _nodes[index].requestFocus();
  }

  void _showLanguageDialog() {
    Get.dialog(
      AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: Text('select_language'.tr,
            style: const TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              autofocus: true,
              leading: const Text('🇺🇸', style: TextStyle(fontSize: 24)),
              title: const Text('English',
                  style: TextStyle(color: Colors.white)),
              onTap: () { Get.updateLocale(const Locale('en', 'US')); Get.back(); },
              focusColor: Colors.white12,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            ListTile(
              leading: const Text('🇲🇽', style: TextStyle(fontSize: 24)),
              title: const Text('Español',
                  style: TextStyle(color: Colors.white)),
              onTap: () { Get.updateLocale(const Locale('es', 'MX')); Get.back(); },
              focusColor: Colors.white12,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ],
        ),
      ),
    );
  }

  // Helper — is this node currently "focused" (highlighted)?
  bool _isFocused(int index) => _focusIndex == index;

  @override
  Widget build(BuildContext context) {
    final LoginVM vm = Get.find();
    final screenH    = MediaQuery.of(context).size.height;
    final screenW    = MediaQuery.of(context).size.width;

    return Scaffold(
      body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            color: Color(0xFF141414),
          ),
          child: Row(
            children: [

              // ── Left: Logo ─────────────────────────────
              SizedBox(
                width: screenW * 0.42,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image(
                      image: const AssetImage('assets/images/logo.png'),
                      width: screenH * 0.55,
                      height: screenH * 0.55,
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),

              // Vertical divider
              Container(
                width: 1,
                height: screenH * 0.55,
                color: const Color(0xFF333333),
              ),

              // ── Right: Form ────────────────────────────
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: screenW * 0.03),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [

                            // ── Language Button ───────────────────────
                            Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton.icon(
                                focusNode: _nodes[_iLang],
                                onPressed: _showLanguageDialog,
                                icon: const Icon(Icons.language,
                                    color: Colors.white70, size: 16),
                                label: Text('language'.tr,
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 12)),
                                style: ButtonStyle(
                                  padding: WidgetStateProperty.all(
                                      const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8)),
                                  side: WidgetStateProperty.resolveWith<BorderSide>(
                                          (states) => _isFocused(_iLang)
                                          ? const BorderSide(color: _accent, width: 2)
                                          : const BorderSide(color: Colors.transparent)),
                                  overlayColor:
                                  WidgetStateProperty.all(Colors.transparent),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Heading
                            Text('sign_in'.tr,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3)),
                            const SizedBox(height: 4),
                            Text('access_subscription'.tr,
                                style: const TextStyle(
                                    color: Color(0xFF9E9E9E), fontSize: 12)),

                            SizedBox(height: screenH * 0.04),

                            // ── Username ──────────────────────────────
                            Text('username_label'.tr,
                                style: const TextStyle(
                                    color: Color(0xFF616161),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.2)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: vm.usernameController,
                              focusNode: _nodes[_iUsername],
                              readOnly: !_usernameEditing,
                              textInputAction: TextInputAction.next,
                              onSubmitted: (_) { setState(() => _usernameEditing = false); _moveFocus(_iPassword); },
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14),
                              decoration: InputDecoration(
                                hintText: 'enter_username'.tr,
                                hintStyle: const TextStyle(
                                    color: _textDim, fontSize: 13),
                                filled: true,
                                fillColor: _surface,
                                prefixIcon: const Icon(Icons.person_outline,
                                    color: _textDim, size: 18),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide.none),
                                focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                        color: _accent, width: 2)),
                                contentPadding:
                                const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),

                            SizedBox(height: screenH * 0.022),

                            // ── Password ──────────────────────────────
                            Text('password_label'.tr,
                                style: const TextStyle(
                                    color: Color(0xFF616161),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.2)),
                            const SizedBox(height: 6),
                            Obx(() => TextField(
                              controller: vm.passwordController,
                              focusNode: _nodes[_iPassword],
                              readOnly: !_passwordEditing,
                              obscureText: !vm.showPassword.value,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) { setState(() => _passwordEditing = false); _moveFocus(_iLogin); },
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14),
                              decoration: InputDecoration(
                                hintText: 'enter_password'.tr,
                                hintStyle: const TextStyle(
                                    color: _textDim, fontSize: 13),
                                filled: true,
                                fillColor: _surface,
                                prefixIcon: const Icon(Icons.lock_outline,
                                    color: _textDim, size: 18),
                                // Eye icon as a focusable button
                                suffixIcon: Focus(
                                  focusNode: _nodes[_iEye],
                                  child: GestureDetector(
                                    onTap: vm.togglePasswordVisibility,
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        border: _isFocused(_iEye)
                                            ? Border.all(
                                            color: _accent, width: 2)
                                            : null,
                                        borderRadius:
                                        BorderRadius.circular(6),
                                      ),
                                      child: Icon(
                                        vm.showPassword.value
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        color: _isFocused(_iEye)
                                            ? _accent
                                            : _textDim,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                ),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide.none),
                                focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                        color: _accent, width: 2)),
                                contentPadding:
                                const EdgeInsets.symmetric(vertical: 14),
                              ),
                            )),

                            const SizedBox(height: 6),

                            // Error message
                            Obx(() => vm.errorMessage.value.isNotEmpty
                                ? Padding(
                              padding: const EdgeInsets.only(
                                  top: 4, bottom: 4),
                              child: Row(children: [
                                const Icon(Icons.error_outline,
                                    color: Colors.red, size: 14),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(vm.errorMessage.value,
                                      style: const TextStyle(
                                          color: Colors.red,
                                          fontSize: 12)),
                                ),
                              ]),
                            )
                                : const SizedBox.shrink()),

                            SizedBox(height: screenH * 0.025),

                            // ── Login Button ──────────────────────────
                            Obx(() => SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: ElevatedButton(
                                focusNode: _nodes[_iLogin],
                                onPressed:
                                vm.isLoading.value ? null : vm.login,
                                style: ButtonStyle(
                                  backgroundColor: WidgetStateProperty
                                      .resolveWith<Color>((states) {
                                    if (states.contains(WidgetState.disabled)) {
                                      return _accent.withValues(alpha: 0.5);
                                    }
                                    return _accent;
                                  }),
                                  elevation: WidgetStateProperty.all(0),
                                  overlayColor: WidgetStateProperty.all(Colors.transparent),
                                  shape: WidgetStateProperty.all(
                                    RoundedRectangleBorder(
                                        borderRadius:
                                        BorderRadius.circular(10)),
                                  ),
                                ),
                                child: vm.isLoading.value
                                    ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2),
                                )
                                    : Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                        Icons.play_circle_outline,
                                        color: Colors.white,
                                        size: 18),
                                    const SizedBox(width: 8),
                                    Text('start_streaming'.tr,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0.3,
                                        )),
                                  ],
                                ),
                              ),
                            )),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
    );
  }
}