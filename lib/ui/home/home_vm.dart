import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter/services.dart';
import 'package:streamz_tv/routes/app_pages.dart';
import 'package:streamz_tv/ui/epg/epg_vm.dart';
import 'package:streamz_tv/utils/prefs_helper.dart';
import '../../data/repos/channel_repo.dart';
import '../../models/channel_model.dart';
import '../settings/settings_vm.dart';

EpgVM get epgVM => Get.find<EpgVM>();

// ─────────────────────────────────────────────────────────────
class HomeVM extends GetxController {
  final ChannelRepo _channelRepo = ChannelRepo();

  final channels = <ChannelModel>[].obs;
  final filteredChannels = <ChannelModel>[].obs;
  final categories = <String>[].obs;
  final mainCategories = <String>[].obs;
  final subCategoriesMap = <String, List<String>>{}.obs;

  final selectedCategory = 'All Channels'.obs;
  final selectedMainCategory = 'All Channels'.obs;

  final selectedChannel = Rxn<ChannelModel>();
  final focusedChannelIndex = 0.obs;

  final isLoading = false.obs;
  bool _isLoadingPage = false;
  // hasLoadError and loadErrorMessage removed — no error screen anymore.
  // All connectivity issues shown via snackbar only.
  final showSettings = false.obs;
  final showCategorySidebar = true.obs;
  final selectedSettingsSection = ''.obs;
  final settingsSectionIndex = 0.obs;
  VoidCallback? onParentalSubmit;
  Function(dynamic)? onParentalKey; // ← add this line

  final selectedMainTab = 'TV'.obs;
  final searchQuery = ''.obs;
  final favoriteChannelIds = <String>[].obs;

  final _categoryCountsListeners = <String, ValueNotifier<int>>{};
  ValueNotifier<int> getCategoryCountNotifier(String category) {
    return _categoryCountsListeners.putIfAbsent(
      category,
      () => ValueNotifier(0),
    );
  }

  Timer? _searchDebounce;

  static const _kChannel = MethodChannel('com.streamztv/data_engine');

  @override
  void onInit() {
    super.onInit();
    _loadFavoritesAndSync();

    _kChannel.setMethodCallHandler((call) async {
      if (call.method == 'channelUp') {
        _handlePlayerChannelUp();
      } else if (call.method == 'channelDown') {
        _handlePlayerChannelDown();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      loadChannels();
    });
  }

  void _handlePlayerChannelUp() {
    if (filteredChannels.isEmpty) return;
    int cur = focusedChannelIndex.value;
    if (cur > 0) {
      _selectAndPlay(cur - 1);
    }
    // Hard stop at first channel - no wrapping
  }

  void _handlePlayerChannelDown() {
    if (filteredChannels.isEmpty) return;
    int cur = focusedChannelIndex.value;
    if (cur < filteredChannels.length - 1) {
      _selectAndPlay(cur + 1);
    }
    // Hard stop at last channel - no pagination/wrapping
  }

  void _selectAndPlay(int index) {
    focusedChannelIndex.value = index;
    final ch = filteredChannels[index];
    onChannelSelected(ch);
    // Use switchStream so the existing PlayerActivity reloads in-place without
    // adding a new Activity to the back stack. Kotlin opens a new Activity only
    // when no player is currently open (instance == null).
    _kChannel.invokeMethod('switchStream', {
      'streamUrl': ch.streamUrl,
      'title': ch.name,
      'isLive': true,
    });
  }

  void openNativePlayer(ChannelModel channel) {
    _kChannel.invokeMethod('openPlayer', {
      'streamUrl': channel.streamUrl,
      'title': channel.name,
      'isLive': true,
    });
  }

  Future<void> _loadFavoritesAndSync() async {
    final favs = await _channelRepo.loadAndSyncFavorites();
    favoriteChannelIds.assignAll(favs);
  }

  @override
  void onClose() {
    _kChannel.setMethodCallHandler(null);
    _searchDebounce?.cancel();
    super.onClose();
  }

  // Native Data Engine pagination state
  static const int _pageSize = 30;

  Future<void> retryLoadChannels() async {
    await loadChannels();
  }

  Future<void> loadChannels() async {
    isLoading.value = true;

    // Sync JSON from server to Kotlin SQLite Database
    final success = await _channelRepo.syncChannels();
    if (!success) {
      isLoading.value = false;
      return;
    }

    // Load categories ordered from Kotlin (no client-side sorting)
    final cats = await _channelRepo.getCategories();

    // Pin "All Channels" and "Favorites" to the very top, then server cats
    const pinned = ['All Channels', 'Favorites'];
    final serverCats = cats.where((c) => !pinned.contains(c)).toList();
    final orderedCats = [...pinned, ...serverCats];

    categories.value = orderedCats;

    // Treat all categories as "main" with empty subcategory maps
    final map = <String, List<String>>{};
    for (var cat in orderedCats) {
      map[cat] = [];
    }

    mainCategories.value = orderedCats;
    subCategoriesMap.value = map;

    // Default selection
    if (orderedCats.isNotEmpty) {
      selectedMainCategory.value = orderedCats[0];
      selectedCategory.value = orderedCats[0];
    }

    // Fetch total category layout fast
    final counts = await _channelRepo.getCategoryCounts();
    counts.forEach((cat, count) {
      getCategoryCountNotifier(cat).value = count;
    });
    final allCount = await _channelRepo.getChannelCount('All Channels');
    getCategoryCountNotifier('All Channels').value = allCount;

    // Load first 30 items
    _channelRepo.resetPagination();
    await _loadCurrentPage();

    isLoading.value = false;

    // Post-load
    epgVM.loadEpg();
  }

  Future<void> _loadCurrentPage({bool append = false}) async {
    if (_isLoadingPage) return;
    _isLoadingPage = true;

    final cat = selectedCategory.value;
    final q = searchQuery.value.trim();
    final offset = _channelRepo.currentOffset;

    List<ChannelModel> slice;
    if (q.isNotEmpty) {
      slice = await _channelRepo.searchChannels(
        q,
        limit: _pageSize,
        offset: offset,
      );
      _channelRepo.setTotalCount(
        1000,
      ); // Search has unknown upper bound without an extra search count query
    } else {
      slice = await _channelRepo.getChannels(
        cat,
        limit: _pageSize,
        offset: offset,
      );
      final catCount = await _channelRepo.getChannelCount(cat);
      _channelRepo.setTotalCount(catCount);
    }

    if (append) {
      filteredChannels.addAll(slice);
    } else {
      filteredChannels.value = slice;
      if (slice.isNotEmpty) {
        selectedChannel.value = slice.first;
        focusedChannelIndex.value = 0;
      }
    }
    _isLoadingPage = false;

    // Load EPG explicitly for the current window of channels
    epgVM.loadVisibleEpg(slice);
  }

  Future<void> loadNextPage() async {
    if (!_channelRepo.hasMore) return;
    _channelRepo.advancePage();
    await _loadCurrentPage(append: true);
  }

  Future<void> loadPrevPage() async {
    // Disabled for infinite scroll
  }

  void handleLowMemory() {
    epgVM.releaseEpgMemory();
    DefaultCacheManager().emptyCache();
    Future.delayed(const Duration(seconds: 2), () {
      epgVM.reloadFromDisk();
    });
  }

  void toggleCategorySidebar() =>
      showCategorySidebar.value = !showCategorySidebar.value;

  void openSettings() {
    selectedSettingsSection.value = '';
    showSettings.value = true;
  }

  void openSettingsSection(String section) =>
      selectedSettingsSection.value = section;

  void closeSettings() {
    showSettings.value = false;
    selectedSettingsSection.value = '';
  }

  void backToSettingsMenu() => selectedSettingsSection.value = '';

  void setMainTab(String tab) {
    if (selectedMainTab.value == tab) return;
    selectedMainTab.value = tab;
    if (tab != 'Search') {
      searchQuery.value = '';
    } else {
      showCategorySidebar.value = true;
      selectedChannel.value = null;
    }
    applyFilters();
  }

  void updateSearchQuery(String query) {
    searchQuery.value = query;
    _searchDebounce?.cancel();
    if (query.isEmpty) {
      applyFilters();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      applyFilters();
    });
  }

  /// Alias — the search bar TextField calls this name.
  void updateChannelSearch(String query) => updateSearchQuery(query);

  void filterByCategory(String category) {
    selectedCategory.value = category;

    // Update selectedMainCategory to match: find which main category contains this subcategory
    if (category == 'All Channels' || category == 'Favorites') {
      selectedMainCategory.value = category;
    } else {
      // Find the main category that contains this subcategory
      for (var mainCat in mainCategories) {
        if (mainCat == 'All Channels' || mainCat == 'Favorites') continue;
        final subs = subCategoriesMap[mainCat] ?? [];
        if (subs.contains(category)) {
          selectedMainCategory.value = mainCat;
          break;
        }
      }
    }

    applyFilters();
  }

  // streamId is what Native SQLite DataEngine uses for the IN (?) query
  String _channelKey(ChannelModel channel) => channel.streamId;

  void toggleFavorite(ChannelModel channel) async {
    final key = _channelKey(channel);

    // Optimistic UI update — RxList mutation triggers Obx in _FavBtn instantly.
    if (favoriteChannelIds.contains(key)) {
      favoriteChannelIds.remove(key);
    } else {
      favoriteChannelIds.insert(0, key);
    }
    getCategoryCountNotifier('Favorites').value = favoriteChannelIds.length;

    // Only reload the channel list when the user is viewing the Favorites
    // category — new fav must appear / removed fav must disappear from the list.
    // For ALL other categories the _FavBtn Obx already shows the toggle
    // instantly without a full list reload (and without resetting
    // selectedChannel / focusedChannelIndex to 0).
    if (selectedCategory.value == 'Favorites') {
      applyFilters();
    }

    // Native Update + Sync
    final updated = await _channelRepo.toggleFavoriteAndSync(key);
    favoriteChannelIds.assignAll(updated);
  }

  bool isFavorite(ChannelModel channel) =>
      favoriteChannelIds.contains(_channelKey(channel));

  void onChannelSelected(ChannelModel channel) {
    if (selectedChannel.value?.streamUrl == channel.streamUrl) return;
    selectedChannel.value = channel;
    final idx = filteredChannels.indexWhere(
      (c) => c.streamUrl == channel.streamUrl,
    );
    if (idx >= 0) {
      focusedChannelIndex.value = idx;

      // Infinite scroll trigger: when > 70% scrolled, grab next slice
      if (idx >= filteredChannels.length * 0.7) {
        loadNextPage();
      }
    }
  }

  Future<void> watchChannel(ChannelModel channel) async {
    final settings = Get.find<SettingsVM>();
    // Show PIN dialog if parental control is enabled and content is adult
    // (pinConfirmed is irrelevant here - it just tracks if a PIN exists)
    if (settings.parentalEnabled.value && channel.isAdult) {
      _showPinDialog(channel);
      return;
    }

    onChannelSelected(channel);
    openNativePlayer(channel);
  }

  void _showPinDialog(ChannelModel channel) {
    final pinCtrl = TextEditingController();
    String? pinError;

    Get.dialog(
      StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: const Color(0xFF141414),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF282828)),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.lock_outline,
                color: Color(0xFF4B9EFF),
                size: 20,
              ),
              const SizedBox(width: 10),
              Text(
                'parental_controls'.tr,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'enter_pin'.tr,
                style: const TextStyle(color: Color(0xFF9E9E9E), fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                maxLength: 6,
                autofocus: true,
                // TV remote: pressing Enter/OK directly triggers unlock
                onSubmitted: (_) {
                  final s = Get.find<SettingsVM>();
                  if (s.checkPin(pinCtrl.text)) {
                    Get.back();
                    onChannelSelected(channel);
                    openNativePlayer(channel);
                  } else {
                    setState(() => pinError = 'incorrect_pin'.tr);
                  }
                },
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  letterSpacing: 8,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF1E1E1E),
                  counterText: '',
                  errorText: pinError,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(
                      color: Color(0xFF4B9EFF),
                      width: 1,
                    ),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Colors.red, width: 1),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(),
              child: Text(
                'cancel'.tr,
                style: const TextStyle(color: Color(0xFF9E9E9E)),
              ),
            ),
            TextButton(
              onPressed: () {
                final s = Get.find<SettingsVM>();
                if (s.checkPin(pinCtrl.text)) {
                  Get.back();
                  onChannelSelected(channel);
                  openNativePlayer(channel);
                } else {
                  setState(() => pinError = 'incorrect_pin'.tr);
                }
              },
              child: Text(
                'unlock'.tr,
                style: const TextStyle(
                  color: Color(0xFF4B9EFF),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Concurrency guard — prevents two isolates running simultaneously.
  // If called while already running, queues one retry for after completion.
  Future<void> applyFilters() async {
    _channelRepo.resetPagination();
    await _loadCurrentPage();
  }

  /// ITEM 4: Complete logout with all cache clearing
  Future<void> logout() async {
    // Clear static password cache so old account's stream URLs stop working
    ChannelModel.setSessionPassword('');

    // Clear Flutter image cache
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();

    // Clear cached_network_image and flutter_cache_manager cache
    try {
      await DefaultCacheManager().emptyCache();
    } catch (_) {}

    // Clear native SQLite database (channels, VOD, series, EPG)
    try {
      await _kChannel.invokeMethod('clearAllData');
    } catch (_) {}

    // Clear all session data
    await PrefsHelper.clearSession();
    await PrefsHelper.setTermsAccepted(false);

    Get.offAllNamed(Routes.LOGIN);
  }
}
