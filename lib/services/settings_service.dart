/**
 * MovieDex Settings Service
 * 
 * Centralized settings management for MovieDex application.
 * Handles user preferences and application configuration:
 * - Incognito mode management
 * - Data sync preferences
 * - Local storage persistence
 * - Settings state broadcasting
 * - Cross-component settings sync
 * 
 * Copyright (c) 2024 MovieDex Contributors
 * Licensed under MIT License
 */

import 'package:hive_flutter/hive_flutter.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:path_provider/path_provider.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:moviedex/widgets/glass.dart' show GlassStrength;

/// Which player is used when the user presses "Play".
enum PlayerMode {
  /// Built-in native video player (extracted HLS/MP4 streams).
  native('native', 'Native player'),

  /// Web/iframe embed player (works when stream extraction fails).
  embed('embed', 'Web (embed) player'),

  /// Ask every time.
  ask('ask', 'Ask every time');

  final String value;
  final String label;
  const PlayerMode(this.value, this.label);

  static PlayerMode fromValue(Object? value) => PlayerMode.values
      .firstWhere((m) => m.value == value, orElse: () => PlayerMode.native);
}

/// Setting keys used across the app. Keep them in one place so the settings
/// page, the player and the downloader always agree.
class SettingKeys {
  SettingKeys._();
  // Playback
  static const playerMode = 'playerMode';
  static const defaultEmbedServer = 'defaultEmbedServer';
  static const embedBlockPopups = 'embedBlockPopups';
  static const defaultQuality = 'defaultQuality';
  static const preferredLanguage = 'preferredLanguage';
  static const autoPlayNext = 'autoPlayNext';
  static const resumePlayback = 'resumePlayback';
  static const seekDuration = 'seekDuration';
  static const defaultPlaybackSpeed = 'defaultPlaybackSpeed';
  static const keepScreenOn = 'keepScreenOn';
  static const subtitlesEnabled = 'subtitlesEnabled';
  static const subtitleFontSize = 'subtitleFontSize';
  static const subtitleBackground = 'subtitleBackground';
  // Downloads
  static const downloadPath = 'downloadPath';
  static const downloadWifiOnly = 'downloadWifiOnly';
  static const downloadQuality = 'downloadQuality';
  static const parallelSegments = 'parallelSegments';
  static const downloadNotifications = 'downloadNotifications';
  // Appearance / general
  static const reduceMotion = 'reduceMotion';
  static const textScale = 'textScale';
  static const lockPortraitOnPhones = 'lockPortraitOnPhones';
  /// Start tab of the old Movies/TV/Downloads/Profile layout (read only).
  static const legacyStartupTab = 'startupTab';
  static const startupTab = 'startupTabV2';
  static const glassStrength = 'glassStrength';
  static const animeMode = 'animeMode';
  static const showUpdateDialog = 'showUpdateDialog';
  // Advanced / cache
  static const customEmbedTemplate = 'customEmbedTemplate';
  static const useCustomProxy = 'useCustomProxy';
  static const proxyUrl = 'proxyUrl';
  static const cacheValidity = 'cacheValidity';

  /// Theme keys owned by ThemeProvider (stored in the same box).
  static const themeKeys = ['amoledMode', 'accentColor', 'fontFamily'];

  /// Every user preference that "Reset all settings" restores. Watch
  /// history, lists, privacy state and server choices are not included.
  static const resettable = [
    playerMode,
    defaultEmbedServer,
    customEmbedTemplate,
    embedBlockPopups,
    defaultQuality,
    preferredLanguage,
    autoPlayNext,
    resumePlayback,
    seekDuration,
    defaultPlaybackSpeed,
    keepScreenOn,
    subtitlesEnabled,
    subtitleFontSize,
    subtitleBackground,
    downloadPath,
    downloadWifiOnly,
    downloadQuality,
    parallelSegments,
    downloadNotifications,
    reduceMotion,
    textScale,
    lockPortraitOnPhones,
    legacyStartupTab,
    startupTab,
    glassStrength,
    animeMode,
    showUpdateDialog,
    useCustomProxy,
    proxyUrl,
    cacheValidity,
    ...themeKeys,
  ];
}

/// Manages application-wide settings and preferences
class SettingsService extends ChangeNotifier {
  static SettingsService? _instance;
  late Box _settingsBox;
  bool _isInitialized = false;
  static const String _downloadPathKey = 'downloadPath';

  /// Broadcasts incognito mode state changes
  final _incognitoController = StreamController<bool>.broadcast();

  /// Stream of incognito mode state changes
  Stream<bool> get incognitoStream => _incognitoController.stream;

  /// Broadcasts settings changes
  final _settingsController = StreamController<void>.broadcast();

  /// Stream of settings changes
  Stream<void> get settingsStream => _settingsController.stream;

  /// Singleton instance accessor
  static SettingsService get instance {
    _instance ??= SettingsService._();
    return _instance!;
  }

  SettingsService._();

  /// Initialize settings storage and broadcast initial state
  Future<void> init() async {
    if (!_isInitialized) {
      _settingsBox = await HiveHelper.openBox('settings');
      _isInitialized = true;
      _incognitoController.add(isIncognito);

      // Initialize default values if not set
      if (!_settingsBox.containsKey('showUpdateDialog')) {
        await _settingsBox.put('showUpdateDialog', false);
      }

      // Set default download path if not already set
      if (!_settingsBox.containsKey(_downloadPathKey)) {
        final defaultPath = await _getDefaultDownloadPath();
        await _settingsBox.put(_downloadPathKey, defaultPath);
      }
    }
  }

  /// Get default download path based on platform
  Future<String> _getDefaultDownloadPath() async {
    try {
      if (Platform.isAndroid) {
        // Public Download folder. On Android 11+ apps may create their own
        // files here without any storage permission. The downloader probes
        // the folder and falls back to app storage if it is not writable.
        return '/storage/emulated/0/Download/MovieDex';
      } else if (Platform.isIOS) {
        final directory = await getApplicationDocumentsDirectory();
        return '${directory.path}/Downloads';
      } else if (Platform.isWindows) {
        final directory = await getDownloadsDirectory();
        return '${directory?.path ?? ''}/MovieDex';
      } else if (Platform.isMacOS) {
        final directory = await getDownloadsDirectory();
        return '${directory?.path ?? ''}/MovieDex';
      } else if (Platform.isLinux) {
        final home = Platform.environment['HOME'];
        return '$home/Downloads/MovieDex';
      } else {
        // Fallback for other platforms
        final directory = await getApplicationDocumentsDirectory();
        return '${directory.path}/MovieDex';
      }
    } catch (e) {
      debugPrint('Error getting default download path: $e');
      return (await appStorageDownloadPath()) ?? '/Downloads/MovieDex';
    }
  }

  /// App-private download folder that never needs a permission.
  static Future<String?> appStorageDownloadPath() async {
    try {
      if (Platform.isAndroid) {
        final dir = await getExternalStorageDirectory();
        if (dir != null) return '${dir.path}/Downloads';
      }
      final dir = await getApplicationDocumentsDirectory();
      return '${dir.path}/MovieDex';
    } catch (e) {
      debugPrint('Error getting app storage path: $e');
      return null;
    }
  }

  /// Restores the platform default download location.
  Future<String> resetDownloadPath() async {
    final path = await _getDefaultDownloadPath();
    await setDownloadPath(path);
    return path;
  }

  /// Type-safe read that works even before [init] finished (main() opens
  /// the settings box before runApp).
  T _get<T>(String key, T defaultValue) {
    final box = _isInitialized ? _settingsBox : HiveHelper.settings;
    final value = box?.get(key);
    if (value is T) return value;
    // Hive may hand back ints for doubles that were stored as whole numbers.
    if (defaultValue is double && value is num) return value.toDouble() as T;
    return defaultValue;
  }

  /// Current incognito mode state
  bool get isIncognito => _get('incognitoMode', false);

  /// Current sync enabled state
  bool get isSyncEnabled => _get('syncEnabled', true);

  /// Last sync state before incognito mode
  bool? get lastSyncState {
    final value = _get<Object?>('lastSyncState', null);
    return value is bool ? value : null;
  }

  // ---------------------------------------------------------------------
  // Playback
  // ---------------------------------------------------------------------

  PlayerMode get playerMode =>
      PlayerMode.fromValue(_get<Object?>(SettingKeys.playerMode, null));
  Future<void> setPlayerMode(PlayerMode mode) =>
      saveSetting(SettingKeys.playerMode, mode.value);

  /// Id of the preferred embed server (see EmbedServers), empty = first.
  String get defaultEmbedServer => _get(SettingKeys.defaultEmbedServer, '');

  /// Optional user URL template for the web player (see EmbedServers).
  String get customEmbedTemplate =>
      _get(SettingKeys.customEmbedTemplate, '');

  /// Block pop-ups / redirects inside the web player.
  bool get embedBlockPopups => _get(SettingKeys.embedBlockPopups, true);

  String get defaultQuality => _get(SettingKeys.defaultQuality, 'Auto');
  String get preferredLanguage =>
      _get(SettingKeys.preferredLanguage, 'original');

  /// Resume from the last watched position.
  bool get resumePlayback => _get(SettingKeys.resumePlayback, true);

  /// Seconds skipped by double-tap / arrow keys.
  int get seekDuration => _get(SettingKeys.seekDuration, 10);

  double get defaultPlaybackSpeed =>
      _get(SettingKeys.defaultPlaybackSpeed, 1.0);

  bool get keepScreenOn => _get(SettingKeys.keepScreenOn, true);

  bool get subtitlesEnabled => _get(SettingKeys.subtitlesEnabled, true);
  double get subtitleFontSize => _get(SettingKeys.subtitleFontSize, 18.0);
  bool get subtitleBackground => _get(SettingKeys.subtitleBackground, true);

  // ---------------------------------------------------------------------
  // Downloads
  // ---------------------------------------------------------------------

  /// Only download over Wi-Fi / ethernet.
  bool get downloadWifiOnly => _get(SettingKeys.downloadWifiOnly, false);

  /// 'ask', 'highest' or 'lowest'.
  String get downloadQuality => _get(SettingKeys.downloadQuality, 'ask');

  /// Number of HLS segments fetched in parallel (1-8).
  int get parallelSegments =>
      _get(SettingKeys.parallelSegments, 4).clamp(1, 8);

  bool get downloadNotifications =>
      _get(SettingKeys.downloadNotifications, true);

  // ---------------------------------------------------------------------
  // Appearance / general
  // ---------------------------------------------------------------------

  /// Disable non-essential animations.
  bool get reduceMotion => _get(SettingKeys.reduceMotion, false);

  /// Home, Discover and Search show only anime.
  bool get animeMode => _get(SettingKeys.animeMode, false);

  Future<void> setAnimeMode(bool value) =>
      saveSetting(SettingKeys.animeMode, value);

  /// Extra text scale applied on top of the system setting.
  double get textScale => _get(SettingKeys.textScale, 1.0);

  /// Lock phones (shortest side < 600dp) to portrait outside the player.
  bool get lockPortraitOnPhones =>
      _get(SettingKeys.lockPortraitOnPhones, true);

  /// Tab shown when the app starts
  /// (0 = Home, 1 = Library, 2 = Discover, 3 = Profile). Falls back to the
  /// closest match of a choice made with the old tab layout.
  int get startupTab {
    final saved = _get<Object?>(SettingKeys.startupTab, null);
    if (saved is int) return saved.clamp(0, 3);
    return switch (_get<Object?>(SettingKeys.legacyStartupTab, null)) {
      1 => 2, // TV Shows -> Discover
      2 => 1, // Downloads -> Library
      3 => 3, // Profile
      _ => 0,
    };
  }

  /// How strong the liquid glass effect is.
  GlassStrength get glassStrength =>
      GlassStrength.fromValue(_get<Object?>(SettingKeys.glassStrength, null));

  /// Use the user's proxy for streams (see ProxyService).
  bool get useCustomProxy => _get(SettingKeys.useCustomProxy, false);
  String get proxyUrl => _get(SettingKeys.proxyUrl, '');

  /// How long API responses are cached, in minutes (default 1 day).
  int get cacheValidityMinutes =>
      _get<num>(SettingKeys.cacheValidity, const Duration(days: 1).inMinutes)
          .toInt();

  /// Restores every key in [SettingKeys.resettable] to its default.
  ///
  /// Theme keys are deleted too; callers should also reset the in-memory
  /// ThemeProvider state.
  Future<void> resetToDefaults() async {
    await _ensureInitialized();
    await _settingsBox.deleteAll(SettingKeys.resettable);
    // Mirror the defaults written by [init].
    await _settingsBox.put(SettingKeys.showUpdateDialog, false);
    await _settingsBox.put(_downloadPathKey, await _getDefaultDownloadPath());
    _notify();
  }

  /// Deletes every stored setting (used by "Clear all local data") and
  /// re-creates the defaults written on start-up.
  Future<void> clearAllSettings() async {
    await _ensureInitialized();
    await _settingsBox.clear();
    await _settingsBox.put(SettingKeys.showUpdateDialog, false);
    await _settingsBox.put(_downloadPathKey, await _getDefaultDownloadPath());
    _incognitoController.add(isIncognito);
    _notify();
  }

  /// Set incognito mode and handle related settings
  Future<void> setIncognitoMode(bool value) async {
    await _ensureInitialized();

    if (value) {
      await _settingsBox.put('lastSyncState', isSyncEnabled);
      await _settingsBox.put('syncEnabled', false);
    } else {
      final previousState = lastSyncState ?? true;
      await _settingsBox.put('syncEnabled', previousState);
    }

    await _settingsBox.put('incognitoMode', value);
    _incognitoController.add(value);
    _notify();
  }

  /// Enable/disable data synchronization
  Future<void> setSyncEnabled(bool value) async {
    await _ensureInitialized();
    if (!isIncognito) {
      await _settingsBox.put('syncEnabled', value);
      await _settingsBox.put('lastSyncState', value);
      _notify();
    }
  }

  void _notify() {
    if (!_settingsController.isClosed) _settingsController.add(null);
    notifyListeners();
  }

  /// Force refresh settings across all listeners
  Future<void> syncSettings() async {
    await _ensureInitialized();
    _incognitoController.add(isIncognito);
  }

  /// Ensure service is initialized before operations
  Future<void> _ensureInitialized() async {
    if (!_isInitialized) {
      await init();
    }
  }

  /// Clean up resources
  @override
  void dispose() {
    _incognitoController.close();
    _settingsController.close();
    super.dispose();
  }

  /// Current download path
  Future<String> get downloadPath async {
    await _ensureInitialized();
    final savedPath = _settingsBox.get(_downloadPathKey);
    if (savedPath is! String || savedPath.isEmpty) {
      final defaultPath = await _getDefaultDownloadPath();
      await _settingsBox.put(_downloadPathKey, defaultPath);
      return defaultPath;
    }
    return savedPath;
  }

  /// Set download path
  Future<void> setDownloadPath(String path) async {
    await _ensureInitialized();
    await _settingsBox.put(_downloadPathKey, path);
    _notify();
  }

  /// Get auto-play next episode setting
  bool get isAutoPlayNext => _get(SettingKeys.autoPlayNext, true);

  /// Set auto-play next episode setting
  Future<void> setAutoPlayNext(bool value) async {
    await _ensureInitialized();
    await _settingsBox.put('autoPlayNext', value);
    _notify();
  }

  bool get isAutoPlayEnabled => isAutoPlayNext;

  Future<void> setAutoPlayEnabled(bool value) => setAutoPlayNext(value);

  /// Current show update dialog state
  bool get showUpdateDialog => _get(SettingKeys.showUpdateDialog, true);

  /// Set show update dialog state
  Future<void> setShowUpdateDialog(bool value) async {
    await _ensureInitialized();
    await _settingsBox.put('showUpdateDialog', value);
    _notify();
  }

  /// Gets the appropriate server preference key based on content type
  String getServerPreferenceKey(Contentclass content) {
    return content.genres.contains("Animation")
        ? 'preferredAnimeServer'
        : 'preferredServer';
  }

  /// Saves the preferred server based on content type
  Future<void> savePreferredServer(
      Contentclass content, String serverName) async {
    try {
      await init();
      final preferenceKey = getServerPreferenceKey(content);
      await _settingsBox.put(preferenceKey, serverName);

      debugPrint(
          'Saved preferred ${preferenceKey == 'preferredAnimeServer' ? "anime" : "regular"} server: $serverName');
    } catch (e) {
      debugPrint('Error saving preferred server: $e');
    }
  }

  /// Gets the preferred server based on content type
  Future<String?> getPreferredServer(Contentclass content) async {
    await init();
    final preferenceKey = getServerPreferenceKey(content);
    return _settingsBox.get(preferenceKey);
  }

  /// Gets any setting with default value
  Future<T> getSetting<T>(String key, {T? defaultValue}) async {
    await init();
    final value = _settingsBox.get(key, defaultValue: defaultValue);
    return (value is T ? value : defaultValue) as T;
  }

  /// Saves any setting and notifies listeners
  Future<void> saveSetting(String key, dynamic value) async {
    await init();
    await _settingsBox.put(key, value);
    _notify();
  }
}
