import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../../models/channel_model.dart';
import '../../models/epg_model.dart';
import 'home_vm.dart';
import '../settings/settings_vm.dart';
import '../epg/epg_vm.dart';

const _kChannel = MethodChannel('com.streamztv/data_engine');

final _imgCache = CacheManager(
  Config(
    'streamz_logos',
    maxNrOfCacheObjects: 20,
    stalePeriod: const Duration(days: 7),
  ),
);

class _C {
  static const bg = Color(0xFF0A0A0A);
  static const surface = Color(0xFF141414);
  static const surface2 = Color(0xFF1E1E1E);
  static const surface3 = Color(0xFF181818);
  static const accent = Color(0xFF4B9EFF);
  static const accentDim = Color(0x334B9EFF);
  static const live = Color(0xFFE53935);
  static const textPrime = Color(0xFFFFFFFF);
  static const textSub = Color(0xFF9E9E9E);
  static const textDim = Color(0xFF616161);
  static const divider = Color(0xFF282828);
}

enum _Zone {
  iconBar,
  catSearch,
  categoryList,
  channelList,
  infoPanel,
  settings,
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = Get.find<HomeVM>();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {},
      child: Scaffold(
        backgroundColor: _C.bg,
        body: Stack(
          children: [
            _LoadingGate(vm: vm),
            _EpgLoadingBanner(),
            _SettingsOverlay(vm: vm),
          ],
        ),
      ),
    );
  }
}

class _LoadingGate extends StatelessWidget {
  const _LoadingGate({required this.vm});
  final HomeVM vm;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isLoading = vm.isLoading.value;
      return Stack(
        children: [
          _DPadHandler(vm: vm),
          if (isLoading)
            Container(
              color: const Color(0xFF0A0A0A),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/logo.png',
                      width: 140,
                      height: 140,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 40),
                    const CircularProgressIndicator(
                      color: _C.accent,
                      strokeWidth: 2,
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _EpgLoadingBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final loading = Get.find<EpgVM>().isBackgroundSync.value;
      if (!loading) return const SizedBox.shrink();
      return Positioned(
        bottom: 24,
        right: 24,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xCC0D1117),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0x33FFFFFF), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: _C.accent,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'loading_tv_guide'.tr,
                style: const TextStyle(
                  color: Color(0xAAFFFFFF),
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _DPadHandler extends StatefulWidget {
  const _DPadHandler({required this.vm});
  final HomeVM vm;

  @override
  State<_DPadHandler> createState() => _DPadHandlerState();
}

class _DPadHandlerState extends State<_DPadHandler>
    with WidgetsBindingObserver {
  final FocusNode _searchFocus = FocusNode();
  final TextEditingController _searchCtrl = TextEditingController();
  bool _searchEditing = false;

  // Stored FocusNode — never create inside build(), it causes memory leaks and loses focus.
  final FocusNode _rootFocus = FocusNode();

  void _focusSidebar() {
    setState(() => _zone = _Zone.iconBar);
    _rootFocus.requestFocus();
    // Restore Flutter key routing — native page relinquished D-pad control
    _kChannel.invokeMethod('setActivePage', {'page': 'home'});
  }

  _Zone _zone = _Zone.channelList;

  // Tabs: TV=0, Movies=1, Series=2, Settings=3
  static const _iconBarTabs = ['TV', 'Movies', 'Series', '_settings'];
  int _iconBarIndex = 0;
  int _categoryIndex = 0;
  int _channelIndex = 0;
  int _settingsIndex = 0;
  int _infoPanelIndex = 0;

  ScrollController? _channelScrollCtrl;
  ScrollController? _categoryScrollCtrl;
  void _attachChannelScroll(ScrollController c) => _channelScrollCtrl = c;
  void _attachCategoryScroll(ScrollController c) => _categoryScrollCtrl = c;

  Timer? _holdTimer;
  Timer? _epgDelayTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _kChannel.invokeMethod('setActivePage', {'page': 'home'});

    const MethodChannel('com.streamztv/vod_view').setMethodCallHandler((
      call,
    ) async {
      if (call.method == 'focusSidebar') _focusSidebar();
    });
    const MethodChannel('com.streamztv/series_view').setMethodCallHandler((
      call,
    ) async {
      if (call.method == 'focusSidebar') _focusSidebar();
    });

    // Request focus after first frame so KeyboardListener receives D-pad events immediately.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _rootFocus.requestFocus(),
    );
  }

  @override
  void didHaveMemoryPressure() {
    widget.vm.handleLowMemory();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _holdTimer?.cancel();
    _epgDelayTimer?.cancel();
    _rootFocus.dispose();
    _searchFocus.dispose();
    _searchCtrl.dispose();
    _categoryScrollCtrl?.dispose();
    super.dispose();
  }

  HomeVM get vm => widget.vm;

  List<String> get _allMainCats => vm.mainCategories.toList();

  void _activateTab(String tab) {
    vm.setMainTab(tab);
    if (tab == 'Movies') {
      _kChannel.invokeMethod('setActivePage', {'page': 'vod'});
    } else if (tab == 'Series') {
      _kChannel.invokeMethod('setActivePage', {'page': 'series'});
    } else {
      _kChannel.invokeMethod('setActivePage', {'page': 'home'});
    }
  }

  // ── Icon Bar ──────────────────────────────────────────────────────────────
  void _handleIconBarKeys(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape) {
      _showExitDialog();
      return;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (_iconBarIndex > 0) setState(() => _iconBarIndex--);
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (_iconBarIndex < _iconBarTabs.length - 1) {
        setState(() => _iconBarIndex++);
      }
      return;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final mainTab = vm.selectedMainTab.value;
      // FIX 8: when pressing RIGHT from iconBar into a native tab, re-invoke
      // setActivePage so MainActivity resumes routing D-pad to the platform view.
      // (activePage was reset to 'home' when the user returned to the sidebar.)
      if (mainTab == 'Movies') {
        _kChannel.invokeMethod('setActivePage', {'page': 'vod'});
      } else if (mainTab == 'Series') {
        _kChannel.invokeMethod('setActivePage', {'page': 'series'});
      } else {
        setState(() {
          _zone = vm.showCategorySidebar.value
              ? _Zone.categoryList
              : _Zone.channelList;
        });
      }
      return;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final tab = _iconBarTabs[_iconBarIndex];
      if (tab == '_settings') {
        vm.openSettings();
        // Highlight first menu item immediately so user sees D-pad focus
        vm.selectedSettingsSection.value = '${_settingsSections[0]}_focus';
        setState(() {
          _zone = _Zone.settings;
          _settingsIndex = 0;
        });
      } else {
        _activateTab(tab);
        // Fix: Pressing Enter on a sidebar tab must shift focus INTO the page.
        if (tab == 'TV') {
          // For TV, shift the Flutter focus zone into the category/channel list.
          setState(() {
            _zone = vm.showCategorySidebar.value
                ? _Zone.categoryList
                : _Zone.channelList;
          });
        } else if (tab == 'Movies') {
          // CRITICAL FIX: Update zone and set active page so D-pad routes to native view
          setState(() => _zone = _Zone.catSearch); // Use catSearch as placeholder for native zone
          _kChannel.invokeMethod('setActivePage', {'page': 'vod'});
          // For Movies, tell the native view to grab D-pad focus.
          Future.delayed(const Duration(milliseconds: 150), () {
            _kChannel.invokeMethod('openVodPage');
          });
        } else if (tab == 'Series') {
          // CRITICAL FIX: Update zone and set active page so D-pad routes to native view
          setState(() => _zone = _Zone.catSearch); // Use catSearch as placeholder for native zone
          _kChannel.invokeMethod('setActivePage', {'page': 'series'});
          // For Series, tell the native view to grab D-pad focus.
          Future.delayed(const Duration(milliseconds: 150), () {
            _kChannel.invokeMethod('openSeriesPage');
          });
        }
      }
    }
  }



  // ── Category Sidebar ──────────────────────────────────────────────────────
  void _handleCategoryKeys(KeyEvent event) {
    final key = event.logicalKey;
    final cats = _allMainCats;

    if (key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.arrowLeft) {
      _holdTimer?.cancel();
      setState(() => _zone = _Zone.iconBar);
      return;
    }

    // Navigation UP - move to previous category
    if (key == LogicalKeyboardKey.arrowUp) {
      _holdTimer?.cancel();
      void navUp() {
        if (!mounted) return;
        if (_categoryIndex > 0) {
          setState(() {
            _categoryIndex--;
            vm.selectedMainCategory.value = cats[_categoryIndex];
          });
          _scrollCategoryListTo(_categoryIndex);
        } else {
          // At top, go to search
          setState(() => _zone = _Zone.catSearch);
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _searchFocus.requestFocus(),
          );
        }
      }

      navUp();
      _holdTimer = Timer.periodic(
        const Duration(milliseconds: 150),
        (_) => navUp(),
      );
      return;
    }

    // Navigation DOWN - move to next category
    if (key == LogicalKeyboardKey.arrowDown) {
      _holdTimer?.cancel();
      void navDown() {
        if (!mounted) return;
        if (_categoryIndex < cats.length - 1) {
          setState(() {
            _categoryIndex++;
            vm.selectedMainCategory.value = cats[_categoryIndex];
          });
          _scrollCategoryListTo(_categoryIndex);
        } else {
          _holdTimer?.cancel();
        }
      }

      navDown();
      _holdTimer = Timer.periodic(
        const Duration(milliseconds: 150),
        (_) => navDown(),
      );
      return;
    }

    // RIGHT arrow or ENTER - go to channel list
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _holdTimer?.cancel();
      vm.filterByCategory(cats[_categoryIndex]);
      setState(() {
        _zone = _Zone.channelList;
        _channelIndex = 0;
      });
    }
  }

  // ── Search Bar (Live TV category sidebar) ─────────────────────────────────
  void _handleSearchKeys(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape) {
      if (_searchEditing) {
        setState(() => _searchEditing = false);
        SystemChannels.textInput.invokeMethod('TextInput.hide');
      } else {
        _searchFocus.unfocus();
        setState(() {
          _zone = vm.showCategorySidebar.value
              ? _Zone.categoryList
              : _Zone.iconBar;
          _searchEditing = false;
        });
      }
      return;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (!_searchEditing) {
        _searchFocus.unfocus();
        setState(() {
          _zone = _Zone.iconBar;
          _searchEditing = false;
        });
      }
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (!_searchEditing) {
        _searchFocus.unfocus();
        setState(() {
          _zone = _Zone.categoryList;
          _searchEditing = false;
        });
      }
      return;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (!_searchEditing) {
        _searchFocus.unfocus();
        setState(() {
          _zone = _Zone.channelList;
          _searchEditing = false;
        });
      }
      return;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (!_searchEditing) {
        setState(() => _searchEditing = true);
        SystemChannels.textInput.invokeMethod('TextInput.show');
        return;
      }
    }
    // All other keys (letters, backspace, etc.) fall through to the TextField
  }

  // ── Channel List ──────────────────────────────────────────────────────────
  void _handleChannelKeys(KeyEvent event) {
    final key = event.logicalKey;
    final channels = vm.filteredChannels;

    if (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape) {
      _holdTimer?.cancel();
      if (vm.showCategorySidebar.value) {
        setState(() => _zone = _Zone.categoryList);
      } else {
        _showExitDialog();
      }
      return;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _holdTimer?.cancel();
      setState(
        () => _zone = vm.showCategorySidebar.value
            ? _Zone.categoryList
            : _Zone.iconBar,
      );
      return;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _holdTimer?.cancel();
      void scrollUp() {
        if (!mounted) return;
        final chs = vm.filteredChannels;
        if (_channelIndex > 0 && chs.isNotEmpty) {
          setState(() => _channelIndex--);
          vm.onChannelSelected(chs[_channelIndex]);
          _scrollChannelListTo(_channelIndex);
          _epgDelayTimer?.cancel();
          _epgDelayTimer = Timer(const Duration(seconds: 2), () {
            if (!mounted) return;
            final all = vm.filteredChannels;
            final idx = _channelIndex;
            final s = (idx - 5).clamp(0, all.length - 1);
            final e = (idx + 5).clamp(0, all.length - 1);
            if (s <= e) Get.find<EpgVM>().loadVisibleEpg(all.sublist(s, e + 1));
          });
        }
      }

      scrollUp();
      _holdTimer = Timer.periodic(
        const Duration(milliseconds: 150),
        (_) => scrollUp(),
      );
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _holdTimer?.cancel();
      void scrollDown() {
        if (!mounted) return;
        final chs = vm.filteredChannels;
        if (_channelIndex < chs.length - 1) {
          setState(() => _channelIndex++);
          vm.onChannelSelected(chs[_channelIndex]);
          _scrollChannelListTo(_channelIndex);
          _epgDelayTimer?.cancel();
          _epgDelayTimer = Timer(const Duration(seconds: 2), () {
            if (!mounted) return;
            final all = vm.filteredChannels;
            final idx = _channelIndex;
            final s = (idx - 5).clamp(0, all.length - 1);
            final e = (idx + 5).clamp(0, all.length - 1);
            if (s <= e) Get.find<EpgVM>().loadVisibleEpg(all.sublist(s, e + 1));
          });
        }
      }

      scrollDown();
      _holdTimer = Timer.periodic(
        const Duration(milliseconds: 150),
        (_) => scrollDown(),
      );
      return;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _holdTimer?.cancel();
      if (vm.selectedChannel.value != null) {
        setState(() {
          _zone = _Zone.infoPanel;
          _infoPanelIndex = 0;
        });
      }
      return;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (channels.isNotEmpty && _channelIndex < channels.length) {
        vm.watchChannel(channels[_channelIndex]);
      }
    }
  }

  // ── Info Panel ────────────────────────────────────────────────────────────
  void _handleInfoPanelKeys(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape) {
      final channel = vm.selectedChannel.value;
      if (channel != null) {
        setState(() {
          _zone = _Zone.channelList;
          _infoPanelIndex = 0;
        });
      } else {
        _focusSidebar();
      }
      return;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (_infoPanelIndex == 1) {
        // From favorite button, go to watch now button
        setState(() => _infoPanelIndex = 0);
      } else {
        // From watch now button, go back to channel list
        setState(() {
          _zone = _Zone.channelList;
          _infoPanelIndex = 0;
        });
      }
      return;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      setState(() => _infoPanelIndex = 1);
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _zone = _Zone.channelList;
      });
      return;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final ch = vm.selectedChannel.value;
      if (ch != null) {
        if (_infoPanelIndex == 0) {
          vm.watchChannel(ch);
        } else {
          vm.toggleFavorite(ch);
        }
      }
    }
  }

  // ── Settings ──────────────────────────────────────────────────────────────
  // Settings sections in order — must match _SettingsMenu._items + logout
  // Using '_focus' suffix trick: highlights the item visually without opening it.
  static const _settingsSections = [
    'language',
    'parental_controls',
    'about',
    'logout',
  ];

  void _handleSettingsKeys(KeyEvent event) {
    final key = event.logicalKey;
    final section = vm.selectedSettingsSection.value;
    // inMenu = no section open, OR just highlighting (ends with '_focus')
    final inMenu = section.isEmpty || section.endsWith('_focus');

    if (inMenu) {
      if (key == LogicalKeyboardKey.goBack ||
          key == LogicalKeyboardKey.escape ||
          key == LogicalKeyboardKey.arrowLeft) {
        vm.closeSettings();
        vm.selectedSettingsSection.value = '';
        setState(() {
          _zone = _Zone.iconBar;
          _iconBarIndex = _iconBarTabs.indexOf('_settings');
          _settingsIndex = 0;
        });
        return;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        if (_settingsIndex > 0) {
          setState(() => _settingsIndex--);
          // Set focus highlight on new item
          vm.selectedSettingsSection.value =
              '${_settingsSections[_settingsIndex]}_focus';
        }
        return;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        if (_settingsIndex < _settingsSections.length - 1) {
          setState(() => _settingsIndex++);
          vm.selectedSettingsSection.value =
              '${_settingsSections[_settingsIndex]}_focus';
        }
        return;
      }
      if (key == LogicalKeyboardKey.select ||
          key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        final s = _settingsSections[_settingsIndex];
        if (s == 'logout') {
          vm.logout();
        } else {
          vm.openSettingsSection(s);
          // FIX 6: reset per-section D-pad index so parental controls / language
          // always start at item 0, regardless of where it was last time.
          vm.settingsSectionIndex.value = 0;
        }
        return;
      }
    } else {
      if (section == 'parental_controls') {
        vm.onParentalKey?.call(key);
      } else if (section == 'language') {
        if (key == LogicalKeyboardKey.arrowUp) {
          if (vm.settingsSectionIndex.value > 0) vm.settingsSectionIndex.value--;
        } else if (key == LogicalKeyboardKey.arrowDown) {
          if (vm.settingsSectionIndex.value < 1) vm.settingsSectionIndex.value++;
        } else if (key == LogicalKeyboardKey.select ||
                   key == LogicalKeyboardKey.enter ||
                   key == LogicalKeyboardKey.numpadEnter) {
          final s = Get.find<SettingsVM>();
          s.setLanguage(vm.settingsSectionIndex.value == 0 ? 'English' : 'Spanish');
        }
      }
      if (key == LogicalKeyboardKey.goBack ||
          key == LogicalKeyboardKey.escape ||
          key == LogicalKeyboardKey.arrowLeft) {
        // Return to menu, restore focus highlight on last selected section
        vm.selectedSettingsSection.value =
            '${_settingsSections[_settingsIndex]}_focus';
      }
    }
  }

  void _scrollChannelListTo(int index) {
    final ctrl = _channelScrollCtrl;
    if (ctrl == null || !ctrl.hasClients || ctrl.positions.length != 1) return;
    const rowH = 72.0;
    final vp = ctrl.position.viewportDimension;
    final target = (index * rowH) - (vp / 2) + (rowH / 2);
    ctrl.jumpTo(target.clamp(0.0, ctrl.position.maxScrollExtent));
  }

  void _scrollCategoryListTo(int index) {
    final ctrl = _categoryScrollCtrl;
    if (ctrl == null || !ctrl.hasClients) return;
    const itemH = 52.0;
    final offset = ctrl.offset;
    final vp = ctrl.position.viewportDimension;
    final itemTop = index * itemH;
    final itemBot = itemTop + itemH;

    double target = offset;
    if (itemTop < offset) {
      // Focused item is above current viewport - scroll it to the top
      target = itemTop;
    } else if (itemBot > offset + vp) {
      // Focused item is below current viewport - scroll it to the bottom
      target = itemBot - vp;
    }

    if (target != offset) {
      ctrl.jumpTo(target.clamp(0.0, ctrl.position.maxScrollExtent));
    }
  }

  void _showExitDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _C.surface2,
        title: const Text('Exit', style: TextStyle(color: _C.textPrime)),
        content: const Text(
          'Are you sure you want to exit?',
          style: TextStyle(color: _C.textSub),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: _C.textDim)),
          ),
          TextButton(
            onPressed: () => SystemNavigator.pop(),
            child: const Text('Exit', style: TextStyle(color: _C.accent)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _rootFocus,
      autofocus: true,
      onKeyEvent: (event) {
        // Cancel hold-repeat on key release
        if (event is KeyUpEvent) {
          if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
              event.logicalKey == LogicalKeyboardKey.arrowDown) {
            _holdTimer?.cancel();
          }
          return;
        }
        // Fix 2: Accept both KeyDownEvent and KeyRepeatEvent for navigation.
        // KeyRepeatEvent fires when a key is held on physical keyboards / some remotes.
        // The _holdTimer already handles rapid repeat for d-pads that only emit KeyDownEvent
        // once — accepting KeyRepeatEvent ensures both hardware types work.
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) return;
        switch (_zone) {
          case _Zone.iconBar:
            _handleIconBarKeys(event);
            break;
          case _Zone.catSearch:
            _handleSearchKeys(event);
            break;
          case _Zone.categoryList:
            _handleCategoryKeys(event);
            break;
          case _Zone.channelList:
            _handleChannelKeys(event);
            break;
          case _Zone.infoPanel:
            _handleInfoPanelKeys(event);
            break;
          case _Zone.settings:
            _handleSettingsKeys(event);
            break;
        }
      },
      child: _MainLayout(
        vm: vm,
        activeZone: _zone,
        infoPanelIndex: _infoPanelIndex,
        iconBarIndex: _iconBarIndex,
        catIdx: _categoryIndex,
        onChannelScrollReady: _attachChannelScroll,
        onCategoryScrollReady: _attachCategoryScroll,
        searchFocusNode: _searchFocus,
        searchCtrl: _searchCtrl,
        isSearchZone: _zone == _Zone.catSearch,
        isSearchEditing: _searchEditing,
        onSearchSubmit: () {
          setState(() => _searchEditing = false);
        },
        onSearchTap: () {
          setState(() {
            _zone = _Zone.catSearch;
            _searchEditing = true;
          });
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _searchFocus.requestFocus(),
          );
        },
      ),
    );
  }
}

class _MainLayout extends StatelessWidget {
  const _MainLayout({
    required this.vm,
    required this.activeZone,
    required this.infoPanelIndex,
    required this.iconBarIndex,
    required this.catIdx,
    required this.onChannelScrollReady,
    required this.onCategoryScrollReady,
    required this.searchFocusNode,
    required this.searchCtrl,
    required this.isSearchZone,
    required this.isSearchEditing,
    required this.onSearchSubmit,
    required this.onSearchTap,
  });

  final HomeVM vm;
  final _Zone activeZone;
  final int infoPanelIndex;
  final int iconBarIndex;
  final int catIdx;
  final void Function(ScrollController) onChannelScrollReady;
  final void Function(ScrollController) onCategoryScrollReady;
  final FocusNode searchFocusNode;
  final TextEditingController searchCtrl;
  final bool isSearchZone;
  final bool isSearchEditing;
  final VoidCallback onSearchSubmit;
  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: activeZone == _Zone.iconBar
                    ? _C.accent
                    : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: _IconBar(
            vm: vm,
            iconBarIndex: iconBarIndex,
            activeZone: activeZone,
          ),
        ),
        Obx(() {
          // Never show the Flutter category sidebar on Movies/Series —
          // those tabs embed native platform views that have their own
          // internal category + grid layout.
          final mainTab = vm.selectedMainTab.value;
          final isNativeTab = mainTab == 'Movies' || mainTab == 'Series';
          final show = vm.showCategorySidebar.value && !isNativeTab;
          if (!show) return const SizedBox.shrink();
          return SizedBox(
            width: 240,
            child: RepaintBoundary(
              child: _CategorySidebar(
                vm: vm,
                activeZone: activeZone,
                catIdx: catIdx,
                onScrollReady: onCategoryScrollReady,
                searchFocusNode: searchFocusNode,
                searchCtrl: searchCtrl,
                isSearchZone: isSearchZone,
                isSearchEditing: isSearchEditing,
                onSearchSubmit: onSearchSubmit,
                onSearchTap: onSearchTap,
              ),
            ),
          );
        }),
        Expanded(
          child: Obx(() {
            final mainTab = vm.selectedMainTab.value;
            if (mainTab == 'Movies') {
              return AndroidView(viewType: 'vod_view');
            } else if (mainTab == 'Series') {
              return AndroidView(viewType: 'series_view');
            } else {
              return Column(
                children: [
                  RepaintBoundary(
                    child: _TopInfoPanel(
                      vm: vm,
                      activeZone: activeZone,
                      infoPanelIndex: infoPanelIndex,
                    ),
                  ),
                  Container(height: 1, color: _C.divider),
                  Expanded(
                    child: _EpgGrid(
                      vm: vm,
                      onScrollReady: onChannelScrollReady,
                    ),
                  ),
                ],
              );
            }
          }),
        ),
      ],
    );
  }
}

class _IconBar extends StatelessWidget {
  const _IconBar({
    required this.vm,
    required this.iconBarIndex,
    required this.activeZone,
  });
  final HomeVM vm;
  final int iconBarIndex;
  final _Zone activeZone;

  // Only highlight an icon when we are actually in the icon bar zone.
  // When user navigates INTO a native page (Movies/Series), zone changes away
  // from iconBar so all highlights go dark. On back/focusSidebar the zone
  // returns to iconBar and highlights restore instantly — no animation.
  bool _isActive(int idx) => activeZone == _Zone.iconBar && iconBarIndex == idx;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      color: _C.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                'assets/images/logo.png',
                width: 36,
                height: 36,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.tv, color: _C.accent, size: 28),
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Index 0 — TV / Live
                _IconBtn(
                  icon: Icons.tv,
                  active: _isActive(0),
                  onTap: () {
                    vm.setMainTab('TV');
                    _kChannel.invokeMethod('setActivePage', {'page': 'home'});
                  },
                ),
                const SizedBox(height: 8),
                // Index 1 — Movies
                _IconBtn(
                  icon: Icons.movie_outlined,
                  active: _isActive(1),
                  onTap: () {
                    vm.setMainTab('Movies');
                    _kChannel.invokeMethod('setActivePage', {'page': 'vod'});
                    _kChannel.invokeMethod('openVodPage');
                  },
                ),
                const SizedBox(height: 8),
                // Index 2 — Series
                _IconBtn(
                  icon: Icons.video_library_outlined,
                  active: _isActive(2),
                  onTap: () {
                    vm.setMainTab('Series');
                    _kChannel.invokeMethod('setActivePage', {'page': 'series'});
                    _kChannel.invokeMethod('openSeriesPage');
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child:
                // Index 3 — Settings
                _IconBtn(
                  icon: Icons.settings_outlined,
                  active: _isActive(3),
                  onTap: vm.openSettings,
                ),
          ),
        ],
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.onTap,
    this.active = false,
  });
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 40,
        height: 40,
        child: Icon(icon, color: active ? _C.accent : _C.textDim, size: 20),
      ),
    );
  }
}

class _CategorySidebar extends StatefulWidget {
  const _CategorySidebar({
    required this.vm,
    required this.activeZone,
    required this.catIdx,
    required this.onScrollReady,
    required this.searchFocusNode,
    required this.searchCtrl,
    required this.isSearchZone,
    required this.isSearchEditing,
    required this.onSearchSubmit,
    required this.onSearchTap,
  });
  final HomeVM vm;
  final _Zone activeZone;
  final int catIdx;
  final void Function(ScrollController) onScrollReady;
  final FocusNode searchFocusNode;
  final TextEditingController searchCtrl;
  final bool isSearchZone;
  final bool isSearchEditing;
  final VoidCallback? onSearchSubmit;
  final VoidCallback onSearchTap;

  @override
  State<_CategorySidebar> createState() => _CategorySidebarState();
}

class _CategorySidebarState extends State<_CategorySidebar> {
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onScrollReady(_scrollCtrl);
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _buildCategoryColumn();
  }

  Widget _buildCategoryColumn() {
    final sidebarFocused =
        widget.activeZone == _Zone.categoryList ||
        widget.activeZone == _Zone.catSearch;
    return Container(
      decoration: BoxDecoration(
        color: _C.surface,
        border: Border(
          right: BorderSide(
            color: sidebarFocused ? _C.accent : _C.divider,
            width: sidebarFocused ? 2 : 1,
          ),
        ),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            decoration: BoxDecoration(
              color: _C.surface2,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: widget.isSearchZone ? _C.accent : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: widget.searchCtrl,
                    focusNode: widget.searchFocusNode,
                    readOnly: !widget.isSearchEditing,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      widget.searchFocusNode.unfocus();
                      if (widget.onSearchSubmit != null) {
                        widget.onSearchSubmit!();
                      }
                    },
                    onTap: widget.onSearchTap,
                    style: const TextStyle(color: _C.textPrime, fontSize: 12),
                    decoration: const InputDecoration(
                      hintText: 'Search channels...',
                      hintStyle: TextStyle(color: _C.textDim, fontSize: 12),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: _C.accent,
                        size: 15,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    onChanged: widget.vm.updateChannelSearch,
                  ),
                ),
                Obx(() {
                  if (widget.vm.searchQuery.value.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(
                      Icons.close_rounded,
                      color: _C.textDim,
                      size: 14,
                    ),
                  );
                }),
              ],
            ),
          ),
          Container(height: 1, color: _C.divider),
          Expanded(
            child: Obx(() {
              final cats = widget.vm.mainCategories;
              // Simple flat list of categories ordered from server
              return ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.symmetric(vertical: 4),
                physics: const NeverScrollableScrollPhysics(),
                addAutomaticKeepAlives: false,
                addRepaintBoundaries: false,
                cacheExtent: 0,
                itemExtent: 52,
                itemCount: cats.length,
                itemBuilder: (_, index) {
                  return _buildCategoryItem(cats[index], index);
                },
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryItem(String cat, int index) {
    return Obx(() {
      final isSel = widget.vm.selectedMainCategory.value == cat;
      final isDpad =
          widget.activeZone == _Zone.categoryList && index == widget.catIdx;

      return Container(
        height: 52,
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        color: Colors.transparent,
        child: Row(
          children: [
            Expanded(
              child: Text(
                cat,
                style: TextStyle(
                  color: isSel
                      ? _C.accent
                      : (isDpad ? Colors.white : _C.textSub),
                  fontSize: 12,
                  fontWeight: (isSel || isDpad)
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ValueListenableBuilder<int>(
              valueListenable: widget.vm.getCategoryCountNotifier(cat),
              builder: (_, count, _) => Text(
                '$count',
                style: TextStyle(
                  color: isSel ? _C.accent : _C.textDim,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _TopInfoPanel extends StatelessWidget {
  const _TopInfoPanel({
    required this.vm,
    required this.activeZone,
    required this.infoPanelIndex,
  });
  final HomeVM vm;
  final _Zone activeZone;
  final int infoPanelIndex;

  bool get _inPanel => activeZone == _Zone.infoPanel;
  String _fmt(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final epgVM = Get.find<EpgVM>();
      final channel = vm.selectedChannel.value;
      final current = channel != null
          ? epgVM.getCurrentProgramme(
              channel.streamUrl,
              channelName: channel.name,
              streamUrl: channel.streamUrl,
            )
          : null;
      final next = channel != null
          ? epgVM.getNextProgramme(
              channel.streamUrl,
              channelName: channel.name,
              streamUrl: channel.streamUrl,
            )
          : null;

      return Container(
        height: 180,
        color: _C.bg,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: channel == null
            ? const Center(
                child: Text(
                  'Select a channel',
                  style: TextStyle(color: _C.textDim),
                ),
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 180,
                    height: 120,
                    decoration: BoxDecoration(
                      color: _C.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _NetImg(
                        url: channel.logoUrl,
                        width: 180,
                        height: 120,
                        memCacheWidth: 180,
                        memCacheHeight: 120,
                        fit: BoxFit.contain,
                        fallbackSize: 48,
                        channelName: channel.name,
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          current?.title ?? channel.name,
                          style: const TextStyle(
                            color: _C.textPrime,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        if (current != null) ...[
                          Row(
                            children: [
                              Text(
                                '${_fmt(current.startTime)} – ${_fmt(current.endTime)}',
                                style: const TextStyle(
                                  color: _C.textSub,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 12),
                              if (current.isLive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _C.live,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'live'.tr,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: current.progress,
                              backgroundColor: _C.divider,
                              valueColor: const AlwaysStoppedAnimation(
                                _C.accent,
                              ),
                              minHeight: 3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (current.description.isNotEmpty)
                            Text(
                              current.description,
                              style: const TextStyle(
                                color: _C.textSub,
                                fontSize: 11,
                                height: 1.4,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            )
                          else if (next != null)
                            Text(
                              'Next: ${next.title}',
                              style: const TextStyle(
                                color: _C.textDim,
                                fontSize: 11,
                              ),
                            ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: (_inPanel && infoPanelIndex == 0)
                                    ? Colors.white
                                    : _C.accent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.play_arrow,
                                    color: (_inPanel && infoPanelIndex == 0)
                                        ? _C.bg
                                        : Colors.white,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'watch_now'.tr,
                                    style: TextStyle(
                                      color: (_inPanel && infoPanelIndex == 0)
                                          ? _C.bg
                                          : Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            _FavBtn(
                              vm: vm,
                              channel: channel,
                              highlight: _inPanel && infoPanelIndex == 1,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      );
    });
  }
}

class _EpgGrid extends StatefulWidget {
  const _EpgGrid({
    required this.vm,
    required this.onScrollReady,
  });
  final HomeVM vm;
  final void Function(ScrollController) onScrollReady;

  @override
  State<_EpgGrid> createState() => _EpgGridState();
}

class _EpgGridState extends State<_EpgGrid> {
  final _vCtrl = ScrollController();

  static const double _rowH = 72.0;
  static const double _headerH = 32.0;
  static const double _chanW = 320.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onScrollReady(_vCtrl);
    });
  }

  @override
  void dispose() {
    _vCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Obx(() {
          final channels = widget.vm.filteredChannels.toList();
          final focusedIdx = widget.vm.focusedChannelIndex.value;
          return Column(
            children: [
              Container(
                height: _headerH,
                color: _C.surface,
                child: Row(
                  children: [
                    Container(
                      width: _chanW,
                      alignment: Alignment.center,
                      child: const _ClockWidget(),
                    ),
                    Container(width: 1, color: _C.divider),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 16),
                        child: Align(
                          alignment: Alignment.center,
                          child: Text(
                            'guide'.tr,
                            style: const TextStyle(
                              color: _C.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: _C.divider),
              Expanded(
                child: channels.isEmpty
                    ? Center(
                        child: Text(
                          'no_channels'.tr,
                          style: const TextStyle(color: _C.textDim),
                        ),
                      )
                    : ListView.builder(
                        controller: _vCtrl,
                        itemCount: channels.length,
                        itemExtent: _rowH,
                        physics: const NeverScrollableScrollPhysics(),
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: false,
                        cacheExtent: 200,
                        itemBuilder: (_, index) {
                          final ch = channels[index];
                          return RepaintBoundary(
                            key: ValueKey(ch.streamUrl),
                            child: _EpgRow(
                              channel: ch,
                              index: index,
                              rowH: _rowH,
                              chanW: _chanW,
                              currentProg: null,
                              isSelected: index == focusedIdx,
                              onTap: () => widget.vm.onChannelSelected(ch),
                              onDoubleTap: () =>
                                  Get.toNamed('/player', arguments: ch),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        });
      },
    );
  }
}

class _EpgRow extends StatelessWidget {
  const _EpgRow({
    required this.channel,
    required this.index,
    required this.rowH,
    required this.chanW,
    required this.currentProg,
    required this.isSelected,
    required this.onTap,
    required this.onDoubleTap,
  });
  final ChannelModel channel;
  final int index;
  final double rowH, chanW;
  final EpgProgramme? currentProg;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: rowH,
      decoration: BoxDecoration(color: index.isEven ? _C.surface3 : _C.surface),
      child: Row(
        children: [
          SizedBox(
            width: chanW,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: _NetImg(
                      url: channel.logoUrl,
                      width: 32,
                      height: 32,
                      fallbackSize: 16,
                      channelName: channel.name,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      channel.name,
                      style: TextStyle(
                        color: isSelected ? _C.accent : _C.textSub,
                        fontSize: 11,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (isSelected)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: _C.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(width: 1, color: _C.divider),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Obx(() {
                final prog =
                    Get.find<EpgVM>().currentProgrammes[channel.streamUrl];
                return Text(
                  prog?.title ?? 'Live TV',
                  style: TextStyle(
                    color: isSelected ? _C.textPrime : _C.textDim,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _FavBtn extends StatelessWidget {
  const _FavBtn({
    required this.vm,
    required this.channel,
    this.highlight = false,
  });
  final HomeVM vm;
  final ChannelModel channel;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isFav = vm.isFavorite(channel);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => vm.toggleFavorite(channel),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: highlight
                ? Colors.white
                : (isFav ? _C.accentDim : _C.surface),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            isFav ? Icons.bookmark : Icons.bookmark_outline,
            color: highlight ? _C.bg : (isFav ? _C.accent : _C.textDim),
            size: 17,
          ),
        ),
      );
    });
  }
}

class _SettingsOverlay extends StatelessWidget {
  const _SettingsOverlay({required this.vm});
  final HomeVM vm;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!vm.showSettings.value) return const SizedBox.shrink();
      final hasSection =
          vm.selectedSettingsSection.value.isNotEmpty &&
          !vm.selectedSettingsSection.value.endsWith('_focus');
      return SizedBox.expand(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: Container(color: Colors.black54)),
            SizedBox(
              width: 360,
              child: Container(
                color: hasSection ? _C.surface2 : _C.surface,
                child: hasSection
                    ? _SettingsSectionContent(vm: vm)
                    : _SettingsMenu(vm: vm),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _SettingsMenu extends StatelessWidget {
  const _SettingsMenu({required this.vm});
  final HomeVM vm;

  static const _items = [
    (Icons.language_outlined, 'language'),
    (Icons.lock_outline, 'parental_controls'),
    (Icons.info_outline, 'about'),
  ];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: MediaQuery.of(context).size.height,
          ),
          child: IntrinsicHeight(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 40, 20, 16),
                  child: Center(
                    child: Text(
                      'settings'.tr,
                      style: const TextStyle(
                        color: _C.textPrime,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Container(height: 1, color: _C.divider),
                for (final item in _items)
                  _SettingsMenuItem(vm: vm, icon: item.$1, label: item.$2),
                Container(height: 1, color: _C.divider),
                Obx(() {
                  final isSelected =
                      vm.selectedSettingsSection.value == 'logout_focus';
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      border: Border(
                        left: BorderSide(
                          color: isSelected ? Colors.red : Colors.transparent,
                          width: 3,
                        ),
                        top: const BorderSide(color: _C.divider),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.logout, color: Colors.red, size: 18),
                        const SizedBox(width: 14),
                        Text(
                          'logout'.tr,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsMenuItem extends StatelessWidget {
  const _SettingsMenuItem({
    required this.vm,
    required this.icon,
    required this.label,
  });
  final HomeVM vm;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isSelected =
          vm.selectedSettingsSection.value == label ||
          vm.selectedSettingsSection.value == '${label}_focus';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: const BoxDecoration(
          color: Colors.transparent,
          border: Border(bottom: BorderSide(color: _C.divider)),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? _C.accent : _C.textDim, size: 18),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label.tr,
                style: TextStyle(
                  color: isSelected ? _C.accent : _C.textSub,
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            const Icon(Icons.chevron_right, color: _C.textDim, size: 16),
          ],
        ),
      );
    });
  }
}

class _SettingsSectionContent extends StatelessWidget {
  const _SettingsSectionContent({required this.vm});
  final HomeVM vm;

  @override
  Widget build(BuildContext context) {
    final s = Get.find<SettingsVM>();
    return Column(
      children: [
        Container(height: 1, color: _C.divider),
        Expanded(
          child: Obx(() {
            final section = vm.selectedSettingsSection.value.replaceAll(
              '_focus',
              '',
            );
            if (section == 'parental_controls') return _ParentalBody(s: s);
            if (section == 'about') return const _AboutBody();
            if (section == 'language') return _LanguageBody(vm: s);
            return const SizedBox.shrink();
          }),
        ),
      ],
    );
  }
}

class _AboutBody extends StatelessWidget {
  const _AboutBody();
  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'STREAMZ TV',
          style: TextStyle(
            color: _C.accent,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
          ),
        ),
        SizedBox(height: 12),
        Text(
          'Version 1.0.0',
          style: TextStyle(color: _C.textSub, fontSize: 14),
        ),
        SizedBox(height: 6),
        Text(
          'Premium IPTV Experience',
          style: TextStyle(color: _C.textDim, fontSize: 12),
        ),
      ],
    ),
  );
}

class _ParentalBody extends StatefulWidget {
  const _ParentalBody({required this.s});
  final SettingsVM s;
  @override
  State<_ParentalBody> createState() => _ParentalBodyState();
}

class _ParentalBodyState extends State<_ParentalBody> {
  final _pin1 = TextEditingController();
  final _pin2 = TextEditingController();
  final _pin1Focus = FocusNode();
  final _pin2Focus = FocusNode();
  bool _pin1Typing = false;
  bool _pin2Typing = false;
  String? _error;
  SettingsVM get s => widget.s;

  @override
  void initState() {
    super.initState();
    final homeVm = Get.find<HomeVM>();
    homeVm.onParentalSubmit = _submit;
    homeVm.onParentalKey = (key) => handleParentalKey(key, homeVm);
  }

  @override
  void dispose() {
    Get.find<HomeVM>().onParentalSubmit = null;
    Get.find<HomeVM>().onParentalKey = null;
    _pin1.dispose();
    _pin2.dispose();
    _pin1Focus.dispose();
    _pin2Focus.dispose();
    super.dispose();
  }

  void _submit() {
    if (s.setPin(_pin1.text, _pin2.text)) {
      _pin1.clear();
      _pin2.clear();
      setState(() {
        _error = null;
        _pin1Typing = false;
        _pin2Typing = false;
      });
      _pin1Focus.unfocus();
      _pin2Focus.unfocus();
      Get.find<HomeVM>().settingsSectionIndex.value = 0;
    } else {
      setState(() => _error = 'PINs do not match or must be 4 digits');
    }
  }

  void handleParentalKey(LogicalKeyboardKey key, HomeVM vm) {
    final idx = vm.settingsSectionIndex.value;
    final hasPinSet = s.pinConfirmed.value;
    final maxIdx = hasPinSet ? 1 : 3;

    if (key == LogicalKeyboardKey.arrowUp) {
      if (idx > 0) vm.settingsSectionIndex.value = idx - 1;
      _unfocusPinFields();
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (idx < maxIdx) vm.settingsSectionIndex.value = idx + 1;
      _unfocusPinFields();
      return;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _activateParentalItem(idx, hasPinSet, vm);
      return;
    }
  }

  void _unfocusPinFields() {
    _pin1Focus.unfocus();
    _pin2Focus.unfocus();
    setState(() {
      _pin1Typing = false;
      _pin2Typing = false;
    });
  }

  void _activateParentalItem(int idx, bool hasPinSet, HomeVM vm) {
    switch (idx) {
      case 0:
        s.toggleParental(!s.parentalEnabled.value);
        break;
      case 1:
        if (hasPinSet) {
          s.clearPin();
        } else {
          setState(() => _pin1Typing = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _pin1Focus.requestFocus();
          });
        }
        break;
      case 2:
        if (!hasPinSet) {
          setState(() => _pin2Typing = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _pin2Focus.requestFocus();
          });
        }
        break;
      case 3:
        if (!hasPinSet) _submit();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final homeVm = Get.find<HomeVM>();
    return Obx(() {
      final dpadIndex = homeVm.settingsSectionIndex.value;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'parental_controls'.tr,
              style: const TextStyle(
                color: _C.textPrime,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: dpadIndex == 0 ? Colors.white : Colors.transparent,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: _Toggle(
                title: 'enable_parental'.tr,
                value: s.parentalEnabled,
                onChanged: s.toggleParental,
              ),
            ),
            const SizedBox(height: 16),
            Obx(
              () => s.pinConfirmed.value
                  ? _pinSetRow(dpadIndex)
                  : _pinSetupForm(dpadIndex),
            ),
          ],
        ),
      );
    });
  }

  Widget _pinSetRow(int dpadIndex) => Row(
    children: [
      Text('pin_set'.tr, style: const TextStyle(color: _C.textSub, fontSize: 13)),
      const Spacer(),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: _C.surface2,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: dpadIndex == 1 ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
        child: Text(
          'clear_pin'.tr,
          style: const TextStyle(color: Colors.red, fontSize: 13),
        ),
      ),
    ],
  );

  Widget _pinSetupForm(int dpadIndex) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        controller: _pin1,
        focusNode: _pin1Focus,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        readOnly: !_pin1Typing,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(color: _C.textPrime, fontSize: 13),
        decoration: InputDecoration(
          labelText: 'New PIN',
          labelStyle: const TextStyle(color: _C.textDim),
          filled: true,
          fillColor: _C.surface2,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: dpadIndex == 1 ? Colors.white : Colors.transparent,
              width: 2,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: dpadIndex == 1 ? Colors.white : _C.accent,
              width: 2,
            ),
          ),
          counterText: '',
        ),
        onSubmitted: (_) {
          _pin1Focus.unfocus();
          setState(() => _pin1Typing = false);
          Get.find<HomeVM>().settingsSectionIndex.value = 2;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _pin2Focus.requestFocus();
              setState(() => _pin2Typing = true);
            }
          });
        },
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _pin2,
        focusNode: _pin2Focus,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        readOnly: !_pin2Typing,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(color: _C.textPrime, fontSize: 13),
        decoration: InputDecoration(
          labelText: 'Confirm PIN',
          labelStyle: const TextStyle(color: _C.textDim),
          filled: true,
          fillColor: _C.surface2,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: dpadIndex == 2 ? Colors.white : Colors.transparent,
              width: 2,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: dpadIndex == 2 ? Colors.white : _C.accent,
              width: 2,
            ),
          ),
          counterText: '',
        ),
        onSubmitted: (_) {
          _pin2Focus.unfocus();
          setState(() => _pin2Typing = false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _submit();
          });
        },
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
      ],
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: _C.accent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: dpadIndex == 3 ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
        child: const Text(
          'Set PIN',
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final RxBool value;
  final Function(bool) onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _C.divider)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: _C.textPrime, fontSize: 13),
          ),
        ),
        Obx(
          () => Switch(
            value: value.value,
            onChanged: onChanged,
            activeTrackColor: _C.accent,
            inactiveThumbColor: _C.textDim,
            inactiveTrackColor: _C.surface2,
          ),
        ),
      ],
    ),
  );
}

class _LanguageBody extends StatelessWidget {
  const _LanguageBody({required this.vm});
  final SettingsVM vm;

  @override
  Widget build(BuildContext context) {
    final homeVm = Get.find<HomeVM>();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'language'.tr,
            style: const TextStyle(
              color: _C.textPrime,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'select_language_sub'.tr,
            style: const TextStyle(color: _C.textDim, fontSize: 12),
          ),
          const SizedBox(height: 20),
          Obx(() {
            final dpadIndex = homeVm.settingsSectionIndex.value;
            return Column(
              children: ['English', 'Spanish'].asMap().entries.map((e) {
                final isSelected = vm.language.value == e.value;
                final isDpad = dpadIndex == e.key;
                // FIX: Check if we're inside language section (either 'language' or 'language_focus')
                // so the blue indicator follows D-pad focus when navigating
                final isInLanguageSection = homeVm.selectedSettingsSection.value == 'language' ||
                                            homeVm.selectedSettingsSection.value == 'language_focus';
                final isBlue = isInLanguageSection ? isDpad : isSelected;

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: _C.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.transparent, width: 0),
                  ),
                  child: Row(
                    children: [
                      Text(
                        e.value == 'English' ? '🇺🇸' : '🇲🇽',
                        style: const TextStyle(fontSize: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.value,
                              style: TextStyle(
                                color: isBlue ? _C.accent : _C.textPrime,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              e.value == 'English'
                                  ? 'English (US)'
                                  : 'Espanol (Mexico)',
                              style: const TextStyle(
                                color: _C.textDim,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isSelected)
                        const Icon(
                          Icons.check_circle,
                          color: _C.accent,
                          size: 18,
                        ),
                    ],
                  ),
                );
              }).toList(),
            );
          }),
        ],
      ),
    );
  }
}

class _NetImg extends StatelessWidget {
  const _NetImg({
    required this.url,
    this.width,
    this.height,
    this.memCacheWidth,
    this.memCacheHeight,
    this.fit = BoxFit.contain,
    this.fallbackSize = 18,
    this.channelName = '',
  });
  final String url;
  final double? width, height;
  final int? memCacheWidth, memCacheHeight;
  final BoxFit fit;
  final double fallbackSize;
  final String channelName;

  Widget _fallback() {
    return Container(
      width: width,
      height: height,
      color: const Color(0xFF1E1E1E),
      child: Center(
        child: FittedBox(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text(
                'STREAMZ',
                style: TextStyle(
                  color: Color(0xFF555555),
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              Text(
                'TV',
                style: TextStyle(
                  color: Color(0xFF444444),
                  fontSize: 9,
                  letterSpacing: 3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return _fallback();
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: _imgCache,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: memCacheWidth ?? width?.toInt().clamp(1, 96),
      memCacheHeight: memCacheHeight ?? height?.toInt().clamp(1, 96),
      fadeInDuration: Duration.zero,
      placeholder: (_, _) => _fallback(),
      errorWidget: (_, _, _) => _fallback(),
    );
  }
}

class _ClockWidget extends StatelessWidget {
  const _ClockWidget();

  String _fmtDate(DateTime dt) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${days[dt.weekday - 1]}, ${dt.day} ${months[dt.month - 1]}  $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DateTime>(
      stream: Stream.periodic(
        const Duration(minutes: 1),
        (_) => DateTime.now(),
      ),
      initialData: DateTime.now(),
      builder: (context, snapshot) => Text(
        _fmtDate(snapshot.data ?? DateTime.now()),
        style: const TextStyle(
          color: _C.accent,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
