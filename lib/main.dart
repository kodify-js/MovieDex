/**
 * MovieDex - Open Source Movie & TV Show Streaming Application
 * https://github.com/kodify-js/MovieDex
 * 
 * Copyright (c) 2024 MovieDex Contributors
 * Licensed under MIT License
 * 
 * Main application entry point that handles:
 * - Core service initialization
 * - Local database setup
 * - Authentication configuration
 * - Theme and UI management
 * - Navigation structure
 */
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:fvp/fvp.dart' as fvp;
import 'package:moviedex/utils/app_icons.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/models/cache_model.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/models/download_state_model.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/home_page.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/pages/splash_screen.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/background_download_service.dart';
import 'package:moviedex/services/cache_service.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/services/m3u8_downloader_service.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/update_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:provider/provider.dart';

export 'package:moviedex/pages/home_page.dart' show HomePage;

/// Initialize core application services in required order.
///
/// Every step is isolated and time-limited: a corrupted box or a slow
/// network call can no longer prevent the app from starting.
Future<void> initializeServices() async {
  await _step('settings', () async {
    await HiveHelper.openBox('settings');
    await SettingsService.instance.init();
  });
  await _step('content store', () => HiveHelper.openBox(ContentStore.boxName));
  await _step('update service', () => UpdateService.instance.initialize());
  await _step('list service', () => ListService.instance.init());
  await _step('watch history', () => WatchHistoryService.instance.init());
  await _step('cache', () => CacheService().init());
  await _step('downloads', () => DownloadsManager.instance.init());
  await _step('download jobs',
      () => M3U8DownloaderService().restorePendingJobs());
  // Only configures the keep-alive service; it is started when a download
  // begins and is never started on boot.
  await _step(
      'background service', () => BackgroundDownloadService.instance.init());
}

Future<void> _step(String name, Future<void> Function() action) async {
  try {
    await action().timeout(const Duration(seconds: 10));
  } catch (e, stack) {
    debugPrint('Service "$name" failed to initialize: $e');
    if (kDebugMode) debugPrint('$stack');
  }
}

void _registerHiveAdapters() {
  void register<T>(TypeAdapter<T> adapter) {
    try {
      if (!Hive.isAdapterRegistered(adapter.typeId)) {
        Hive.registerAdapter<T>(adapter);
      }
    } catch (e) {
      debugPrint('Error registering Hive adapter ${adapter.typeId}: $e');
    }
  }

  register(CacheModelAdapter());
  register(ContentclassAdapter());
  register(SeasonAdapter());
  register(ListItemAdapter());
  register(DownloadItemAdapter());
  register(DownloadStateAdapter());
}

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    // video_player has no Linux backend of its own. Other platforms keep
    // their existing implementation.
    if (!kIsWeb) {
      fvp.registerWith(options: {
        'platforms': ['linux'],
      });
    }

    // Never let an uncaught error take the whole app down.
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      debugPrint('Uncaught platform error: $error\n$stack');
      return true;
    };
    if (kReleaseMode) {
      ErrorWidget.builder = (details) => const Material(
            color: Colors.transparent,
            child: Center(
              child: Icon(AppIcons.brokenImage, color: Colors.white38),
            ),
          );
    }

    await Hive.initFlutter();
    _registerHiveAdapters();
    await initializeServices();
    await applyOrientationPolicy();

    runApp(const MyApp());
  }, (error, stack) {
    debugPrint('Uncaught zone error: $error\n$stack');
  });
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(WatchHistoryService.instance.syncContinueWatching());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(WatchHistoryService.instance.syncContinueWatching());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Add a global navigator key
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider.value(value: DownloadsProvider.instance),
        ChangeNotifierProvider.value(value: DownloadsManager.instance),
        ChangeNotifierProvider.value(value: SettingsService.instance),
      ],
      child: Consumer2<ThemeProvider, SettingsService>(
        builder: (context, themeProvider, settings, child) => MaterialApp(
          title: 'MovieDex',
          debugShowCheckedModeBanner: false,
          theme: themeProvider.getTheme(context,
              glass: settings.glassStrength),
          themeAnimationDuration: settings.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 250),
          builder: (context, child) {
            final media = MediaQuery.of(context);
            final scale = settings.textScale;
            return MediaQuery(
              data: media.copyWith(
                textScaler: TextScaler.linear(
                    (media.textScaler.scale(1.0) * scale).clamp(0.8, 1.6)),
                disableAnimations:
                    media.disableAnimations || settings.reduceMotion,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          navigatorKey: navigatorKey,
          initialRoute: '/',
          routes: {
            '/': (context) => const SplashScreen(),
          },
          onGenerateRoute: (routeSettings) {
            final settings = routeSettings;
            if (settings.name == '/home') {
              return MaterialPageRoute(
                builder: (context) => const HomePage(),
              );
            }

            if (settings.name?.contains('/movie') ?? false) {
              try {
                final parts = settings.name!.split('/');
                if (parts.length >= 4) {
                  final title = parts[2].replaceAll("-", " ");
                  final id = int.parse(parts[3]);
                  return MaterialPageRoute(
                    builder: (context) => Infopage(
                      id: id,
                      type: 'movie',
                      title: title,
                    ),
                  );
                }
              } catch (e) {
                debugPrint('Error parsing movie route: $e');
              }
            }

            if (settings.name?.contains('/tv') ?? false) {
              try {
                final parts = settings.name!.split('/');
                if (parts.length >= 4) {
                  final title = parts[2].replaceAll("-", " ");
                  final id = int.parse(parts[3]);
                  return MaterialPageRoute(
                    builder: (context) => Infopage(
                      id: id,
                      type: 'tv',
                      title: title,
                    ),
                  );
                }
              } catch (e) {
                debugPrint('Error parsing TV route: $e');
              }
            }

            // Default fallback
            return MaterialPageRoute(
              builder: (context) => const HomePage(),
            );
          },
          onUnknownRoute: (routeSettings) {
            final settings = routeSettings;
            // Handle deep links that come through as unknown routes
            final routeName = settings.name;

            if (routeName?.contains('/movie') ?? false) {
              try {
                final parts = routeName!.split('/');
                if (parts.length >= 4) {
                  final title = parts[2].replaceAll("-", " ");
                  final id = int.parse(parts[3]);
                  return MaterialPageRoute(
                    builder: (context) => DeepLinkHandler(
                      child: Infopage(
                        id: id,
                        type: 'movie',
                        title: title,
                      ),
                    ),
                  );
                }
              } catch (e) {
                debugPrint('Error parsing movie deep link: $e');
              }
            }

            if (routeName?.contains('/tv') ?? false) {
              try {
                final parts = routeName!.split('/');
                if (parts.length >= 4) {
                  final title = parts[2].replaceAll("-", " ");
                  final id = int.parse(parts[3]);
                  return MaterialPageRoute(
                    builder: (context) => DeepLinkHandler(
                      child: Infopage(
                        id: id,
                        type: 'tv',
                        title: title,
                      ),
                    ),
                  );
                }
              } catch (e) {
                debugPrint('Error parsing TV deep link: $e');
              }
            }

            return MaterialPageRoute(
              builder: (context) => const HomePage(),
            );
          },
        ),
      ),
    );
  }
}

// Handler for deep links that shows splash first
class DeepLinkHandler extends StatefulWidget {
  final Widget child;

  const DeepLinkHandler({super.key, required this.child});

  @override
  State<DeepLinkHandler> createState() => _DeepLinkHandlerState();
}

class _DeepLinkHandlerState extends State<DeepLinkHandler> {
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _handleSplash();
  }

  void _handleSplash() async {
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      setState(() {
        _showSplash = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return const SplashScreen();
    }
    return widget.child;
  }
}
