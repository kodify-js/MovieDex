// MovieDex - Background keep-alive for downloads (Android)
//
// The actual downloading happens in the main isolate
// (see M3U8DownloaderService). This foreground service only keeps the app
// process alive while downloads are running so Android doesn't kill it when
// the user leaves the app.
//
// IMPORTANT: the service must never start on boot. flutter_background_service
// defaults to `autoStartOnBoot: true`; on Android 14+ starting a `dataSync`
// foreground service from BOOT_COMPLETED throws
// ForegroundServiceStartNotAllowedException, which crashed MovieDex every time
// the phone restarted.
//
// Part of MovieDex - MIT Licensed

import 'dart:async';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class BackgroundDownloadService {
  static final BackgroundDownloadService _instance =
      BackgroundDownloadService._internal();
  static BackgroundDownloadService get instance => _instance;

  static const int notificationId = 888;
  static const String channelId = 'downloads';
  static const String channelName = 'Downloads';

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  FlutterBackgroundService? _service;
  bool _isInitialized = false;
  Future<void>? _initFuture;

  BackgroundDownloadService._internal();

  bool get _supported => !kIsWeb && Platform.isAndroid;

  Future<void> init() {
    if (_isInitialized || !_supported) return Future.value();
    return _initFuture ??= _init().whenComplete(() => _initFuture = null);
  }

  Future<void> _init() async {
    try {
      final androidPlugin = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: 'Shows download progress',
          importance: Importance.low,
          enableVibration: false,
          playSound: false,
        ),
      );

      _service = FlutterBackgroundService();
      await _service!.configure(
        androidConfiguration: AndroidConfiguration(
          onStart: onStart,
          autoStart: false,
          // Never start on boot – see the comment at the top of this file.
          autoStartOnBoot: false,
          isForegroundMode: true,
          notificationChannelId: channelId,
          initialNotificationTitle: 'MovieDex',
          initialNotificationContent: 'Preparing downloads…',
          foregroundServiceNotificationId: notificationId,
          foregroundServiceTypes: [AndroidForegroundType.dataSync],
        ),
        iosConfiguration: IosConfiguration(
          autoStart: false,
          onForeground: onStart,
          onBackground: onIosBackground,
        ),
      );
      _isInitialized = true;
    } catch (e) {
      debugPrint('Background service init error: $e');
      _isInitialized = false;
    }
  }

  /// Starts the keep-alive service. Never throws.
  Future<bool> start() async {
    if (!_supported) return false;
    try {
      await init();
      if (!_isInitialized || _service == null) return false;
      if (await _service!.isRunning()) return true;
      return await _service!.startService();
    } catch (e) {
      // e.g. ForegroundServiceStartNotAllowedException when the app is in
      // the background – downloads still continue while the app is alive.
      debugPrint('Could not start background service: $e');
      return false;
    }
  }

  /// Stops the keep-alive service. Never throws.
  Future<void> stop() async {
    if (!_supported || _service == null) return;
    try {
      if (await _service!.isRunning()) {
        _service!.invoke('stopService');
      }
    } catch (e) {
      debugPrint('Could not stop background service: $e');
    }
  }

  /// Tells the service the app is still alive (see the watchdog in onStart).
  void ping() {
    try {
      _service?.invoke('ping');
    } catch (_) {}
  }

  Future<bool> isRunning() async {
    if (!_supported || _service == null) return false;
    try {
      return await _service!.isRunning();
    } catch (_) {
      return false;
    }
  }
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  return true;
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  // Runs in a separate background isolate. Keep it minimal: no Hive, no
  // plugins that need an Activity.
  DartPluginRegistrant.ensureInitialized();

  if (service is AndroidServiceInstance) {
    try {
      await service.setAsForegroundService();
    } catch (e) {
      debugPrint('setAsForegroundService failed: $e');
      await service.stopSelf();
      return;
    }
  }

  service.on('stopService').listen((_) async {
    await service.stopSelf();
  });

  // Safety net: never keep the service alive forever if the app process
  // forgot to stop it (e.g. it crashed). The main isolate pings every 30s.
  var lastPing = DateTime.now();
  service.on('ping').listen((_) => lastPing = DateTime.now());
  Timer.periodic(const Duration(minutes: 1), (timer) async {
    if (DateTime.now().difference(lastPing) > const Duration(minutes: 3)) {
      timer.cancel();
      await service.stopSelf();
    }
  });
}
