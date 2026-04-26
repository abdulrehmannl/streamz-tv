import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:streamz_tv/utils/prefs_helper.dart';
import '../../routes/app_pages.dart';

class TermsPage extends StatefulWidget {
  const TermsPage({super.key});
  @override
  State<TermsPage> createState() => _TermsPageState();
}

class _TermsPageState extends State<TermsPage> {
  static const _accent  = Color(0xFF4B9EFF);
  static const _textSub = Color(0xFF9E9E9E);

  final _scrollCtrl   = ScrollController();
  
  late final FocusNode _scrollFocus = FocusNode(onKeyEvent: (n, e) => _handleKey(e, _iScroll));
  late final FocusNode _declineFocus = FocusNode(onKeyEvent: (n, e) => _handleKey(e, _iDecline));
  late final FocusNode _acceptFocus  = FocusNode(onKeyEvent: (n, e) => _handleKey(e, _iAccept));

  // 0 = scroll area, 1 = decline, 2 = accept
  int _focusIndex = 0;

  static const int _iScroll  = 0;
  static const int _iDecline = 1;
  static const int _iAccept  = 2;

  KeyEventResult _handleKey(KeyEvent event, int index) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.arrowLeft) {
      if (index == _iAccept) { _moveFocus(_iDecline); return KeyEventResult.handled; }
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (index == _iDecline) { _moveFocus(_iAccept); return KeyEventResult.handled; }
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (index == _iDecline || index == _iAccept) { _moveFocus(_iScroll); return KeyEventResult.handled; }
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (index == _iScroll) { _moveFocus(_iAccept); return KeyEventResult.handled; }
    }
    return KeyEventResult.ignored;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _acceptFocus.requestFocus();
      setState(() => _focusIndex = _iAccept);
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _scrollFocus.dispose();
    _declineFocus.dispose();
    _acceptFocus.dispose();
    super.dispose();
  }

  void _moveFocus(int index) {
    setState(() => _focusIndex = index);
    if (index == _iScroll)  _scrollFocus.requestFocus();
    if (index == _iDecline) _declineFocus.requestFocus();
    if (index == _iAccept)  _acceptFocus.requestFocus();
  }

  Future<void> _onAccept() async {
    await PrefsHelper.setTermsAccepted(true);
    Get.offAllNamed(Routes.HOME);
  }

  bool _isFocused(int index) => _focusIndex == index;

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final screenW = MediaQuery.of(context).size.width;

    return Scaffold(
      body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            color: Color(0xFF141414),
          ),
          child: Column(
            children: [

              // ── Logo ──────────────────────────────────────────
              SizedBox(height: screenH * 0.04),
              Image(
                image: const AssetImage('assets/images/logo.png'),
                width:  screenH * 0.18,
                height: screenH * 0.18,
              ),
              SizedBox(height: screenH * 0.01),

              // ── Title ─────────────────────────────────────────
              Text(
                'terms_title'.tr,
                style: TextStyle(
                  color:      _accent,
                  fontSize:   screenH * 0.042,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),

              SizedBox(height: screenH * 0.025),

              // ── Scrollable text ───────────────────────────────
              Expanded(
                child: GestureDetector(
                  onTap: () => _moveFocus(_iScroll),
                  child: Focus(
                    focusNode: _scrollFocus,
                    child: Container(
                      margin: EdgeInsets.symmetric(horizontal: screenW * 0.08),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: _isFocused(_iScroll)
                          ? Border.all(color: _accent, width: 2)
                          : Border.all(color: Colors.transparent, width: 2),
                    ),
                    child: SingleChildScrollView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: screenH * 0.01),
                          _Para(
                            screenH: screenH,
                            text: 'terms_p1'.tr,
                          ),
                          SizedBox(height: screenH * 0.022),
                          _Para(
                            screenH: screenH,
                            text: 'terms_p2'.tr,
                          ),
                          SizedBox(height: screenH * 0.022),
                          _Para(
                            screenH: screenH,
                            text: 'terms_p3'.tr,
                          ),
                          SizedBox(height: screenH * 0.022),
                          _Para(
                            screenH: screenH,
                            title: 'terms_info_title'.tr,
                            text:  'terms_info_body'.tr,
                          ),
                          SizedBox(height: screenH * 0.01),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ),

              SizedBox(height: screenH * 0.02),

              // ── Buttons ───────────────────────────────────────
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: screenW * 0.18,
                  vertical:   screenH * 0.03,
                ),
                child: Row(
                  children: [

                    // Decline
                    Expanded(
                      child: SizedBox(
                        height: screenH * 0.07,
                        child: OutlinedButton(
                          focusNode: _declineFocus,
                          onPressed: () => Get.offAllNamed(Routes.LOGIN),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: _isFocused(_iDecline)
                                  ? _accent
                                  : const Color(0xFF555555),
                              width: _isFocused(_iDecline) ? 2 : 1,
                            ),
                            backgroundColor: _isFocused(_iDecline)
                                ? Colors.white10
                                : Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            'terms_decline'.tr,
                            style: TextStyle(
                              color: _isFocused(_iDecline)
                                  ? Colors.white
                                  : _textSub,
                              fontSize:   screenH * 0.033,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),

                    SizedBox(width: screenW * 0.02),

                    // Accept
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: screenH * 0.07,
                        child: ElevatedButton(
                          focusNode: _acceptFocus,
                          onPressed: _onAccept,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isFocused(_iAccept)
                                ? Colors.blue
                                : _accent,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle_outline,
                                  color: Colors.white,
                                  size: screenH * 0.025),
                              SizedBox(width: screenW * 0.008),
                              Text(
                                'terms_accept'.tr,
                                style: TextStyle(
                                  color:      Colors.white,
                                  fontSize:   screenH * 0.033,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    );
  }
}

class _Para extends StatelessWidget {
  const _Para({
    required this.text,
    this.title = '',
    required this.screenH,
  });

  final String text;
  final String title;
  final double screenH;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty) ...[
          Text(
            title,
            style: TextStyle(
              color:      Colors.white,
              fontSize:   screenH * 0.030,
              fontWeight: FontWeight.w600,
              height:     1.6,
            ),
          ),
          SizedBox(height: screenH * 0.008),
        ],
        Text(
          text,
          style: TextStyle(
            color:    const Color(0xFF9E9E9E),
            fontSize: screenH * 0.030,
            height:   1.6,
          ),
        ),
      ],
    );
  }
}