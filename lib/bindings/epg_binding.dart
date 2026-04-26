import 'package:get/get.dart';
import '../ui/epg/epg_vm.dart';

class EpgBinding extends Bindings {
  @override
  void dependencies() {
    // fenix: true matches HomeBinding — prevents stale disposed instance
    // if this route is ever pushed after EpgVM was previously closed.
    Get.lazyPut(() => EpgVM(), fenix: true);
  }
}