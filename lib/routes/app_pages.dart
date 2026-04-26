// ignore_for_file: constant_identifier_names

import 'package:get/get.dart';
import '../ui/login/login_page.dart';
import '../ui/terms/terms_page.dart';
import '../ui/home/home_page.dart';
import '../bindings/login_binding.dart';
import '../bindings/home_binding.dart';


// ── Route Name Constants ──────────────────────────────────────
class Routes {
  static const LOGIN  = '/';
  static const TERMS  = '/terms';
  static const HOME   = '/home';
  static const EPG    = '/epg';
}


// ── Pages ─────────────────────────────────────────────────────
class AppPages {
  static const INITIAL = Routes.LOGIN;

  static final routes = [
    GetPage(
      name:       Routes.LOGIN,
      page:       () => const LoginPage(),
      binding:    LoginBinding(),
      transition: Transition.noTransition,
    ),
    GetPage(
      name:       Routes.TERMS,
      page:       () => const TermsPage(),
      transition: Transition.noTransition,
    ),
    GetPage(
      name:       Routes.HOME,
      page:       () => const HomePage(),
      binding:    HomeBinding(),
      transition: Transition.noTransition,
    ),

  ];
}
