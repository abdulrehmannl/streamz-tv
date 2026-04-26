import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../../models/vod_model.dart';
import '../../utils/prefs_helper.dart';

class VodRepo {
  static const _ch = MethodChannel('com.streamztv/data_engine');

  Future<bool> isCacheValid() async {
    try {
      return await _ch.invokeMethod<bool>('isVodCacheValid') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> sync() async {
    final session   = await PrefsHelper.getSession();
    final serverUrl = session['serverUrl'] ?? '';
    final username  = session['username']  ?? '';
    final password  = session['password']  ?? '';
    if (serverUrl.isEmpty) return;
    VodModel.setSessionPassword(password);
    await _ch.invokeMethod('syncVod', {
      'serverUrl': serverUrl,
      'username':  username,
      'password':  password,
    });
  }

  Future<List<String>> getCategories() async {
    try {
      final res = await _ch.invokeMethod<List>('getVodCategories');
      return res?.cast<String>() ?? [];
    } catch (_) {
      return [];
    }
  }

  Future<List<String>> getFavorites() async {
    try {
      final res = await _ch.invokeMethod<List>('getVodFavorites');
      return res?.cast<String>() ?? [];
    } catch (_) {
      return [];
    }
  }

  Future<bool> toggleFavorite(String id) async {
    try {
      return await _ch.invokeMethod<bool>('toggleVodFavorite', {'id': id}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<VodModel>> getPage(String category, int page, int pageSize) async {
    final session = await PrefsHelper.getSession();
    final password = session['password'] ?? '';
    VodModel.setSessionPassword(password);
    try {
      final res = await _ch.invokeMethod<List>('getVodPage', {
        'category':    category,
        'limit':       pageSize,
        'offset':      page * pageSize,
      });
      if (res == null) return [];
      return res.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return VodModel.fromNative(m);
      }).toList();
    } catch (e, st) {
      debugPrint('VodRepo getPage ERROR: $e\n$st');
      return [];
    }
  }

  Future<int> getCount(String category) async {
    try {
      return await _ch.invokeMethod<int>('getVodCount', {
        'category':    category,
      }) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<List<VodModel>> search(String query, int page, int pageSize) async {
    final session = await PrefsHelper.getSession();
    final password = session['password'] ?? '';
    VodModel.setSessionPassword(password);
    try {
      final res = await _ch.invokeMethod<List>('searchVod', {
        'query':  query,
        'limit':  pageSize,
        'offset': page * pageSize,
      });
      if (res == null) return [];
      return res.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return VodModel.fromNative(m);
      }).toList();
    } catch (_) {
      return [];
    }
  }
}
