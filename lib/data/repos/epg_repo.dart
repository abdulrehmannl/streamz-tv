import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../models/epg_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─────────────────────────────────────────────────────────────────────────────
// EPG REPO (Native SQLite Bridge)
//
// EPG parsing and storage has been completely offloaded to Kotlin/SQLite
// to eliminate 250MB+ RAM spikes caused by Dart's JSON/XML parsing.
// ─────────────────────────────────────────────────────────────────────────────

class EpgRepo {
  static const _channel = MethodChannel('com.streamztv/data_engine');

  Future<Map<String, List<EpgProgramme>>?> loadCacheOnly() async {
    // There is no Dart-side "Cache" to load into memory anymore.
    // EPG is requested on-the-fly per channel as they render on screen.
    return {};
  }

  Future<int> getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('epg_last_sync') ?? 0;
  }

  Future<String> checkCacheAge() async {
    final lastSync = await getLastSyncTime();
    if (lastSync == 0) return 'expired';

    final now = DateTime.now().millisecondsSinceEpoch;
    final diffHours = (now - lastSync) / (1000 * 3600);

    // Even if the timestamp is recent, treat as expired if DB has no data
    // (e.g. after reinstall, DB upgrade, or first-ever run on this device).
    if (diffHours < 6.0) {
      // Verify DB actually has programmes before declaring FRESH
      try {
        final stats = await getEpgStats();
        final progCount = (stats['totalProgrammes'] as num?)?.toInt() ?? 0;
        if (progCount == 0) return 'expired'; // timestamp says fresh but DB is empty
      } catch (_) {}
      return 'fresh';
    }
    if (diffHours < 24.0) return 'stale';
    return 'expired';
  }


  Map<String, String> displayNameToId = {};

  Future<void> loadDisplayNameMap() async {
    try {
      final mapData = await _channel.invokeMethod<Map<dynamic, dynamic>>('getDisplayNameMap');
      if (mapData != null) {
        displayNameToId = mapData.map((k, v) => MapEntry(k.toString(), v.toString()));
        debugPrint('[EPG] Loaded displayNameToId map with ${displayNameToId.length} entries');
      }
    } catch (e) {
      debugPrint('[EPG] loadDisplayNameMap error: $e');
    }
  }

  Future<Map<String, dynamic>> getEpgStats() async {
    try {
      final stats = await _channel.invokeMethod<Map<dynamic, dynamic>>('getEpgStats');
      if (stats == null) return {};
      return Map<String, dynamic>.from(stats);
    } catch (e) {
      debugPrint('[EPG] getEpgStats error: $e');
      return {};
    }
  }

  Future<Map<String, List<EpgProgramme>>> fetchEpg({
    required String serverUrl,
    required String username,
    required String password,
    bool force = false,
    bool clearOld = true,
  }) async {
    if (kIsWeb || serverUrl.isEmpty) return {};
    try {
      final epgUrl = '$serverUrl/xmltv.php?username=$username&password=$password';
      final maskedUrl = epgUrl.replaceFirst('password=$password', 'password=***');
      debugPrint('[EPG] Source: Server | URL: $maskedUrl');
      
      final lastSync = await getLastSyncTime();
      final ageHours = lastSync == 0 ? 0.0 : (DateTime.now().millisecondsSinceEpoch - lastSync) / (1000 * 3600);
      final cacheDecision = force ? 'force' : await checkCacheAge();
      debugPrint('[EPG] Cache age: ${ageHours.toStringAsFixed(1)} hours | Decision: $cacheDecision');

      final bool? success = await _channel.invokeMethod('syncEpg', {
        'epgUrl': epgUrl,
        'clearOld': clearOld,
      });

      if (success == true) {
        final prefs = await SharedPreferences.getInstance();
        prefs.setInt('epg_last_sync', DateTime.now().millisecondsSinceEpoch);
        
        final keys = prefs.getKeys().toList();
        for (final k in keys) {
          if (k.startsWith('epg_match_')) prefs.remove(k);
        }
        
        final stats = await _channel.invokeMethod<Map<dynamic, dynamic>>('getEpgStats');
        final progCount = stats?['totalProgrammes'] ?? 0;
        debugPrint('[EPG] Result: Success | Programmes: $progCount');
      } else {
        debugPrint('[EPG] Result: Failed | Programmes: 0');
      }
    } catch (e) {
      debugPrint('[EPG] NATIVE SYNC EPG ERROR: $e');
      debugPrint('[EPG] Result: Error | Programmes: 0');
    }
    return {}; // EpgVM shouldn't expect the whole map back
  }

  Future<Map<String, List<EpgProgramme>>> fetchEpgFromUrl(String url, {bool clearOld = false, bool force = false}) async {
    if (kIsWeb || url.isEmpty) return {};
    try {
      debugPrint('[EPG] Source: Remote Config | URL: $url');
      final lastSync = await getLastSyncTime();
      final ageHours = lastSync == 0 ? 0.0 : (DateTime.now().millisecondsSinceEpoch - lastSync) / (1000 * 3600);
      final cacheDecision = force ? 'force' : await checkCacheAge();
      debugPrint('[EPG] Cache age: ${ageHours.toStringAsFixed(1)} hours | Decision: $cacheDecision');

      final bool? success = await _channel.invokeMethod('syncEpg', {
        'epgUrl': url,
        'clearOld': clearOld,
      });
      
      if (success == true && clearOld) {
        final prefs = await SharedPreferences.getInstance();
        prefs.setInt('epg_last_sync', DateTime.now().millisecondsSinceEpoch);
        
        final keys = prefs.getKeys().toList();
        for (final k in keys) {
          if (k.startsWith('epg_match_')) prefs.remove(k);
        }
        
        final stats = await _channel.invokeMethod<Map<dynamic, dynamic>>('getEpgStats');
        final progCount = stats?['totalProgrammes'] ?? 0;
        debugPrint('[EPG] Result: Success | Programmes: $progCount');
      } else {
        debugPrint('[EPG] Result: Success (no stats) | Programmes: 0');
      }
    } catch (e) {
      debugPrint('[EPG] NATIVE SYNC ADDON EPG ERROR: $e');
      debugPrint('[EPG] Result: Error | Programmes: 0');
    }
    return {}; 
  }

  void saveMergedCache(Map<String, List<EpgProgramme>> data) {
    // No-op. Native handles DB storage.
  }

  /// Single channel lookup directly to SQLite. Very fast, uses ~0 RAM.
  Future<Map<String, dynamic>> getEpgForChannel(String channelId, String name) async {
    if (kIsWeb) return {'matchedId': '', 'programmes': <EpgProgramme>[]};
    try {
      final raw = await _channel.invokeMethod('getEpgForChannel', {
        'channelId': channelId,
        'name': name,
      });

      if (raw == null) return {'matchedId': '', 'programmes': <EpgProgramme>[]};
      
      final rawMap = raw as Map<dynamic, dynamic>;
      final rawMatchedId = rawMap['matchedId'] as String? ?? channelId;
      final rawList = rawMap['programmes'] as List? ?? [];
      
      final programmes = rawList.map((item) {
        final map = item as Map<dynamic, dynamic>;
        return EpgProgramme(
          channelId: rawMatchedId,
          title: map['title'] as String? ?? '',
          description: map['description'] as String? ?? '',
          startTime: DateTime.fromMillisecondsSinceEpoch(map['startTime'] as int? ?? 0),
          endTime: DateTime.fromMillisecondsSinceEpoch(map['endTime'] as int? ?? 0),
        );
      }).toList();
      
      return {
        'matchedId': rawMatchedId,
        'programmes': programmes,
      };
    } catch (e) {
      debugPrint('NATIVE GET_EPG ERROR: $e');
      return {'matchedId': '', 'programmes': <EpgProgramme>[]};
    }
  }

  /// Batch request to fetch ALL timelines for multiple channel IDs.
  Future<Map<String, List<EpgProgramme>>> getEpgForChannelsBatch(List<String> channelIds) async {
    if (kIsWeb || channelIds.isEmpty) return {};
    try {
      final raw = await _channel.invokeMethod('getEpgForChannelsBatch', {
        'channelIds': channelIds,
      });
      if (raw == null) return {};

      final result = <String, List<EpgProgramme>>{};
      (raw as Map<dynamic, dynamic>).forEach((k, v) {
        final chId = k as String;
        final listRaw = v as List<dynamic>;
        result[chId] = listRaw.map((item) {
          final map = item as Map<dynamic, dynamic>;
          return EpgProgramme(
            channelId: chId,
            title: map['title'] as String? ?? '',
            description: map['description'] as String? ?? '',
            startTime: DateTime.fromMillisecondsSinceEpoch(map['startTime'] as int? ?? 0),
            endTime: DateTime.fromMillisecondsSinceEpoch(map['endTime'] as int? ?? 0),
          );
        }).toList();
      });
      return result;
    } catch (e) {
      debugPrint('NATIVE GET_BATCH_EPG ERROR: $e');
      return {};
    }
  }
}