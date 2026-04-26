import 'package:get/get.dart';
import '../ui/home/home_vm.dart';
import '../ui/settings/settings_vm.dart';
import '../ui/epg/epg_vm.dart';

// ═══════════════════════════════════════════════════════════════
// HomeBinding
//
// Uses lazyPut with fenix: true so the VM is recreated if it
// was previously disposed (e.g. after a hot restart or if the
// route is popped and re-pushed). Without fenix: true, a second
// visit to the Home route would find a stale, disposed instance.
//
// EpgVM also gets fenix: true — it is registered here AND in
// EpgBinding. Without fenix: true on both, a dispose/re-register
// cycle could leave HomeVM.epgVM getter pointing at a closed
// instance found by Get.find().
// ═══════════════════════════════════════════════════════════════
class HomeBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<HomeVM>(() => HomeVM(), fenix: true);
    Get.lazyPut<SettingsVM>(() => SettingsVM(), fenix: true);
    Get.lazyPut(() => EpgVM(), fenix: true);
  }
}