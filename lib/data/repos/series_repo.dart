import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../../models/series_model.dart';
import '../../utils/prefs_helper.dart';
import 'package:dio/dio.dart';

class SeriesRepo {
  static const _ch = MethodChannel('com.streamztv/data_engine');

  Dio? _dio;
  Dio get dio {
    _dio ??= Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 120),
      sendTimeout:    const Duration(seconds: 30),
    ));
    return _dio!;
  }

  Future<bool> isCacheValid() async {
    try {
      return await _ch.invokeMethod<bool>('isSeriesCacheValid') ?? false;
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
    EpisodeModel.setSessionPassword(password);
    await _ch.invokeMethod('syncSeries', {
      'serverUrl': serverUrl,
      'username':  username,
      'password':  password,
    });
  }

  Future<List<String>> getCategories() async {
    try {
      final res = await _ch.invokeMethod<List>('getSeriesCategories');
      return res?.cast<String>() ?? [];
    } catch (_) {
      return [];
    }
  }

  Future<List<String>> getFavorites() async {
    try {
      final res = await _ch.invokeMethod<List>('getSeriesFavorites');
      return res?.cast<String>() ?? [];
    } catch (_) {
      return [];
    }
  }

  Future<bool> toggleFavorite(String id) async {
    try {
      return await _ch.invokeMethod<bool>('toggleSeriesFavorite', {'id': id}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<SeriesModel>> getPage(String category, int page, int pageSize) async {
    final session  = await PrefsHelper.getSession();
    final password = session['password'] ?? '';
    EpisodeModel.setSessionPassword(password);
    try {
      final res = await _ch.invokeMethod<List>('getSeriesPage', {
        'category':    category,
        'limit':       pageSize,
        'offset':      page * pageSize,
      });
      if (res == null) return [];
      return res.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return SeriesModel.fromNative(m);
      }).toList();
    } catch (e, st) {
      debugPrint('SeriesRepo getPage ERROR: $e\n$st');
      return [];
    }
  }

  Future<int> getCount(String category) async {
    try {
      return await _ch.invokeMethod<int>('getSeriesCount', {
        'category':    category,
      }) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<List<SeriesModel>> search(String query, int page, int pageSize) async {
    try {
      final res = await _ch.invokeMethod<List>('searchSeries', {
        'query':  query,
        'limit':  pageSize,
        'offset': page * pageSize,
      });
      if (res == null) return [];
      return res.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return SeriesModel.fromNative(m);
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Episodes still fetched from server (per-series, not bulk-stored)
  Future<Map<int, List<EpisodeModel>>> getEpisodes(String seriesId) async {
    final session   = await PrefsHelper.getSession();
    final serverUrl = session['serverUrl'] ?? '';
    final username  = session['username']  ?? '';
    final password  = session['password']  ?? '';
    if (serverUrl.isEmpty) return {};
    EpisodeModel.setSessionPassword(password);

    try {
      final response = await dio.get(
        '$serverUrl/player_api.php',
        queryParameters: {
          'username':  username,
          'password':  password,
          'action':    'get_series_info',
          'series_id': seriesId,
        },
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200 && response.data != null) {
        final data     = response.data as Map<String, dynamic>;
        final episodes = data['episodes'] as Map<String, dynamic>? ?? {};

        final result = <int, List<EpisodeModel>>{};
        episodes.forEach((seasonStr, episodeList) {
          final season = int.tryParse(seasonStr) ?? 0;
          if (episodeList is List) {
            result[season] = episodeList
                .map((e) => EpisodeModel.fromJson(
                      e as Map<String, dynamic>,
                      serverUrl: serverUrl,
                      username:  username,
                      season:    season,
                    ))
                .toList()
              ..sort((a, b) => a.episodeNum.compareTo(b.episodeNum));
          }
        });
        return Map.fromEntries(
            result.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
      }
    } catch (_) {}
    return {};
  }
}
