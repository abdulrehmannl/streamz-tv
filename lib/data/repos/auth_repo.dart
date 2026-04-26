import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/user_model.dart';

// ── Login result ──────────────────────────────────────────────
enum LoginResult {
  success,
  invalidCredentials,
  subscriptionExpired,
  notActivated,
  noInternet,
}

class AuthLoginResponse {
  final LoginResult result;
  final UserModel?  user;
  const AuthLoginResponse({required this.result, this.user});
}

class AuthRepo {
  Dio? _dio;
  Dio get dio {
    _dio ??= Dio();
    return _dio!;
  }

  // ── Read server list — fetch fresh from Firebase first ───────
  Future<List<String>> _getServers() async {
    try {
      final remoteConfig = FirebaseRemoteConfig.instance;
      await remoteConfig.fetchAndActivate()
          .timeout(const Duration(seconds: 5));

      final prefs   = await SharedPreferences.getInstance();
      final servers = remoteConfig.getString('servers');
      await prefs.setString('remote_servers', servers);

      // FIX: Also save epg_addon_url here so EPG polling finds it
      // immediately after login without waiting for the background
      // Remote Config fetch in main.dart to run again.
      // main.dart only runs _fetchRemoteConfigInBackground() once at
      // app startup — on logout+login it does not run again, so
      // epg_addon_url would be missing from SharedPrefs until next
      // app restart. Saving it here guarantees it is always fresh.
      final epgUrl = remoteConfig.getString('epg_url');
      if (epgUrl.isNotEmpty) {
        await prefs.setString('epg_addon_url', epgUrl);
      }

      debugPrint('AuthRepo: Firebase refreshed');
    } catch (e) {
      debugPrint('AuthRepo: Firebase fetch failed — using cache: $e');
    }

    try {
      final remoteConfig = FirebaseRemoteConfig.instance;
      final raw          = remoteConfig.getString('servers');
      if (raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final servers = decoded.cast<String>()
              .where((s) => s.trim().isNotEmpty)
              .toList();
          if (servers.isNotEmpty) {
            debugPrint('AuthRepo: ${servers.length} servers from RemoteConfig');
            return servers;
          }
        }
      }
    } catch (e) {
      debugPrint('AuthRepo: RemoteConfig read failed — $e');
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw   = prefs.getString('remote_servers');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final servers = decoded.cast<String>()
              .where((s) => s.trim().isNotEmpty)
              .toList();
          if (servers.isNotEmpty) {
            debugPrint('AuthRepo: ${servers.length} servers from SharedPrefs');
            return servers;
          }
        }
      }
    } catch (e) {
      debugPrint('AuthRepo: SharedPrefs read failed — $e');
    }

    debugPrint('AuthRepo: no servers available');
    return [];
  }

  Future<AuthLoginResponse> login(String username, String password) async {
    if (kIsWeb) {
      return const AuthLoginResponse(result: LoginResult.invalidCredentials);
    }

    final servers = await _getServers();

    if (servers.isEmpty) {
      debugPrint('AuthRepo: server list empty — not activated');
      return const AuthLoginResponse(result: LoginResult.notActivated);
    }

    debugPrint('AuthRepo: trying ${servers.length} servers');

    bool anyServerReached = false;

    for (final server in servers) {
      try {
        debugPrint('AuthRepo: trying $server');

        final response = await dio.get(
          '$server/player_api.php',
          queryParameters: {
            'username': username,
            'password': password,
          },
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200 && response.data != null) {
          anyServerReached = true;

          final data     = response.data;
          final userInfo = data['user_info'];

          if (userInfo == null) {
            debugPrint('AuthRepo: no user_info from $server — trying next');
            continue;
          }

          final auth = userInfo['auth'];

          if (auth != 1) {
            debugPrint('AuthRepo: invalid credentials confirmed by $server');
            return const AuthLoginResponse(
                result: LoginResult.invalidCredentials);
          }

          final status  = userInfo['status']?.toString().toLowerCase() ?? '';
          final expDate = userInfo['exp_date'];

          if (status == 'expired' || status == 'banned' || status == 'disabled') {
            debugPrint('AuthRepo: subscription $status on $server');
            return const AuthLoginResponse(
                result: LoginResult.subscriptionExpired);
          }

          if (expDate != null) {
            try {
              final expTimestamp = int.parse(expDate.toString());
              final expDateTime  = DateTime.fromMillisecondsSinceEpoch(
                  expTimestamp * 1000);
              if (expDateTime.isBefore(DateTime.now())) {
                debugPrint('AuthRepo: subscription expired at $expDateTime');
                return const AuthLoginResponse(
                    result: LoginResult.subscriptionExpired);
              }
            } catch (_) {}
          }

          debugPrint('AuthRepo: success on $server');
          return AuthLoginResponse(
            result: LoginResult.success,
            user:   UserModel.fromJson(data, server),
          );

        } else {
          debugPrint('AuthRepo: bad status ${response.statusCode} from $server — trying next');
          anyServerReached = true;
          continue;
        }

      } on SocketException {
        debugPrint('AuthRepo: no internet reaching $server');
        continue;
      } on DioException catch (e) {
        if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout    ||
            e.type == DioExceptionType.connectionError) {
          debugPrint('AuthRepo: timeout/connection error on $server — trying next');
          continue;
        }
        anyServerReached = true;
        debugPrint('AuthRepo: Dio error on $server — $e');
        continue;
      } catch (e) {
        debugPrint('AuthRepo: $server failed — $e');
        continue;
      }
    }

    if (!anyServerReached) {
      debugPrint('AuthRepo: all servers unreachable — no internet');
      return const AuthLoginResponse(result: LoginResult.noInternet);
    }

    return const AuthLoginResponse(result: LoginResult.invalidCredentials);
  }
}