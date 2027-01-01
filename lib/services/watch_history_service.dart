/**
 * MovieDex Watch History Service
 * 
 * Manages user watch history with features:
 * - Local history storage
 * - Cloud sync support
 * - Continue watching tracking
 * - Watch progress management
 * - Incognito mode support
 * 
 * Data is stored locally using Hive and optionally synced to Firebase
 * when user is authenticated and sync is enabled.
 */

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/services/appwrite_service.dart';
import 'package:appwrite/appwrite.dart';
import 'package:uuid/uuid.dart';
/// Service for managing user watch history and progress
class WatchHistoryService {
  // Storage box names
  static const String _historyBoxName = 'watch_history';
  static const String continueBoxName = 'continue_watching';
  static const progressAccountKey = 'continueWatchingAccount';
  /// When each title was last taken out of Continue Watching.
  static const removedKey = 'continueWatchingRemoved';
  static const String _settingsBoxName = 'settings';
  static const _deviceKey = 'continueWatchingDevice';
  static const _migrationKey = 'continueWatchingAccountMigrated';
  static const _syncDelay = Duration(seconds: 30);
  static const _requestTimeout = Duration(seconds: 10);
  
  late Box<ListItem> _historyBox;
  late Box<ListItem> _continueBox;
  late Box _settingsBox;
  static WatchHistoryService? _instance;
  bool _isInitialized = false;
  Timer? _progressSyncTimer;
  Future<void>? _progressSync;
  bool _progressSyncRequested = false;
  int _accountGeneration = 0;

  static WatchHistoryService get instance {
    _instance ??= WatchHistoryService._();
    return _instance!;
  }

  WatchHistoryService._();

  Future<void> init() async {
    if (!_isInitialized) {
      _historyBox = await Hive.openBox<ListItem>(_historyBoxName);
      _continueBox = await Hive.openBox<ListItem>(continueBoxName);
      _settingsBox = await Hive.openBox(_settingsBoxName);
      
      _isInitialized = true;
    }
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) {
      await init();
    }
  }

  /// Adds content to watch history
  /// @param content The content to add to history
  Future<void> addToHistory(Contentclass content) async {
    await _ensureInitialized();
    
    // Check incognito and sync settings
    final settingsBox = await Hive.openBox('settings');
    final isIncognito = settingsBox.get('incognitoMode', defaultValue: false);
    final syncEnabled = settingsBox.get('syncEnabled', defaultValue: true);
    
    if (isIncognito) return;

    final item = ListItem(
      contentId: content.id,
      title: content.title,
      poster: content.poster,
      type: content.type,
      addedAt: DateTime.now(),
    );

    // Save to local storage
    await _historyBox.put(content.id.toString(), item);

    // Sync with Appwrite if enabled and user is logged in
    if (syncEnabled && await AppwriteService.instance.isLoggedIn()) {
      try {
        final user = await AppwriteService.instance.getCurrentUser();
        await AppwriteService.instance.createDocument(
          collectionId: AppwriteService.watchHistoryCollection,
          documentId: '${content.id.toString()}-${content.type}',
          data: {
            ...item.toJson(),
            'user_id': user.$id,
          },
        );
      } catch (e) {
        print('Error syncing watch history: $e');
      }
    }
  }

  Future<void> syncWithAppwrite() async {
    if (!_isInitialized) return;
    
    final appwrite = AppwriteService.instance;
    if (!await appwrite.isLoggedIn()) return;

    final settingsBox = await Hive.openBox('settings');
    final syncEnabled = settingsBox.get('syncEnabled', defaultValue: true);
    final isIncognito = settingsBox.get('incognitoMode', defaultValue: false);

    if (!syncEnabled || isIncognito) return;

    try {
      // Get server data
      final user = await appwrite.getCurrentUser();
      final serverDocs = await appwrite.listDocuments(
        collectionId: AppwriteService.watchHistoryCollection,
        queries: [Query.equal('user_id', user.$id)],
      );

      // Merge with local data
      for (var doc in serverDocs.rows) {
        final serverItem = ListItem.fromJson(doc.data);
        final localItem = _historyBox.get(serverItem.contentId.toString());

        if (localItem == null || 
            serverItem.addedAt.isAfter(localItem.addedAt)) {
          await _historyBox.put(serverItem.contentId.toString(), serverItem);
        }
      }

      // Upload local data
      for (var item in _historyBox.values) {
        try {
          await appwrite.createDocument(
            collectionId: AppwriteService.watchHistoryCollection,
            documentId: item.contentId.toString(),
            data: {
              ...item.toJson(),
              'user_id': user.$id,
            },
          );
        } catch (e) {
          print('Error uploading history item: $e');
        }
      }
    } catch (e) {
      print('Error during watch history sync: $e');
    }
  }

  List<ListItem> getWatchHistory() {
    if (!_isInitialized) return [];
    return _historyBox.values.toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt)); // Sort by newest first
  }

  List<ListItem> getContinueWatching({String? type}) {
    if (!_isInitialized) return [];
    final entries = {
      for (final item in _historyBox.values)
        _progressKey(item.type, item.contentId): item,
      for (final item in _localProgress(_progressAccount))
        _progressKey(item.type, item.contentId): item,
    };
    return entries.values
        .where((item) =>
            !item.isFinished &&
            (type == null || item.type == type) &&
            !_wasRemoved(item, _progressAccount))
        .toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
  }

  static String _progressKey(String type, int id) => '$type:$id';

  String? get _progressAccount => _settingsBox.get(progressAccountKey) as String?;

  String _localKey(String? owner, String type, int id) =>
      owner == null ? _progressKey(type, id) : '$owner/${_progressKey(type, id)}';

  Map<String, int> get _removals =>
      Map<String, int>.from(_settingsBox.get(removedKey) as Map? ?? const {});

  /// Whether [item] was saved before its title was last removed. Older copies
  /// can still come from the watch history or from another device.
  bool _wasRemoved(ListItem item, String? owner) {
    final removedAt = _removals[_localKey(owner, item.type, item.contentId)];
    return removedAt != null && item.addedAt.millisecondsSinceEpoch <= removedAt;
  }

  Iterable<ListItem> _localProgress(String? owner) sync* {
    for (final entry in _continueBox.toMap().entries) {
      if (entry.key == _localKey(owner, entry.value.type, entry.value.contentId)) {
        yield entry.value;
      }
    }
  }

  /// Keeps the saved positions of different Appwrite accounts separate offline.
  Future<void> setProgressAccount(String? userId) async {
    await _ensureInitialized();
    if (_progressAccount == userId) return;
    _accountGeneration++;
    _progressSyncTimer?.cancel();
    _progressSyncTimer = null;
    await _settingsBox.put(progressAccountKey, userId);
  }

  /// Saves the most recently played movie or episode for a title on this device.
  Future<void> savePlaybackProgress(
    Contentclass content, {
    int? season,
    int? episode,
    required Duration position,
    required Duration duration,
    bool syncNow = false,
  }) async {
    if (duration.inMilliseconds <= 0 || position.isNegative) return;
    if (content.type == 'tv' && (season == null || episode == null)) return;
    await _ensureInitialized();
    if (_settingsBox.get('incognitoMode', defaultValue: false) == true) return;

    await _continueBox.put(
      _localKey(_progressAccount, content.type, content.id),
      ListItem(
        contentId: content.id,
        title: content.title,
        poster: content.poster,
        type: content.type,
        addedAt: DateTime.now(),
        season: season,
        episode: episode,
        positionMs: position.inMilliseconds.clamp(0, duration.inMilliseconds),
        durationMs: duration.inMilliseconds,
      ),
    );
    if (!_canSyncProgress || _progressAccount == null) return;
    if (syncNow) {
      unawaited(syncContinueWatching());
    } else {
      _progressSyncTimer ??= Timer(_syncDelay, () {
        _progressSyncTimer = null;
        unawaited(syncContinueWatching());
      });
    }
  }

  /// Flushes already saved progress when leaving or pausing the player.
  void flushPendingProgressSync() {
    if (_progressSyncTimer != null) unawaited(syncContinueWatching());
  }

  bool get _canSyncProgress =>
      _isInitialized &&
      AppwriteService.isConfigured &&
      _settingsBox.get('syncEnabled', defaultValue: true) == true &&
      _settingsBox.get('incognitoMode', defaultValue: false) != true;

  Future<void> syncContinueWatching() async {
    _progressSyncTimer?.cancel();
    _progressSyncTimer = null;
    if (!_canSyncProgress) return;
    if (_progressSync case final pending?) {
      _progressSyncRequested = true;
      return pending;
    }

    final pending = _syncProgress();
    _progressSync = pending;
    try {
      await pending;
    } finally {
      _progressSync = null;
      if (_progressSyncRequested) {
        _progressSyncRequested = false;
        unawaited(syncContinueWatching());
      }
    }
  }

  Future<void> _syncProgress() async {
    final appwrite = AppwriteService.instance;
    var generation = _accountGeneration;
    var authenticated = false;
    bool stillActive() => _canSyncProgress && generation == _accountGeneration;

    try {
      final user = await appwrite.getCurrentUser().timeout(_requestTimeout);
      authenticated = true;
      if (!stillActive()) return;
      final owner = user.$id;
      if (_progressAccount != owner) {
        await setProgressAccount(owner);
        generation++;
      }
      if (!stillActive()) return;

      // A separate row per device prevents simultaneous devices from replacing
      // each other's newer progress. Merge by when playback was saved.
      final newest = <String, ListItem>{};
      const pageSize = 50;
      String? cursor;
      do {
        final page = await appwrite.listDocuments(
          collectionId: AppwriteService.continueWatchingCollection,
          queries: [
            Query.equal('user_id', owner),
            Query.limit(pageSize),
            if (cursor != null) Query.cursorAfter(cursor),
          ],
        ).timeout(_requestTimeout);
        if (!stillActive()) return;
        for (final row in page.rows) {
          final item = ListItem.fromJson(row.data);
          if (item.watchedFraction == null) continue;
          final key = _progressKey(item.type, item.contentId);
          if (_isNewer(item, newest[key])) newest[key] = item;
        }
        cursor = page.rows.length == pageSize ? page.rows.last.$id : null;
      } while (cursor != null);

      if (_settingsBox.get(_migrationKey) != true) {
        for (final item in _localProgress(null).toList()) {
          if (!stillActive()) return;
          final key = _localKey(owner, item.type, item.contentId);
          if (_isNewer(item, _continueBox.get(key))) {
            await _continueBox.put(key, _copyProgress(item));
          }
          await _continueBox.delete(_localKey(null, item.type, item.contentId));
        }
        await _settingsBox.put(_migrationKey, true);
      }

      for (final item in newest.values) {
        if (!stillActive()) return;
        if (_wasRemoved(item, owner)) continue;
        final key = _localKey(owner, item.type, item.contentId);
        if (_isNewer(item, _continueBox.get(key))) await _continueBox.put(key, item);
      }

      var deviceId = _settingsBox.get(_deviceKey) as String?;
      if (deviceId == null) {
        deviceId = const Uuid().v4();
        await _settingsBox.put(_deviceKey, deviceId);
      }
      for (final item in _localProgress(owner).toList()) {
        if (!stillActive()) return;
        if (item.watchedFraction == null ||
            _wasRemoved(item, owner) ||
            !_isNewer(item, newest[_progressKey(item.type, item.contentId)])) {
          continue;
        }
        await appwrite.upsertPlaybackProgress(
          documentId: const Uuid().v5(Uuid.NAMESPACE_URL,
              jsonEncode([owner, deviceId, item.type, item.contentId])),
          userId: owner,
          data: item.toProgressJson(),
        ).timeout(_requestTimeout);
      }
    } on AppwriteException catch (error) {
      if (!authenticated && error.code == 401 && stillActive()) {
        await setProgressAccount(null);
      }
      debugPrint('Continue Watching sync failed: ${error.type ?? error.code}');
    } catch (error) {
      debugPrint('Continue Watching sync failed: $error');
    }
  }

  static bool _isNewer(ListItem candidate, ListItem? current) =>
      current == null ||
      candidate.addedAt.millisecondsSinceEpoch > current.addedAt.millisecondsSinceEpoch;

  static ListItem _copyProgress(ListItem item) =>
      ListItem.fromJson(item.toProgressJson());

  Duration? resumePosition(Contentclass content, {int? season, int? episode}) {
    if (!_isInitialized) return null;
    final item = _continueBox.get(_localKey(_progressAccount, content.type, content.id));
    final position = item?.positionMs;
    if (item == null ||
        position == null ||
        position <= 0 ||
        item.isFinished ||
        item.season != season ||
        item.episode != episode) {
      return null;
    }
    return Duration(milliseconds: position);
  }

  Future<void> removeFromHistory(dynamic contentId) async {
    await _ensureInitialized();
    
    final id = contentId.toString();
    // Cloud documents are stored as "<id>-<type>" (see addToHistory).
    final type = _historyBox.get(id)?.type;
    await _historyBox.delete(id);

    // Remove from Appwrite if sync is enabled
    final settingsBox = await Hive.openBox('settings');
    final syncEnabled = settingsBox.get('syncEnabled', defaultValue: true);
    
    if (type != null &&
        syncEnabled &&
        await AppwriteService.instance.isLoggedIn()) {
      // syncWithAppwrite uploads the same title under its plain id.
      for (final documentId in ['$id-$type', id]) {
        try {
          await AppwriteService.instance.deleteDocument(
            collectionId: AppwriteService.watchHistoryCollection,
            documentId: documentId,
          );
        } on AppwriteException catch (e) {
          if (e.code != 404) {
            debugPrint('Error removing from synced watch history: $e');
          }
        } catch (e) {
          debugPrint('Error removing from synced watch history: $e');
        }
      }
    }
  }

  /// Takes [items] out of Continue Watching, here and in the cloud. They come
  /// back once they are played again.
  Future<void> removeFromContinueWatching(Iterable<ListItem> items) async {
    await _ensureInitialized();
    final owner = _progressAccount;
    final removedTitles = {
      for (final item in items) _progressKey(item.type, item.contentId): item,
    };
    if (removedTitles.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final removals = _removals;
    for (final item in removedTitles.values) {
      final saved = item.addedAt.millisecondsSinceEpoch;
      removals[_localKey(owner, item.type, item.contentId)] =
          saved > now ? saved : now;
    }
    await _settingsBox.put(removedKey, removals);
    await _continueBox.deleteAll([
      for (final item in removedTitles.values)
        _localKey(owner, item.type, item.contentId),
    ]);

    if (owner == null || !_canSyncProgress) return;
    try {
      // A sync that is already running could upload a title again.
      await _progressSync;
      await AppwriteService.instance.deleteUserRows(
        collectionId: AppwriteService.continueWatchingCollection,
        userId: owner,
        where: (data) {
          final item = ListItem.fromJson(data);
          return removedTitles
                  .containsKey(_progressKey(item.type, item.contentId)) &&
              _wasRemoved(item, owner);
        },
      );
    } catch (error) {
      debugPrint('Could not remove synced Continue Watching titles: $error');
    }
  }

  Future<void> clearHistory() async {
    await _ensureInitialized();
    await _historyBox.clear();
  }

  Future<void> clearContinueWatching() async {
    await _ensureInitialized();
    await _continueBox.clear();
  }

  Future<void> clearAllHistory() async {
    await _ensureInitialized();
    
    // Clear local history
    await _historyBox.clear();
    
    // Clear Appwrite history if user is logged in and sync is enabled
    final settingsBox = await Hive.openBox('settings');
    final syncEnabled = settingsBox.get('syncEnabled', defaultValue: true);
    
    if (syncEnabled && await AppwriteService.instance.isLoggedIn()) {
      try {
        final user = await AppwriteService.instance.getCurrentUser();
        await AppwriteService.instance.deleteUserRows(
          collectionId: AppwriteService.watchHistoryCollection,
          userId: user.$id,
        );
      } catch (e) {
        print('Error clearing Appwrite watch history: $e');
      }
    }
  }
}
