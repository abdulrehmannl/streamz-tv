import 'package:get/get.dart';
import '../ui/login/login_vm.dart';

class LoginBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => LoginVM());
  }
}