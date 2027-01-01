// MovieDex - Downloads storage
//
// Persists completed downloads ("downloads" box) and in-flight / paused
// download jobs ("download_jobs" box) as plain maps, so the on-disk format
// never depends on generated adapters and survives app updates.
//
// Part of MovieDex - MIT Licensed

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/services/hive_helper.dart';

part 'downloads_manager.g.dart';

@HiveType(typeId: 6)
class DownloadItem {
  @HiveField(0)
  final int contentId;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final String poster;

  @HiveField(3)
  final String type;

  @HiveField(4)
  final String filePath;

  @HiveField(5)
  final DateTime downloadDate;

  @HiveField(6)
  final int? episodeNumber;

  @HiveField(7)
  final int? seasonNumber;

  @HiveField(8)
  final String quality;

  /// Size of the file in bytes (0 if unknown).
  final int fileSize;

  DownloadItem({
    required this.contentId,
    required this.title,
    required this.poster,
    required this.type,
    required this.filePath,
    required this.downloadDate,
    this.episodeNumber,
    this.seasonNumber,
    required this.quality,
    this.fileSize = 0,
  });

  bool get isEpisode => episodeNumber != null && seasonNumber != null;

  /// Storage key, unique per movie / per episode.
  String get key => DownloadsManager.keyFor(contentId,
      season: seasonNumber, episode: episodeNumber);

  String get episodeLabel => isEpisode
      ? 'S${seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}'
      : '';

  bool get fileExists {
    try {
      return filePath.isNotEmpty && File(filePath).existsSync();
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> toJson() => {
        'contentId': contentId,
        'title': title,
        'poster': poster,
        'type': type,
        'filePath': filePath,
        'downloadDate': downloadDate.toIso8601String(),
        'episodeNumber': episodeNumber,
        'seasonNumber': seasonNumber,
        'quality': quality,
        'fileSize': fileSize,
      };

  /// Tolerant parser: older app versions stored ints as strings, etc.
  static DownloadItem? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    try {
      final json = Map<String, dynamic>.from(raw);
      final contentId = _asInt(json['contentId']);
      if (contentId == null) return null;
      return DownloadItem(
        contentId: contentId,
        title: json['title']?.toString() ?? '',
        poster: json['poster']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        filePath: json['filePath']?.toString() ?? '',
        quality: json['quality']?.toString() ?? '',
        downloadDate:
            DateTime.tryParse(json['downloadDate']?.toString() ?? '') ??
                DateTime.now(),
        episodeNumber: _asInt(json['episodeNumber']),
        seasonNumber: _asInt(json['seasonNumber']),
        fileSize: _asInt(json['fileSize']) ?? 0,
      );
    } catch (e) {
      debugPrint('Skipping malformed download entry: $e');
      return null;
    }
  }

  factory DownloadItem.fromJson(Map<String, dynamic> json) =>
      tryParse(json) ?? (throw FormatException('Invalid download item'));
}

int? _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

/// Status of a download job.
class DownloadStatus {
  DownloadStatus._();
  static const queued = 'queued';
  static const preparing = 'preparing';
  static const downloading = 'downloading';
  static const merging = 'merging';
  static const paused = 'paused';
  static const error = 'error';
  static const completed = 'completed';
}

/// A download that has not finished yet. Persisted so it can be resumed
/// after the app was closed or the phone restarted.
class DownloadJob {
  final int contentId;
  final String title;
  final String poster;
  final String type;
  final String url;
  final String quality;
  final Map<String, String> headers;
  final int? seasonNumber;
  final int? episodeNumber;
  String status;
  double progress;
  String? error;
  final DateTime createdAt;

  DownloadJob({
    required this.contentId,
    required this.title,
    required this.poster,
    required this.type,
    required this.url,
    required this.quality,
    this.headers = const {},
    this.seasonNumber,
    this.episodeNumber,
    this.status = DownloadStatus.queued,
    this.progress = 0,
    this.error,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  String get key => DownloadsManager.keyFor(contentId,
      season: seasonNumber, episode: episodeNumber);

  bool get isEpisode => seasonNumber != null && episodeNumber != null;

  /// Display title, including SxxEyy for episodes.
  String get displayTitle => isEpisode
      ? '$title S${seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}'
      : title;

  Map<String, dynamic> toJson() => {
        'contentId': contentId,
        'title': title,
        'poster': poster,
        'type': type,
        'url': url,
        'quality': quality,
        'headers': headers,
        'seasonNumber': seasonNumber,
        'episodeNumber': episodeNumber,
        'status': status,
        'progress': progress,
        'error': error,
        'createdAt': createdAt.toIso8601String(),
      };

  static DownloadJob? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    try {
      final json = Map<String, dynamic>.from(raw);
      final contentId = _asInt(json['contentId']);
      final url = json['url']?.toString();
      if (contentId == null || url == null || url.isEmpty) return null;
      final headers = <String, String>{};
      final rawHeaders = json['headers'];
      if (rawHeaders is Map) {
        rawHeaders.forEach((k, v) => headers['$k'] = '$v');
      }
      return DownloadJob(
        contentId: contentId,
        title: json['title']?.toString() ?? '',
        poster: json['poster']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        url: url,
        quality: json['quality']?.toString() ?? 'Auto',
        headers: headers,
        seasonNumber: _asInt(json['seasonNumber']),
        episodeNumber: _asInt(json['episodeNumber']),
        status: json['status']?.toString() ?? DownloadStatus.paused,
        progress: (json['progress'] as num?)?.toDouble() ?? 0,
        error: json['error']?.toString(),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      );
    } catch (e) {
      debugPrint('Skipping malformed download job: $e');
      return null;
    }
  }
}

class DownloadsManager extends ChangeNotifier {
  static final DownloadsManager _instance = DownloadsManager._();
  static DownloadsManager get instance => _instance;

  static const String _downloadsBoxName = 'downloads';
  static const String _jobsBoxName = 'download_jobs';

  Box<dynamic>? _downloadsBox;
  Box<dynamic>? _jobsBox;
  Future<void>? _initFuture;

  DownloadsManager._();

  /// Unique key for a movie or a single episode.
  static String keyFor(int contentId, {int? season, int? episode}) =>
      season != null && episode != null
          ? '${contentId}_s${season}_e$episode'
          : '$contentId';

  bool get isInitialized =>
      (_downloadsBox?.isOpen ?? false) && (_jobsBox?.isOpen ?? false);

  Future<void> init() {
    if (isInitialized) return Future.value();
    return _initFuture ??= _init().whenComplete(() => _initFuture = null);
  }

  Future<void> _init() async {
    _downloadsBox = await HiveHelper.openBox<dynamic>(_downloadsBoxName);
    _jobsBox = await HiveHelper.openBox<dynamic>(_jobsBoxName);
    await _migrateLegacyEntries();
    await pruneMissingFiles();

    // Any job that was running when the app died is now paused.
    for (final job in getJobs()) {
      if (job.status != DownloadStatus.paused &&
          job.status != DownloadStatus.error) {
        job.status = DownloadStatus.paused;
        await saveJob(job);
      }
    }

    // The old typed "download_states" box is no longer used.
    try {
      if (await Hive.boxExists('download_states')) {
        await Hive.deleteBoxFromDisk('download_states');
      }
    } catch (_) {}
  }

  Future<void> ensureInitialized() => init();

  /// Older versions keyed every download by content id only, so episodes
  /// overwrote each other. Re-key such entries.
  Future<void> _migrateLegacyEntries() async {
    final box = _downloadsBox;
    if (box == null) return;
    for (final rawKey in box.keys.toList()) {
      final item = DownloadItem.tryParse(box.get(rawKey));
      if (item == null) {
        await box.delete(rawKey);
        continue;
      }
      if (rawKey.toString() != item.key) {
        await box.put(item.key, item.toJson());
        await box.delete(rawKey);
      }
    }
  }

  /// Removes entries whose file was deleted outside the app.
  Future<int> pruneMissingFiles() async {
    final box = _downloadsBox;
    if (box == null) return 0;
    var removed = 0;
    for (final rawKey in box.keys.toList()) {
      final item = DownloadItem.tryParse(box.get(rawKey));
      if (item == null || !item.fileExists) {
        await box.delete(rawKey);
        removed++;
      }
    }
    if (removed > 0) notifyListeners();
    return removed;
  }

  // ---------------------------------------------------------------------
  // Completed downloads
  // ---------------------------------------------------------------------

  Future<void> addDownload(
    Contentclass content,
    String filePath,
    String quality, {
    int? episodeNumber,
    int? seasonNumber,
  }) async {
    await init();
    int size = 0;
    try {
      size = await File(filePath).length();
    } catch (_) {}

    final item = DownloadItem(
      contentId: content.id,
      title: content.title,
      poster: content.poster,
      type: content.type,
      filePath: filePath,
      quality: quality,
      episodeNumber: episodeNumber,
      seasonNumber: seasonNumber,
      downloadDate: DateTime.now(),
      fileSize: size,
    );
    await _downloadsBox!.put(item.key, item.toJson());
    notifyListeners();
  }

  /// All completed downloads, newest first.
  List<DownloadItem> getDownloads() {
    final box = _downloadsBox;
    if (box == null || !box.isOpen) return [];
    final items = box.values
        .map(DownloadItem.tryParse)
        .whereType<DownloadItem>()
        .toList()
      ..sort((a, b) => b.downloadDate.compareTo(a.downloadDate));
    return items;
  }

  /// Completed downloads grouped by content id (movies have one item).
  Map<int, List<DownloadItem>> getGroupedDownloads() {
    final grouped = <int, List<DownloadItem>>{};
    for (final item in getDownloads()) {
      grouped.putIfAbsent(item.contentId, () => []).add(item);
    }
    for (final list in grouped.values) {
      list.sort((a, b) {
        final s = (a.seasonNumber ?? 0).compareTo(b.seasonNumber ?? 0);
        return s != 0 ? s : (a.episodeNumber ?? 0).compareTo(b.episodeNumber ?? 0);
      });
    }
    return grouped;
  }

  /// True if the movie (or, with season+episode, that episode) is downloaded.
  bool hasDownload(int contentId, {int? seasonNumber, int? episodeNumber}) {
    final box = _downloadsBox;
    if (box == null || !box.isOpen) return false;
    return box.containsKey(
        keyFor(contentId, season: seasonNumber, episode: episodeNumber));
  }

  /// True if anything (movie or any episode) of this title is downloaded.
  bool hasAnyDownload(int contentId) =>
      getDownloads().any((d) => d.contentId == contentId);

  bool hasEpisodeDownload(int contentId,
          {required int episodeNumber, required int seasonNumber}) =>
      hasDownload(contentId,
          seasonNumber: seasonNumber, episodeNumber: episodeNumber);

  DownloadItem? getDownload(int contentId,
      {int? episodeNumber, int? seasonNumber}) {
    final box = _downloadsBox;
    if (box == null || !box.isOpen) return null;
    if (episodeNumber != null && seasonNumber != null) {
      return DownloadItem.tryParse(box.get(
          keyFor(contentId, season: seasonNumber, episode: episodeNumber)));
    }
    final exact = DownloadItem.tryParse(box.get(keyFor(contentId)));
    if (exact != null) return exact;
    for (final d in getDownloads()) {
      if (d.contentId == contentId) return d;
    }
    return null;
  }

  List<DownloadItem> getDownloadsForSeason(int contentId,
          {required int seasonNumber}) =>
      getDownloads()
          .where((d) =>
              d.contentId == contentId && d.seasonNumber == seasonNumber)
          .toList();

  /// Deletes one downloaded file and its entry.
  Future<void> removeDownloadItem(DownloadItem item) async {
    await init();
    await _deleteFile(item.filePath);
    await _downloadsBox?.delete(item.key);
    notifyListeners();
  }

  /// Deletes every downloaded file (movie and all episodes) of a title.
  Future<void> removeDownload(int contentId) async {
    await init();
    for (final item
        in getDownloads().where((d) => d.contentId == contentId).toList()) {
      await _deleteFile(item.filePath);
      await _downloadsBox?.delete(item.key);
    }
    notifyListeners();
  }

  /// Deletes all downloaded files.
  Future<void> removeAllDownloads() async {
    await init();
    for (final item in getDownloads()) {
      await _deleteFile(item.filePath);
    }
    await _downloadsBox?.clear();
    notifyListeners();
  }

  /// Total size of all downloaded files in bytes.
  int get totalDownloadedBytes {
    var total = 0;
    for (final item in getDownloads()) {
      if (item.fileSize > 0) {
        total += item.fileSize;
      } else {
        try {
          total += File(item.filePath).lengthSync();
        } catch (_) {}
      }
    }
    return total;
  }

  Future<void> _deleteFile(String path) async {
    if (path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('Could not delete $path: $e');
    }
  }

  String getEpisodeText(DownloadItem download) => download.episodeLabel;

  // ---------------------------------------------------------------------
  // Jobs (queued / running / paused / failed downloads)
  // ---------------------------------------------------------------------

  List<DownloadJob> getJobs() {
    final box = _jobsBox;
    if (box == null || !box.isOpen) return [];
    return box.values.map(DownloadJob.tryParse).whereType<DownloadJob>().toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  DownloadJob? getJob(String key) {
    final box = _jobsBox;
    if (box == null || !box.isOpen) return null;
    return DownloadJob.tryParse(box.get(key));
  }

  /// Jobs that were paused or failed and can be resumed.
  List<DownloadJob> getPendingJobs() => getJobs()
      .where((j) =>
          j.status == DownloadStatus.paused || j.status == DownloadStatus.error)
      .toList();

  Future<void> saveJob(DownloadJob job) async {
    await init();
    await _jobsBox?.put(job.key, job.toJson());
  }

  Future<void> removeJob(String key) async {
    await init();
    await _jobsBox?.delete(key);
    notifyListeners();
  }
}
