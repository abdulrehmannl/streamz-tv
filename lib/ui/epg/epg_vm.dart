import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/repos/epg_repo.dart';
import '../../data/repos/vod_repo.dart';
import '../../data/repos/series_repo.dart';
import '../../models/epg_model.dart';
import '../../models/channel_model.dart';
import '../../utils/prefs_helper.dart';

// ─────────────────────────────────────────────────────────────────────────────
// NATIVE EPG VM (Zero Memory Architecture)
// ─────────────────────────────────────────────────────────────────────────────

class EpgVM extends GetxController {
  final EpgRepo _epgRepo = EpgRepo();

  // This map now holds ONLY the currently visible EPG data, not 30,000 channels.
  var epgData          = <String, List<EpgProgramme>>{}.obs;
  var currentProgrammes = <String, EpgProgramme>{}.obs;
  var isLoading        = false.obs;
  var isBackgroundSync = false.obs;

  bool _remoteConfigArrived = false;



  Future<bool> loadEpgFromCacheOnly() async {
    // Native SQLite handles cache entirely
    return true;
  }

  Future<void> loadEpg() async {
    debugPrint('[EPG] loadEpg() called');
    final session   = await PrefsHelper.getSession();
    final serverUrl = session['serverUrl'] ?? '';
    final username  = session['username']  ?? '';
    final password  = session['password']  ?? '';

    debugPrint('[EPG] Session: serverUrl=${serverUrl.isNotEmpty ? "YES" : "EMPTY"}, username=${username.isNotEmpty ? "YES" : "EMPTY"}');

    if (serverUrl.isEmpty) {
      debugPrint('[EPG] No server URL — aborting EPG load');
      return;
    }

    _startBackgroundDownload(serverUrl, username, password);
  }

  void notifyRemoteConfigArrived() {
    _remoteConfigArrived = true;
  }

  Future<String> _waitForAddonUrl({int maxWaitSeconds = 60}) async {
    _remoteConfigArrived = false;
    const pollInterval = 5;
    final attempts     = maxWaitSeconds ~/ pollInterval;

    for (int i = 0; i < attempts; i++) {
      final prefs    = await SharedPreferences.getInstance();
      final addonUrl = prefs.getString('epg_addon_url') ?? '';

      if (addonUrl.isNotEmpty) return addonUrl;

      if (_remoteConfigArrived) {
        final url = prefs.getString('epg_addon_url') ?? '';
        if (url.isNotEmpty) return url;
        return '';
      }

      if (i < attempts - 1) {
        await Future.delayed(const Duration(seconds: pollInterval));
      }
    }
    return '';
  }

  void _startBackgroundDownload(String serverUrl, String username, String password) {
    debugPrint('[EPG] _startBackgroundDownload() called');
    if (isBackgroundSync.value) {
      debugPrint('[EPG] Already syncing — skipping');
      return;
    }

    Future(() async {
      try {
        final cacheAge = await _epgRepo.checkCacheAge();
        final lastSync = await _epgRepo.getLastSyncTime();
        final ageHours = lastSync == 0 ? 0.0 : (DateTime.now().millisecondsSinceEpoch - lastSync) / (1000 * 3600);

        debugPrint('[EPG] Cache check: last sync ${ageHours.toStringAsFixed(1)} hours ago → ${cacheAge.toUpperCase()}');

      // Load display name map from existing DB (may be empty on first run)
      try {
        await _epgRepo.loadDisplayNameMap();
        final stats = await _epgRepo.getEpgStats();
        final totalChan = stats['totalChannels'] ?? 0;
        final progCount = stats['totalProgrammes'] ?? 0;
        final chanCount = stats['channelsWithEpg'] ?? 0;
        debugPrint('[EPG] Stats: totalChannels=$totalChan, channelsWithEpg=$chanCount, totalProgrammes=$progCount');
      } catch (_) {}

      if (cacheAge == 'fresh') {
        debugPrint('[EPG] Cache is FRESH — skipping EPG native sync');
      } else {
        // ── EXPIRED or STALE: sync now ──
        isBackgroundSync.value = true;
        if (cacheAge == 'expired') {
          debugPrint('[EPG] Cache is EXPIRED — starting IMMEDIATE sync');
        } else {
          debugPrint('[EPG] Cache is STALE — starting background sync');
        }

        try {
          // Try addon URL first (wait max 15 seconds)
          final addonUrl = await _waitForAddonUrl(maxWaitSeconds: 15);
          debugPrint('[EPG] Addon URL: ${addonUrl.isNotEmpty ? addonUrl : "NONE"}');

          if (addonUrl.isNotEmpty) {
            debugPrint('[EPG] Syncing from addon URL...');
            await _epgRepo.fetchEpgFromUrl(addonUrl, clearOld: true, force: true);
          } else {
            debugPrint('[EPG] Syncing from server URL...');
            await _epgRepo.fetchEpg(
              serverUrl: serverUrl,
              username: username,
              password: password,
              force: true,
              clearOld: true,
            );
          }

          // Reload display name map after sync
          await _epgRepo.loadDisplayNameMap();

          // Clear cached EPG so UI re-fetches fresh data
          epgData.clear();
          currentProgrammes.clear();

          final stats = await _epgRepo.getEpgStats();
          debugPrint('[EPG] Post-sync stats: programmes=${stats['totalProgrammes']}, channelsWithEpg=${stats['channelsWithEpg']}');

        } catch (e) {
          debugPrint('[EPG] Sync error: $e');
        }
      }

      // ── CONSECUTIVE BACKGROUND SYNC FOR VOD & SERIES ──
      debugPrint('[BACKGROUND] EPG stage complete. Checking VOD cache...');
      try {
        final vodRepo = VodRepo();
        if (!await vodRepo.isCacheValid()) {
          debugPrint('[BACKGROUND] VOD cache is stale. Syncing natively...');
          await vodRepo.sync();
          debugPrint('[BACKGROUND] VOD sync complete.');
        } else {
          debugPrint('[BACKGROUND] VOD cache is FRESH.');
        }
      } catch (e) {
        debugPrint('[BACKGROUND] VOD sync error: $e');
      }

      debugPrint('[BACKGROUND] Checking Series cache...');
      try {
        final seriesRepo = SeriesRepo();
        if (!await seriesRepo.isCacheValid()) {
          debugPrint('[BACKGROUND] Series cache is stale. Syncing natively...');
          await seriesRepo.sync();
          debugPrint('[BACKGROUND] Series sync complete.');
        } else {
          debugPrint('[BACKGROUND] Series cache is FRESH.');
        }
      } catch (e) {
        debugPrint('[BACKGROUND] Series sync error: $e');
      }
      debugPrint('[BACKGROUND] Entire Library Background Sync Completed.');
      } finally {
        isBackgroundSync.value = false;
        isLoading.value = false;
      }
    });
  }

  // ── NORMALISATION (mirrors Kotlin's normaliseName exactly) ──────
  static String _normaliseName(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'^[a-z]{2,5}[|:]\s*'), '')   // strip "EN| " prefix
        .replaceAll(RegExp(r'\s*(fhd|uhd|4k|hd|sd|720p|1080p)\s*$'), '')
        .replaceAll(RegExp(r'\s*\[.*?\]\s*'), '')
        .replaceAll(RegExp(r'\s*\(.*?\)\s*'), '')
        .replaceAll('&', 'and')
        .replaceAll('+', 'plus')
        .replaceAll(RegExp(r'[^a-z0-9]'), '')
        .trim();
  }

  // ── LAZY BATCH LOADING FOR UI ──────────────────────────────────────
  Future<void> loadVisibleEpg(List<ChannelModel> channels) async {
    final missingIds = <String>[];
    final emptyIdChannels = <ChannelModel>[];
    final idMap = <String, String>{};
    final prefs = await SharedPreferences.getInstance();
    
    // 1. Identify what we need to fetch
    for (final channel in channels) {
      if (!epgData.containsKey(channel.streamUrl)) {
        // --- STEP A: Pre-filter cache check ---
        final cachedMatch = prefs.getString('epg_match_${channel.streamUrl}');
        if (cachedMatch == 'NO_EPG') {
          epgData[channel.streamUrl] = [];
          continue; // Instantly bypass all layers
        } else if (cachedMatch != null && cachedMatch.isNotEmpty) {
          missingIds.add(cachedMatch);
          idMap[channel.streamUrl] = cachedMatch;
          continue; // Fast track to Layer 1 batch
        }
        
        String cid = channel.epgChannelId;
        
        // Fast UI-side name match if ID is blank
        if (cid.isEmpty) {
          final norm = _normaliseName(channel.name);
          cid = _epgRepo.displayNameToId[norm] ?? '';
          if (cid.isNotEmpty) {
            debugPrint('[EPG] FLUTTER MATCH: ${channel.name} -> $cid');
          }
        }
        
        if (cid.isNotEmpty) {
          missingIds.add(cid);
          idMap[channel.streamUrl] = cid;
        } else {
          emptyIdChannels.add(channel);
        }
      }
    }
    
    // 2. Batch fetch from Native using precise IDs
    if (missingIds.isNotEmpty) {
      debugPrint('[EPG] Requesting EPG for ${missingIds.length} channels');
      final batchData = await _epgRepo.getEpgForChannelsBatch(missingIds);
      debugPrint('[EPG] Received EPG for ${batchData.length} channels');
      
      for (final channel in channels) {
        if (!idMap.containsKey(channel.streamUrl)) continue; // skip NO_EPG pre-cached or fallback channels
        
        final cid = idMap[channel.streamUrl]!;
        final channelEpg = batchData[cid] ?? [];
        
        if (channelEpg.isNotEmpty) {
          epgData[channel.streamUrl] = channelEpg;
          try {
            currentProgrammes[channel.streamUrl] = channelEpg.firstWhere((p) => p.isLive);
          } catch (_) {}
          
          // Permanently cache the successful match
          prefs.setString('epg_match_${channel.streamUrl}', cid);
        } else {
          // It yielded 0 programmes. Forward to emptyIdChannels.
          prefs.remove('epg_match_${channel.streamUrl}'); // Clear it just in case
          if (!emptyIdChannels.contains(channel)) {
            emptyIdChannels.add(channel);
          }
        }
      }
    }

    // 3. Fallback to KOTLIN Fuzzy Matching for channels missed by exact mapping
    for (final channel in emptyIdChannels) {
      final fallbackResult = await _epgRepo.getEpgForChannel('', channel.name);
      final matchedId = fallbackResult['matchedId'] as String;
      final channelEpg = fallbackResult['programmes'] as List<EpgProgramme>;

      epgData[channel.streamUrl] = channelEpg;
      
      if (channelEpg.isNotEmpty) {
        // Success in Fallback. Cache the matched ID permanently.
        prefs.setString('epg_match_${channel.streamUrl}', matchedId);
        try {
          currentProgrammes[channel.streamUrl] = channelEpg.firstWhere((p) => p.isLive);
        } catch (_) {}
      } else {
        // Absolute Failure. NO_EPG forever.
        prefs.setString('epg_match_${channel.streamUrl}', 'NO_EPG');
      }
    }
    
    // 4. Purge old data to keep memory near 0 (limit map to ~90 channels max)
    if (epgData.length > 90) {
      final activeUrls = channels.map((c) => c.streamUrl).toSet();
      epgData.removeWhere((key, _) => !activeUrls.contains(key));
      currentProgrammes.removeWhere((key, _) => !activeUrls.contains(key));
    }
  }

  void releaseEpgMemory() {
    epgData.clear();
    currentProgrammes.clear();
  }

  Future<void> reloadFromDisk() async {
    // Native disk handles this implicitly.
  }

  // ── SYNCHRONOUS UI HELPERS ──────────────────────────────────────
  
  EpgProgramme? getCurrentProgramme(String dummyUrl, {String channelName = '', String streamUrl = ''}) {
    if (streamUrl.isEmpty) streamUrl = dummyUrl;
    
    // 1. Fast O(1) lookup for pre-cached live programme
    final cached = currentProgrammes[streamUrl] ?? currentProgrammes[dummyUrl];
    if (cached != null) return cached;
    
    // 2. Fallback: scan epgData for a currently-live or nearest-upcoming programme
    final list = epgData[streamUrl] ?? epgData[dummyUrl];
    if (list == null || list.isEmpty) return null;
    
    final now = DateTime.now();
    
    // Try to find a currently-live programme
    for (final p in list) {
      if (now.isAfter(p.startTime) && now.isBefore(p.endTime)) {
        currentProgrammes[streamUrl] = p; // cache for next call
        return p;
      }
    }
    
    // No live programme — return the nearest upcoming one
    for (final p in list) {
      if (p.startTime.isAfter(now)) {
        return p;
      }
    }
    
    // All programmes are in the past — return the most recent one
    return list.last;
  }

  EpgProgramme? getNextProgramme(String dummyUrl, {String channelName = '', String streamUrl = ''}) {
    if (streamUrl.isEmpty) streamUrl = dummyUrl;
    
    final list = epgData[streamUrl] ?? epgData[dummyUrl];
    if (list == null || list.isEmpty) return null;
    
    final now = DateTime.now();
    try {
      return list.firstWhere((p) => p.startTime.isAfter(now));
    } catch (_) {
      return null;
    }
  }

  List<EpgProgramme> getProgrammes(String dummyUrl, {String channelName = '', String streamUrl = ''}) {
    if (streamUrl.isEmpty) streamUrl = dummyUrl;
    return epgData[streamUrl] ?? epgData[dummyUrl] ?? [];
  }

  List<EpgProgramme> getVisibleProgrammes(
    String dummyUrl, {
    String channelName = '',
    String streamUrl = '',
    required DateTime windowStart,
    required DateTime windowEnd,
  }) {
    final all = getProgrammes(dummyUrl, channelName: channelName, streamUrl: streamUrl);
    if (all.isEmpty) return all;
    return all.where((p) =>
      p.endTime.isAfter(windowStart) && p.startTime.isBefore(windowEnd)
    ).toList();
  }
}
