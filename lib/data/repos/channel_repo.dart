import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../../models/channel_model.dart';
import '../../utils/prefs_helper.dart';

class ChannelRepo {
  static const MethodChannel _channel =
      MethodChannel('com.streamztv/data_engine');

  // ── Pagination state ─────────────────────────────────────────
  int _currentOffset = 0;
  int _totalCount    = 0;
  static const int pageSize = 20;

  int  get currentOffset => _currentOffset;
  int  get totalCount    => _totalCount;
  bool get hasMore       => _currentOffset + pageSize < _totalCount;

  void resetPagination()       { _currentOffset = 0; _totalCount = 0; }
  void advancePage()           { if (hasMore) _currentOffset += pageSize; }
  void setTotalCount(int count) { _totalCount = count; }

  // ── Sync ─────────────────────────────────────────────────────
  Future<bool> syncChannels() async {
    final session   = await PrefsHelper.getSession();
    final serverUrl = session['serverUrl'] ?? '';
    final username  = session['username']  ?? '';
    final password  = session['password']  ?? '';
    if (serverUrl.isEmpty) return false;
    ChannelModel.setSessionPassword(password);
    try {
      final success = await _channel.invokeMethod<bool>('syncChannels', {
        'serverUrl': serverUrl,
        'username':  username,
        'password':  password,
      });
      return success ?? false;
    } catch (e) {
      debugPrint('NATIVE SYNC ERROR: $e');
      return false;
    }
  }

  // ── Categories ───────────────────────────────────────────────
  Future<List<String>> getCategories() async {
    try {
      final List<dynamic>? cats =
          await _channel.invokeMethod('getCategories');
      return cats?.cast<String>() ?? [];
    } catch (e) {
      debugPrint('NATIVE GET_CATS ERROR: $e');
      return [];
    }
  }

  Future<Map<String, int>> getCategoryCounts() async {
    try {
      final Map<dynamic, dynamic>? raw =
          await _channel.invokeMethod('getCategoryCounts');
      if (raw == null) return {};
      return raw.map((k, v) => MapEntry(k as String, v as int));
    } catch (e) {
      debugPrint('NATIVE GET_CAT_COUNTS ERROR: $e');
      return {};
    }
  }

  // ── Favorites ────────────────────────────────────────────────
  Future<void> setFavorites(List<String> ids) async {
    try {
      await _channel.invokeMethod('setFavorites', {'ids': ids});
    } catch (e) {
      debugPrint('NATIVE SET_FAVS ERROR: $e');
    }
  }

  /// Loads favorites from disk and pushes them into Kotlin cache.
  Future<List<String>> loadAndSyncFavorites() async {
    final saved = await PrefsHelper.loadFavorites();
    final ids   = saved.toList();
    await setFavorites(ids);
    return ids;
  }

  /// Toggles in Kotlin, persists to disk, returns updated list.
  Future<List<String>> toggleFavoriteAndSync(String id) async {
    bool? isFav;
    try {
      isFav = await _channel.invokeMethod<bool>('toggleFavorite', {'id': id});
    } catch (e) {
      debugPrint('NATIVE TOGGLE_FAV ERROR: $e');
    }
    
    final saved = await PrefsHelper.loadFavorites();
    final updated = saved.toSet();
    
    if (isFav == null) {
      if (updated.contains(id)) {
        updated.remove(id);
      } else {
        updated.add(id);
      }
    } else if (isFav) {
      updated.add(id);
    } else {
      updated.remove(id);
    }
    
    await PrefsHelper.saveFavorites(updated);
    return updated.toList();
  }

  Future<void> toggleFavorite(String id) async {
    try {
      await _channel.invokeMethod('toggleFavorite', {'id': id});
    } catch (e) {
      debugPrint('NATIVE TOGGLE_FAV ERROR: $e');
    }
  }

  // ── Channels ─────────────────────────────────────────────────
  Future<List<ChannelModel>> getChannels(
    String category, {
    int limit  = 30,
    int offset = 0,
  }) async {
    try {
      final favs = (await PrefsHelper.loadFavorites()).toList();
      final List<dynamic>? raw = await _channel.invokeMethod('getChannels', {
        'category':    category,
        'limit':       limit,
        'offset':      offset,
        'favoriteIds': favs,
      });
      return _parseChannels(raw);
    } catch (e) {
      debugPrint('NATIVE GET_CHANNELS ERROR: $e');
      return [];
    }
  }

  Future<int> getChannelCount(String category) async {
    try {
      final favs = (await PrefsHelper.loadFavorites()).toList();
      final int? count = await _channel.invokeMethod('getChannelCount', {
        'category':    category,
        'favoriteIds': favs,
      });
      return count ?? 0;
    } catch (e) {
      debugPrint('NATIVE GET_CHANNEL_COUNT ERROR: $e');
      return 0;
    }
  }

  // ── Search ───────────────────────────────────────────────────
  Future<List<ChannelModel>> searchChannels(
    String query, {
    int limit  = 30,
    int offset = 0,
  }) async {
    try {
      final List<dynamic>? raw =
          await _channel.invokeMethod('searchChannels', {
        'query':  query,
        'limit':  limit,
        'offset': offset,
      });
      return _parseChannels(raw);
    } catch (e) {
      debugPrint('NATIVE SEARCH_CHANNELS ERROR: $e');
      return [];
    }
  }



  // ── Helpers ──────────────────────────────────────────────────
  List<ChannelModel> _parseChannels(List<dynamic>? raw) {
    if (raw == null) return [];
    return raw.map((item) {
      final map = item as Map<dynamic, dynamic>;
      return ChannelModel(
        name:         map['name']        as String? ?? '',
        logoUrl:      map['logoUrl']     as String? ?? '',
        category:     map['category']    as String? ?? '',
        epgChannelId: map['epgChannelId'] as String? ?? '',
        isAdult:      map['isAdult']     as bool?   ?? false,
        streamId:     map['streamId']    as String? ?? '',
        serverUrl:    map['serverUrl']   as String? ?? '',
        username:     map['username']    as String? ?? '',
      );
    }).toList();
  }
}
