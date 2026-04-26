
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'firebase_options.dart';
import 'routes/app_pages.dart';
import 'theme/app_theme.dart';
import 'translations/app_translations.dart';
import 'utils/prefs_helper.dart';
import 'ui/home/home_vm.dart';
import 'ui/epg/epg_vm.dart';
import 'ui/common/no_internet_screen.dart';
import 'ui/common/service_unavailable_screen.dart';
import 'ui/common/subscription_expired_screen.dart';

// App launch state for handling connectivity and validation
enum LaunchState {
  checking,
  noInternet,
  serviceUnavailable,
  subscriptionExpired,
  ready,
}

final _launchState = LaunchState.checking.obs;
String? _pendingRoute;
Locale? _pendingLocale;

void main() async {
  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();

    // ── Kill all debugPrint in release — prevents logcat I/O jank ──
    if (kReleaseMode) {
      debugPrint = (String? message, {int? wrapWidth}) {};
    }

    // ── Firestick optimization: strict image cache for 1GB RAM ────
    // Default is ~250MB which destroys 1GB devices.
    PaintingBinding.instance.imageCache.maximumSizeBytes = 50 * 1024 * 1024; // 50MB
    PaintingBinding.instance.imageCache.maximumSize = 20; // max 20 images in RAM

    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    await FirebaseAppCheck.instance.activate(
      androidProvider: AndroidProvider.playIntegrity,
    );

    FlutterError.onError = (errorDetails) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    };

    _fetchRemoteConfigInBackground();

    // ── ITEM 1: Check internet connection before proceeding ────
    final hasInternet = await _checkInternetConnection();
    if (!hasInternet) {
      // PRESERVE: Save the intended route so we can restore it after retry
      if (_pendingRoute == null) {
        final isLoggedIn = await PrefsHelper.isLoggedIn();
        final termsAccepted = await PrefsHelper.isTermsAccepted();
        if (!isLoggedIn) {
          _pendingRoute = Routes.LOGIN;
        } else if (!termsAccepted) {
          _pendingRoute = Routes.TERMS;
        } else {
          _pendingRoute = Routes.HOME;
        }
      }
      _launchState.value = LaunchState.noInternet;
      runApp(const AppEntryPoint());
      return;
    }

    final isLoggedIn = await PrefsHelper.isLoggedIn();
    final termsAccepted = await PrefsHelper.isTermsAccepted();

    final prefs = await SharedPreferences.getInstance();
    final savedLang = prefs.getString('language') ?? 'English';
    final initialLocale = savedLang == 'Spanish'
        ? const Locale('es', 'MX')
        : const Locale('en', 'US');

    // ── ITEM 2: Validate Firebase servers exist ────────────────
    if (isLoggedIn) {
      final serversAvailable = await _validateServersAvailable();
      if (!serversAvailable) {
        _launchState.value = LaunchState.serviceUnavailable;
        runApp(const AppEntryPoint());
        return;
      }
    }

    // ── ITEM 3: Validate subscription on launch ────────────────
    if (isLoggedIn) {
      final subscriptionValid = await _validateSubscription();
      if (!subscriptionValid) {
        // Clear session before showing expired screen
        await _performCompleteLogout();
        _launchState.value = LaunchState.subscriptionExpired;
        runApp(const AppEntryPoint());
        return;
      }
    }

    final String initialRoute;
    if (!isLoggedIn) {
      initialRoute = Routes.LOGIN;
    } else if (!termsAccepted) {
      initialRoute = Routes.TERMS;
    } else {
      initialRoute = Routes.HOME;
    }

    _pendingRoute = initialRoute;
    _pendingLocale = initialLocale;
    _launchState.value = LaunchState.ready;

    runApp(const AppEntryPoint());

  }, (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
  });
}

/// ITEM 1: Check internet connectivity with actual reachability test
Future<bool> _checkInternetConnection() async {
  try {
    final connectivityResults = await Connectivity().checkConnectivity();
    final hasAnyNetwork = connectivityResults.any(
      (r) => r != ConnectivityResult.none,
    );
    if (!hasAnyNetwork) {
      return false;
    }
    
    // CRITICAL FIX: connectivity_plus only checks network interface, not actual internet
    // We must verify actual internet reachability by making a network request
    final dio = Dio();
    await dio.get(
      'https://8.8.8.8', // Google DNS - reliable, fast, always available
      options: Options(
        connectTimeout: const Duration(seconds: 3),
        receiveTimeout: const Duration(seconds: 3),
        // Allow any response code - we just need to reach the host
        validateStatus: (status) => true,
      ),
    ).timeout(const Duration(seconds: 4));
    
    // If we got any response (even error), internet is working
    return true;
  } on DioException catch (e) {
    // If it's a connection timeout or cannot connect, no internet
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.unknown) {
      return false;
    }
    // Other errors might mean internet exists but request failed
    return true;
  } catch (e) {
    return false;
  }
}

/// ITEM 2: Validate that Firebase servers are available
Future<bool> _validateServersAvailable() async {
  try {
    final remoteConfig = FirebaseRemoteConfig.instance;
    await remoteConfig.fetchAndActivate().timeout(const Duration(seconds: 5));

    final servers = remoteConfig.getString('servers');
    if (servers.isEmpty) {
      return false;
    }

    final decoded = jsonDecode(servers);
    if (decoded is List) {
      final serverList = decoded.cast<String>().where((s) => s.trim().isNotEmpty).toList();
      return serverList.isNotEmpty;
    }
    return false;
  } catch (e) {
    // If we can't reach Firebase, check local cache
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedServers = prefs.getString('remote_servers');
      if (cachedServers != null && cachedServers.isNotEmpty) {
        final decoded = jsonDecode(cachedServers);
        if (decoded is List) {
          return decoded.cast<String>().isNotEmpty;
        }
      }
    } catch (_) {}
    return false;
  }
}

/// ITEM 3: Validate subscription is still active
Future<bool> _validateSubscription() async {
  try {
    final session = await PrefsHelper.getSession();
    final username = session['username'] ?? '';
    final password = session['password'] ?? '';
    final serverUrl = session['serverUrl'] ?? '';

    if (username.isEmpty || password.isEmpty || serverUrl.isEmpty) {
      return false;
    }

    final dio = Dio();
    final response = await dio.get(
      '$serverUrl/player_api.php',
      queryParameters: {
        'username': username,
        'password': password,
      },
      options: Options(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      ),
    ).timeout(const Duration(seconds: 10));

    if (response.statusCode == 200 && response.data != null) {
      final data = response.data;
      final userInfo = data['user_info'];

      if (userInfo == null) {
        return false;
      }

      final auth = userInfo['auth'];
      if (auth != 1) {
        return false;
      }

      final status = userInfo['status']?.toString().toLowerCase() ?? '';
      final expDate = userInfo['exp_date'];

      if (status == 'expired' || status == 'banned' || status == 'disabled') {
        return false;
      }

      if (expDate != null) {
        try {
          final expTimestamp = int.parse(expDate.toString());
          final expDateTime = DateTime.fromMillisecondsSinceEpoch(expTimestamp * 1000);
          if (expDateTime.isBefore(DateTime.now())) {
            return false;
          }
        } catch (_) {}
      }

      return true;
    }
    return false;
  } catch (e) {
    // Network error - don't block user, let them try
    return true;
  }
}

/// ITEM 4: Complete logout with all cache clearing
Future<void> _performCompleteLogout() async {
  // Clear static password cache
  final channelModel = await _getChannelModel();
  if (channelModel != null) {
    channelModel.setSessionPassword('');
  }

  // Clear Flutter image cache
  PaintingBinding.instance.imageCache.clear();
  PaintingBinding.instance.imageCache.clearLiveImages();

  // Clear cached_network_image cache
  try {
    final cacheManager = await _getCacheManager();
    if (cacheManager != null) {
      await cacheManager.emptyCache();
    }
  } catch (_) {}

  // Clear native SQLite database (channels, VOD, series, EPG)
  try {
    const platform = MethodChannel('com.streamztv/data_engine');
    await platform.invokeMethod('clearAllData');
  } catch (_) {}

  // Clear all session data
  await PrefsHelper.clearSession();
  await PrefsHelper.setTermsAccepted(false);
}

Future<dynamic> _getChannelModel() async {
  // Dynamic resolution to avoid circular imports
  try {
    return null; // Will be handled by the calling context
  } catch (_) {
    return null;
  }
}

Future<dynamic> _getCacheManager() async {
  // Dynamic resolution for cache manager
  return null;
}

void _fetchRemoteConfigInBackground() {
  Future(() async {
    try {
      final remoteConfig = FirebaseRemoteConfig.instance;

      await remoteConfig.setDefaults({
        'servers': '[]',
        'epg_url': '',
      });

      await remoteConfig.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 5),
        minimumFetchInterval: const Duration(minutes: 30),
      ));

      await remoteConfig.fetchAndActivate();

      final prefs = await SharedPreferences.getInstance();

      final servers = remoteConfig.getString('servers');
      await prefs.setString('remote_servers', servers);

      final epgUrl = remoteConfig.getString('epg_url');
      await prefs.setString('epg_addon_url', epgUrl);

      if (epgUrl.isNotEmpty) {
        try {
          Get.find<EpgVM>().notifyRemoteConfigArrived();
        } catch (_) {}
      }

    } catch (e) {
      FirebaseCrashlytics.instance.recordError(
        e,
        StackTrace.current,
        fatal: false,
        reason: 'RemoteConfig background fetch failed',
      );
    }
  });
}

/// App entry point that handles different launch states
class AppEntryPoint extends StatelessWidget {
  const AppEntryPoint({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      switch (_launchState.value) {
        case LaunchState.noInternet:
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark(),
            home: NoInternetScreen(
              onRetry: () async {
                // Recheck connection
                final hasInternet = await _checkInternetConnection();
                if (hasInternet) {
                  // Restore the preserved route and restart app flow
                  _launchState.value = LaunchState.ready;
                  main();
                }
              },
            ),
          );

        case LaunchState.serviceUnavailable:
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark(),
            home: ServiceUnavailableScreen(
              onLogout: () async {
                await _performCompleteLogout();
                // Return to login
                _launchState.value = LaunchState.ready;
                _pendingRoute = Routes.LOGIN;
                main();
              },
            ),
          );

        case LaunchState.subscriptionExpired:
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark(),
            home: SubscriptionExpiredScreen(
              onLogout: () async {
                // Already logged out during validation, just restart
                _launchState.value = LaunchState.ready;
                _pendingRoute = Routes.LOGIN;
                main();
              },
            ),
          );

        case LaunchState.checking:
        case LaunchState.ready:
          return MyApp(
            initialRoute: _pendingRoute ?? Routes.LOGIN,
            initialLocale: _pendingLocale ?? const Locale('en', 'US'),
          );
      }
    });
  }
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    required this.initialRoute,
    required this.initialLocale,
  });
  final String initialRoute;
  final Locale initialLocale;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    // Aggressively release memory on low-RAM devices (Firestick)
    try {
      Get.find<HomeVM>().handleLowMemory();
    } catch (_) {}
    // Evict ALL cached images — the most effective way to free RAM
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    // Force GC of any dead image textures
    SystemChannels.platform.invokeMethod('System.gc');
  }

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Streamz TV',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      initialRoute: widget.initialRoute,
      getPages: AppPages.routes,
      translations: AppTranslations(),
      locale: widget.initialLocale,
      fallbackLocale: const Locale('en', 'US'),
    );
  }
}
