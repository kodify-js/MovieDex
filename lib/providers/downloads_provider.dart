import 'package:flutter/foundation.dart';
import 'package:moviedex/models/downloads_manager.dart';

/// Live state of one download (movie or single episode).
class DownloadProgress {
  /// Unique key, see [DownloadsManager.keyFor].
  final String key;
  final int contentId;
  final int? seasonNumber;
  final int? episodeNumber;
  final double progress;
  final String status;
  final String title;
  final String poster;
  final String quality;
  final bool isPaused;

  /// Speed in MB/s.
  final double? speed;
  final Duration? timeRemaining;
  final double? lastSpeed;
  final Duration? lastTimeRemaining;
  final String? error;

  DownloadProgress({
    String? key,
    this.contentId = 0,
    this.seasonNumber,
    this.episodeNumber,
    required this.progress,
    required this.status,
    required this.title,
    required this.poster,
    required this.quality,
    this.isPaused = false,
    this.speed,
    this.timeRemaining,
    this.lastSpeed,
    this.lastTimeRemaining,
    this.error,
  }) : key = key ??
            DownloadsManager.keyFor(contentId,
                season: seasonNumber, episode: episodeNumber);

  bool get isEpisode => seasonNumber != null && episodeNumber != null;
  bool get isActive =>
      status == DownloadStatus.downloading ||
      status == DownloadStatus.preparing ||
      status == DownloadStatus.merging;
  bool get isQueued => status == DownloadStatus.queued;
  bool get isFailed => status == DownloadStatus.error;

  String get displayTitle => isEpisode
      ? '$title S${seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}'
      : title;

  DownloadProgress copyWith({
    double? progress,
    String? status,
    bool? isPaused,
    double? speed,
    Duration? timeRemaining,
    String? error,
  }) {
    return DownloadProgress(
      key: key,
      contentId: contentId,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      progress: progress ?? this.progress,
      status: status ?? this.status,
      title: title,
      poster: poster,
      quality: quality,
      isPaused: isPaused ?? this.isPaused,
      speed: speed ?? this.speed,
      timeRemaining: timeRemaining ?? this.timeRemaining,
      lastSpeed: speed ?? this.speed ?? lastSpeed,
      lastTimeRemaining: timeRemaining ?? this.timeRemaining ?? lastTimeRemaining,
      error: error ?? this.error,
    );
  }

  factory DownloadProgress.fromJob(DownloadJob job) => DownloadProgress(
        key: job.key,
        contentId: job.contentId,
        seasonNumber: job.seasonNumber,
        episodeNumber: job.episodeNumber,
        progress: job.progress,
        status: job.status,
        title: job.title,
        poster: job.poster,
        quality: job.quality,
        isPaused: job.status == DownloadStatus.paused,
        error: job.error,
      );
}

/// Holds the live progress of all unfinished downloads for the UI.
class DownloadsProvider extends ChangeNotifier {
  static final DownloadsProvider instance = DownloadsProvider._internal();
  DownloadsProvider._internal();

  final Map<String, DownloadProgress> _downloads = {};

  /// All unfinished downloads (active, queued, paused, failed).
  Map<String, DownloadProgress> get activeDownloads =>
      Map.unmodifiable(_downloads);

  List<DownloadProgress> get downloads => _downloads.values.toList();

  /// Progress of a movie, of a specific episode (when [seasonNumber] and
  /// [episodeNumber] are given), or of any episode of a show otherwise.
  DownloadProgress? getDownloadProgress(int contentId,
      {int? seasonNumber, int? episodeNumber}) {
    final exact = _downloads[DownloadsManager.keyFor(contentId,
        season: seasonNumber, episode: episodeNumber)];
    if (exact != null || (seasonNumber != null && episodeNumber != null)) {
      return exact;
    }
    DownloadProgress? fallback;
    for (final p in _downloads.values) {
      if (p.contentId != contentId) continue;
      if (p.isActive) return p;
      fallback ??= p;
    }
    return fallback;
  }

  DownloadProgress? progressForKey(String key) => _downloads[key];

  void update(DownloadProgress progress) {
    final previous = _downloads[progress.key];
    _downloads[progress.key] = DownloadProgress(
      key: progress.key,
      contentId: progress.contentId,
      seasonNumber: progress.seasonNumber,
      episodeNumber: progress.episodeNumber,
      progress: progress.progress.clamp(0.0, 1.0),
      status: progress.status,
      title: progress.title,
      poster: progress.poster,
      quality: progress.quality,
      isPaused: progress.isPaused,
      speed: progress.speed,
      timeRemaining: progress.timeRemaining,
      lastSpeed: progress.speed ?? previous?.speed ?? previous?.lastSpeed,
      lastTimeRemaining: progress.timeRemaining ??
          previous?.timeRemaining ??
          previous?.lastTimeRemaining,
      error: progress.error,
    );
    notifyListeners();
  }

  /// Backwards compatible helper used by older widgets.
  void updateProgress(
    int contentId,
    double progress,
    String status,
    String title,
    String poster,
    String quality, {
    bool isPaused = false,
    double? speed,
    Duration? timeRemaining,
    int? seasonNumber,
    int? episodeNumber,
  }) {
    update(DownloadProgress(
      contentId: contentId,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      progress: progress,
      status: status,
      title: title,
      poster: poster,
      quality: quality,
      isPaused: isPaused,
      speed: speed,
      timeRemaining: timeRemaining,
    ));
  }

  void removeKey(String key) {
    if (_downloads.remove(key) != null) notifyListeners();
  }

  /// Removes every entry of a title (movie and all episodes).
  void removeDownload(int contentId) {
    final before = _downloads.length;
    _downloads.removeWhere((_, p) => p.contentId == contentId);
    if (_downloads.length != before) notifyListeners();
  }

  void clear() {
    _downloads.clear();
    notifyListeners();
  }
}
