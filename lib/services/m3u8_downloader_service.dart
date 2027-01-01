// MovieDex - HLS / MP4 downloader
//
// Features:
//  * persistent queue (survives app restarts, resumable after reboot)
//  * pause / resume / cancel per download, without losing finished segments
//  * parallel segment downloads (configurable in Settings)
//  * master playlist support (picks the requested quality)
//  * AES-128 encrypted HLS streams
//  * direct MP4 downloads with HTTP range resume
//  * writes to a temp folder first; the final file only appears when complete
//  * optional Wi-Fi only downloads
//
// Part of MovieDex - MIT Licensed

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/services/background_download_service.dart';
import 'package:moviedex/services/hls_parser.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

const _defaultUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

/// Thrown to stop a running task because it was paused or cancelled.
class _StopSignal implements Exception {
  final bool cancelled;
  const _StopSignal(this.cancelled);
}

/// State of the job that is currently being downloaded.
class _ActiveTask {
  final DownloadJob job;
  final CancelToken cancelToken = CancelToken();
  bool pauseRequested = false;
  bool cancelRequested = false;

  int bytesSinceTick = 0;
  int totalBytes = 0;
  int doneSegments = 0;
  int totalSegments = 0;
  double speedBytesPerSec = 0;
  double progress = 0;
  String status = DownloadStatus.preparing;

  _ActiveTask(this.job);

  void checkStop() {
    if (cancelRequested) throw const _StopSignal(true);
    if (pauseRequested) throw const _StopSignal(false);
  }
}

class M3U8DownloaderService {
  static final M3U8DownloaderService _instance =
      M3U8DownloaderService._internal();
  factory M3U8DownloaderService() => _instance;
  M3U8DownloaderService._internal();

  static const int _progressNotificationId =
      BackgroundDownloadService.notificationId;
  static const int _resultNotificationBase = 2000;

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 60),
    followRedirects: true,
    maxRedirects: 8,
  ));

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _notificationsReady = false;
  DateTime _lastNotification = DateTime.fromMillisecondsSinceEpoch(0);

  /// Keys of jobs waiting to run, in order.
  final List<String> _queue = [];
  _ActiveTask? _active;
  Timer? _ticker;
  bool _restored = false;

  /// Optional callbacks (kept for backwards compatibility).
  void Function(double)? onProgressCallback;
  void Function(String)? onError;

  void setCallbacks({
    void Function(double)? onProgress,
    void Function(String)? onError,
  }) {
    onProgressCallback = onProgress;
    this.onError = onError;
  }

  // ---------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------

  bool get isActive => _active != null;

  Contentclass? get currentContent => null;

  bool isDownloading(int contentId) => _active?.job.contentId == contentId;

  /// Loads paused / failed jobs from storage so they show up in the UI.
  /// Called once on start-up. Never auto-resumes (the user decides).
  Future<void> restorePendingJobs() async {
    if (_restored) return;
    _restored = true;
    try {
      await DownloadsManager.instance.init();
      for (final job in DownloadsManager.instance.getJobs()) {
        DownloadsProvider.instance.update(DownloadProgress.fromJob(job));
      }
    } catch (e) {
      debugPrint('Could not restore download jobs: $e');
    }
  }

  /// Checks permissions and storage, then adds the download to the queue.
  /// Returns the job key. Completion is reported through
  /// [DownloadsProvider] and [DownloadsManager].
  Future<String> startDownload(
    BuildContext context,
    String url,
    String title,
    Contentclass content,
    String quality, {
    int? episodeNumber,
    int? seasonNumber,
    Map<String, String>? headers,
  }) async {
    if (url.isEmpty) throw 'No downloadable stream found';
    await DownloadsManager.instance.init();

    final key = DownloadsManager.keyFor(content.id,
        season: seasonNumber, episode: episodeNumber);
    if (DownloadsManager.instance.hasDownload(content.id,
        seasonNumber: seasonNumber, episodeNumber: episodeNumber)) {
      throw 'Already downloaded';
    }
    if (_active?.job.key == key || _queue.contains(key)) {
      throw 'Already in the download queue';
    }

    if (!await _checkNetworkAllowed()) {
      throw 'Wi-Fi only downloads are enabled. Connect to Wi-Fi or change '
          'this in Settings › Downloads.';
    }

    // Make sure we can write somewhere before queueing.
    if (!context.mounted) throw 'Cancelled';
    await _ensureWritableOutputDir(context);
    await _requestNotificationPermission();

    final job = DownloadJob(
      contentId: content.id,
      title: content.title,
      poster: content.poster,
      type: content.type,
      url: url,
      quality: quality,
      headers: headers ?? const {},
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
    );
    await _enqueue(job);
    return key;
  }

  /// Backwards compatible alias.
  Future<String> initialDownload(
    BuildContext context,
    String url,
    String title,
    Contentclass content,
    String quality, {
    int? episodeNumber,
    int? seasonNumber,
    Map<String, String>? headers,
  }) =>
      startDownload(context, url, title, content, quality,
          episodeNumber: episodeNumber,
          seasonNumber: seasonNumber,
          headers: headers);

  /// Pauses [key] (or the running download). Finished segments are kept.
  Future<void> pauseDownload([String? key]) async {
    final active = _active;
    if (active != null && (key == null || active.job.key == key)) {
      active.pauseRequested = true;
      active.cancelToken.cancel('paused');
      return;
    }
    if (key != null && _queue.remove(key)) {
      await _setJobStatus(key, DownloadStatus.paused);
    }
  }

  /// Resumes [key], or the first paused/failed download.
  Future<void> resumeDownload([String? key]) async {
    await DownloadsManager.instance.init();
    final job = key != null
        ? DownloadsManager.instance.getJob(key)
        : DownloadsManager.instance.getPendingJobs().firstOrNull;
    if (job == null) return;
    if (_active?.job.key == job.key || _queue.contains(job.key)) return;
    if (!await _checkNetworkAllowed()) {
      _report('Wi-Fi only downloads are enabled');
      return;
    }
    job.status = DownloadStatus.queued;
    job.error = null;
    await _enqueue(job);
  }

  /// Cancels [key] (or the running download) and deletes partial data.
  Future<void> cancelDownload([String? key]) async {
    final active = _active;
    final targetKey = key ?? active?.job.key;
    if (targetKey == null) return;

    if (active != null && active.job.key == targetKey) {
      active.cancelRequested = true;
      active.cancelToken.cancel('cancelled');
      return; // the running task cleans up after itself
    }
    _queue.remove(targetKey);
    await _discardJob(targetKey);
  }

  /// Cancels everything.
  Future<void> cancelAll() async {
    for (final key in List<String>.from(_queue)) {
      await cancelDownload(key);
    }
    for (final job in DownloadsManager.instance.getJobs()) {
      if (_active?.job.key != job.key) await _discardJob(job.key);
    }
    if (_active != null) await cancelDownload(_active!.job.key);
  }

  void dispose() {}

  // ---------------------------------------------------------------------
  // Queue
  // ---------------------------------------------------------------------

  Future<void> _enqueue(DownloadJob job) async {
    job.status = DownloadStatus.queued;
    await DownloadsManager.instance.saveJob(job);
    _queue.add(job.key);
    DownloadsProvider.instance.update(DownloadProgress.fromJob(job));
    _pump();
  }

  void _pump() {
    if (_active != null || _queue.isEmpty) {
      if (_active == null && _queue.isEmpty) _onQueueIdle();
      return;
    }
    final key = _queue.removeAt(0);
    final job = DownloadsManager.instance.getJob(key);
    if (job == null) {
      _pump();
      return;
    }
    _run(job);
  }

  void _onQueueIdle() {
    _ticker?.cancel();
    _ticker = null;
    BackgroundDownloadService.instance.stop();
  }

  Future<void> _run(DownloadJob job) async {
    final task = _ActiveTask(job);
    _active = task;
    BackgroundDownloadService.instance.start();
    _startTicker();
    _publish(task, status: DownloadStatus.preparing);

    final tempDir = await _jobTempDir(job.key);
    try {
      String outputPath;
      if (_looksLikeDirectFile(job.url)) {
        outputPath = await _downloadDirect(task, tempDir);
      } else {
        outputPath = await _downloadHls(task, tempDir);
      }

      final content = Contentclass(
        id: job.contentId,
        backdrop: '',
        title: job.title,
        language: '',
        genres: const [],
        type: job.type,
        description: '',
        poster: job.poster,
      );
      await DownloadsManager.instance.addDownload(
        content,
        outputPath,
        job.quality,
        episodeNumber: job.episodeNumber,
        seasonNumber: job.seasonNumber,
      );
      await DownloadsManager.instance.removeJob(job.key);
      await _deleteDir(tempDir);
      DownloadsProvider.instance.removeKey(job.key);
      onProgressCallback?.call(1);
      await _showResultNotification(job, success: true, filePath: outputPath);
    } on _StopSignal catch (signal) {
      if (signal.cancelled) {
        await _discardJob(job.key);
      } else {
        job
          ..status = DownloadStatus.paused
          ..progress = task.progress;
        await DownloadsManager.instance.saveJob(job);
        DownloadsProvider.instance.update(DownloadProgress.fromJob(job));
      }
      await _cancelProgressNotification();
    } catch (e, stack) {
      debugPrint('Download failed: $e\n$stack');
      final message = _friendlyError(e);
      job
        ..status = DownloadStatus.error
        ..progress = task.progress
        ..error = message;
      await DownloadsManager.instance.saveJob(job);
      DownloadsProvider.instance.update(DownloadProgress.fromJob(job));
      _report('Download failed: $message');
      await _showResultNotification(job, success: false, error: message);
    } finally {
      _active = null;
      _pump();
    }
  }

  // ---------------------------------------------------------------------
  // Direct file (MP4)
  // ---------------------------------------------------------------------

  bool _looksLikeDirectFile(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    return path.endsWith('.mp4') ||
        path.endsWith('.mkv') ||
        path.endsWith('.webm') ||
        path.endsWith('.m4v');
  }

  Future<String> _downloadDirect(_ActiveTask task, Directory tempDir) async {
    final job = task.job;
    final partFile = File('${tempDir.path}/direct.part');
    var existing = await partFile.exists() ? await partFile.length() : 0;

    task.totalSegments = 1;
    _publish(task, status: DownloadStatus.downloading);

    final response = await _dio.get<ResponseBody>(
      job.url,
      cancelToken: task.cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: {
          ..._headersFor(job),
          if (existing > 0) 'Range': 'bytes=$existing-',
        },
        validateStatus: (s) => s != null && s < 400,
      ),
    ).catchError((Object e) => _rethrowStop(task, e));

    // Server ignored the range request – start over.
    if (existing > 0 && response.statusCode != 206) {
      existing = 0;
      await partFile.writeAsBytes(const [], flush: true);
    }
    final contentLength =
        int.tryParse(response.headers.value('content-length') ?? '') ?? -1;
    final total = contentLength > 0 ? contentLength + existing : -1;

    final sink = partFile.openWrite(
        mode: existing > 0 ? FileMode.append : FileMode.write);
    var received = existing;
    try {
      await for (final chunk in response.data!.stream) {
        task.checkStop();
        sink.add(chunk);
        received += chunk.length;
        task.bytesSinceTick += chunk.length;
        task.totalBytes = received;
        if (total > 0) task.progress = received / total;
      }
    } catch (e) {
      await sink.close();
      _rethrowStop(task, e);
    }
    await sink.close();
    task.checkStop();

    task.status = DownloadStatus.merging;
    _publish(task);
    return _moveToOutput(partFile, job, '.mp4');
  }

  // ---------------------------------------------------------------------
  // HLS
  // ---------------------------------------------------------------------

  Future<String> _downloadHls(_ActiveTask task, Directory tempDir) async {
    final job = task.job;
    final playlist = await _loadMediaPlaylist(task);
    if (playlist.segments.isEmpty) {
      throw 'The stream playlist has no segments';
    }

    final segments = playlist.segments;
    task.totalSegments = segments.length;
    task.doneSegments = segments
        .asMap()
        .keys
        .where((i) => File(_segmentPath(tempDir, i)).existsSync())
        .length;
    task.progress = task.doneSegments / task.totalSegments;
    _publish(task, status: DownloadStatus.downloading);

    // Init segment for fMP4 streams.
    File? initFile;
    if (playlist.initSegmentUrl != null) {
      initFile = File('${tempDir.path}/init.mp4');
      if (!await initFile.exists()) {
        final bytes = await _fetchBytes(task, playlist.initSegmentUrl!);
        await _writeAtomically(initFile, bytes);
      }
    }

    final keyCache = <String, Future<Uint8List>>{};
    var nextIndex = 0;
    Object? failure;
    final workers = SettingsService.instance.parallelSegments;

    Future<void> worker() async {
      try {
        await _segmentWorker(task, tempDir, segments, keyCache, () {
          if (failure != null) return null;
          final i = nextIndex++;
          return i < segments.length ? i : null;
        });
      } catch (e) {
        failure ??= e;
      }
    }

    await Future.wait(List.generate(workers, (_) => worker()));
    if (failure != null) _rethrowStop(task, failure!);
    task.checkStop();

    // Merge segments (streamed – never loads the whole video in memory).
    task.status = DownloadStatus.merging;
    _publish(task);
    final merged = File('${tempDir.path}/merged.part');
    final sink = merged.openWrite();
    try {
      if (initFile != null) await sink.addStream(initFile.openRead());
      for (var i = 0; i < segments.length; i++) {
        task.checkStop();
        final file = File(_segmentPath(tempDir, i));
        if (!await file.exists()) throw 'Segment $i is missing';
        await sink.addStream(file.openRead());
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    return _moveToOutput(merged, job, '.mp4');
  }

  Future<void> _segmentWorker(
    _ActiveTask task,
    Directory tempDir,
    List<HlsSegment> segments,
    Map<String, Future<Uint8List>> keyCache,
    int? Function() nextIndex,
  ) async {
    while (true) {
      task.checkStop();
      final i = nextIndex();
      if (i == null) return;
      final file = File(_segmentPath(tempDir, i));
      if (await file.exists()) continue;

      final segment = segments[i];
      var bytes = await _fetchBytes(task, segment.url, countBytes: true);
      final key = segment.key;
      if (key != null && key.method == 'AES-128' && key.uri != null) {
        final keyBytes =
            await (keyCache[key.uri!] ??= _fetchBytes(task, key.uri!));
        bytes = HlsParser.decryptAes128(
            bytes, keyBytes, key.iv ?? HlsParser.ivFromSequence(segment.sequence));
      }
      await _writeAtomically(file, bytes);
      task.doneSegments++;
      task.progress = task.doneSegments / task.totalSegments;
    }
  }

  String _segmentPath(Directory dir, int index) =>
      '${dir.path}/seg_${index.toString().padLeft(5, '0')}.ts';

  Future<HlsPlaylist> _loadMediaPlaylist(_ActiveTask task) async {
    final job = task.job;
    var url = job.url;
    var text = await _fetchText(task, url);
    if (!text.contains('#EXTM3U')) {
      throw 'The stream is not a valid HLS playlist';
    }

    // Master playlist → choose a variant.
    if (text.contains('#EXT-X-STREAM-INF')) {
      final variants = HlsParser.parseVariants(text, url);
      if (variants.isEmpty) throw 'No playable variants found';
      final variant = HlsParser.pickVariant(variants, job.quality,
          preferLowest: SettingsService.instance.downloadQuality == 'lowest');
      url = variant.url;
      text = await _fetchText(task, url);
    }
    return HlsParser.parseMediaPlaylist(text, url);
  }

  // ---------------------------------------------------------------------
  // Networking helpers
  // ---------------------------------------------------------------------

  Map<String, String> _headersFor(DownloadJob job) => {
        'user-agent': _defaultUserAgent,
        'accept': '*/*',
        for (final header in job.headers.entries)
          header.key.toLowerCase(): header.value,
      };

  Future<String> _fetchText(_ActiveTask task, String url) async {
    final bytes = await _fetchBytes(task, url);
    return String.fromCharCodes(bytes);
  }

  Future<Uint8List> _fetchBytes(_ActiveTask task, String url,
      {bool countBytes = false, int retries = 4}) async {
    Object? lastError;
    for (var attempt = 0; attempt < retries; attempt++) {
      task.checkStop();
      var lastReceived = 0;
      try {
        final response = await _dio.get<List<int>>(
          url,
          cancelToken: task.cancelToken,
          options: Options(
            responseType: ResponseType.bytes,
            headers: _headersFor(task.job),
          ),
          onReceiveProgress: countBytes
              ? (received, _) {
                  final delta = received - lastReceived;
                  lastReceived = received;
                  if (delta > 0) {
                    task.bytesSinceTick += delta;
                    task.totalBytes += delta;
                  }
                }
              : null,
        );
        final data = response.data;
        if (data == null || data.isEmpty) throw 'Empty response';
        return data is Uint8List ? data : Uint8List.fromList(data);
      } catch (e) {
        _throwIfStopped(task, e);
        lastError = e;
        if (e is DioException) {
          final code = e.response?.statusCode;
          // Client errors other than rate limiting won't fix themselves.
          if (code != null && code >= 400 && code < 500 && code != 429) {
            break;
          }
        }
        await Future.delayed(Duration(milliseconds: 800 * (attempt + 1)));
      }
    }
    throw lastError ?? 'Network error';
  }

  /// Throws a stop signal if [e] was caused by pause/cancel; otherwise
  /// returns so the caller can retry.
  void _throwIfStopped(_ActiveTask task, Object e) {
    if (e is _StopSignal) throw e;
    if (task.cancelRequested) throw const _StopSignal(true);
    if (task.pauseRequested) throw const _StopSignal(false);
    if (e is DioException && e.type == DioExceptionType.cancel) {
      throw const _StopSignal(false);
    }
  }

  /// Converts Dio cancellation into a pause/cancel signal, or rethrows.
  Never _rethrowStop(_ActiveTask task, Object e) {
    if (e is _StopSignal) throw e;
    if (task.cancelRequested) throw const _StopSignal(true);
    if (task.pauseRequested) throw const _StopSignal(false);
    if (e is DioException && e.type == DioExceptionType.cancel) {
      throw const _StopSignal(false);
    }
    throw e;
  }

  Future<bool> _checkNetworkAllowed() async {
    if (!SettingsService.instance.downloadWifiOnly) return true;
    try {
      final dynamic result = await Connectivity().checkConnectivity();
      final List<dynamic> list = result is List ? result : [result];
      return list.contains(ConnectivityResult.wifi) ||
          list.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return true;
    }
  }

  // ---------------------------------------------------------------------
  // Files
  // ---------------------------------------------------------------------

  Future<Directory> _jobTempDir(String key) async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/download_tmp/$key');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _deleteDir(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      debugPrint('Could not delete ${dir.path}: $e');
    }
  }

  Future<void> _discardJob(String key) async {
    try {
      await _deleteDir(await _jobTempDir(key));
    } catch (_) {}
    await DownloadsManager.instance.removeJob(key);
    DownloadsProvider.instance.removeKey(key);
    await _cancelProgressNotification();
  }

  Future<void> _setJobStatus(String key, String status) async {
    final job = DownloadsManager.instance.getJob(key);
    if (job == null) return;
    job.status = status;
    await DownloadsManager.instance.saveJob(job);
    DownloadsProvider.instance.update(DownloadProgress.fromJob(job));
  }

  Future<void> _writeAtomically(File file, List<int> bytes) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  }

  String _sanitize(String name) => name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  String _fileNameFor(DownloadJob job, String extension) {
    final base = _sanitize(job.title).isEmpty ? 'video' : _sanitize(job.title);
    final quality = job.quality.isEmpty || job.quality == 'Auto'
        ? ''
        : ' [${job.quality.replaceAll(RegExp(r'p$'), '')}p]';
    final episode = job.isEpisode
        ? ' S${job.seasonNumber.toString().padLeft(2, '0')}E${job.episodeNumber.toString().padLeft(2, '0')}'
        : '';
    return '$base$episode$quality$extension';
  }

  /// Moves the finished temp file into the download folder. Falls back to
  /// copy+delete across file systems and to app storage if the chosen folder
  /// isn't writable.
  Future<String> _moveToOutput(
      File source, DownloadJob job, String extension) async {
    var dirPath = await _resolveOutputDirSilently();
    if (job.isEpisode) {
      final showDir = Directory('$dirPath/${_sanitize(job.title)}');
      try {
        if (!await showDir.exists()) await showDir.create(recursive: true);
        dirPath = showDir.path;
      } catch (_) {}
    }

    final name = _fileNameFor(job, extension);
    var target = File('$dirPath/$name');
    var counter = 1;
    while (await target.exists()) {
      final dot = name.lastIndexOf('.');
      target = File(
          '$dirPath/${name.substring(0, dot)} ($counter)${name.substring(dot)}');
      counter++;
    }

    try {
      await source.rename(target.path);
    } on FileSystemException {
      await source.copy(target.path);
      await source.delete();
    }
    return target.path;
  }

  Future<bool> _isWritable(String path) async {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) await dir.create(recursive: true);
      final probe = File(
          '${dir.path}/.moviedex_probe_${DateTime.now().microsecondsSinceEpoch}');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String> _resolveOutputDirSilently() async {
    final path = await SettingsService.instance.downloadPath;
    if (await _isWritable(path)) return path;
    final fallback = await SettingsService.appStorageDownloadPath();
    if (fallback != null && await _isWritable(fallback)) return fallback;
    throw 'The download folder is not writable';
  }

  /// Ensures the download folder is writable, asking for storage permission
  /// only when it is actually needed and falling back to app storage.
  Future<void> _ensureWritableOutputDir(BuildContext context) async {
    final path = await SettingsService.instance.downloadPath;
    if (await _isWritable(path)) return;

    if (!kIsWeb && Platform.isAndroid) {
      var sdk = 30;
      try {
        sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      } catch (_) {}

      if (context.mounted) {
        final proceed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Storage access needed'),
                content: Text(
                  'MovieDex can\'t write to "$path".\n\n'
                  'Grant storage access, or MovieDex will save downloads in '
                  'its own app folder instead.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Use app folder'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Grant access'),
                  ),
                ],
              ),
            ) ??
            false;
        if (proceed) {
          try {
            if (sdk >= 30) {
              await Permission.manageExternalStorage.request();
            } else {
              await Permission.storage.request();
            }
          } catch (e) {
            debugPrint('Permission request failed: $e');
          }
          if (await _isWritable(path)) return;
        }
      }
    }

    final fallback = await SettingsService.appStorageDownloadPath();
    if (fallback != null && await _isWritable(fallback)) {
      await SettingsService.instance.setDownloadPath(fallback);
      return;
    }
    throw 'No writable download folder available';
  }

  // ---------------------------------------------------------------------
  // Progress & notifications
  // ---------------------------------------------------------------------

  void _startTicker() {
    _ticker?.cancel();
    var pingCounter = 0;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final task = _active;
      if (task == null) return;
      // Exponential moving average for a stable speed readout.
      final instant = task.bytesSinceTick.toDouble();
      task.bytesSinceTick = 0;
      task.speedBytesPerSec = task.speedBytesPerSec == 0
          ? instant
          : task.speedBytesPerSec * 0.7 + instant * 0.3;
      _publish(task);
      if (++pingCounter % 30 == 0) BackgroundDownloadService.instance.ping();
    });
  }

  Duration? _eta(_ActiveTask task) {
    if (task.speedBytesPerSec <= 0 || task.progress <= 0) return null;
    if (task.totalSegments > 1 && task.doneSegments > 0) {
      final avg = task.totalBytes / task.doneSegments.clamp(1, 1 << 30);
      final remaining = (task.totalSegments - task.doneSegments) * avg;
      return Duration(seconds: (remaining / task.speedBytesPerSec).round());
    }
    if (task.progress > 0 && task.progress < 1) {
      final total = task.totalBytes / task.progress;
      return Duration(
          seconds:
              ((total - task.totalBytes) / task.speedBytesPerSec).round());
    }
    return null;
  }

  void _publish(_ActiveTask task, {String? status}) {
    if (status != null) task.status = status;
    final job = task.job;
    final progress = DownloadProgress(
      key: job.key,
      contentId: job.contentId,
      seasonNumber: job.seasonNumber,
      episodeNumber: job.episodeNumber,
      progress: task.progress,
      status: task.status,
      title: job.title,
      poster: job.poster,
      quality: job.quality,
      speed: task.speedBytesPerSec / (1024 * 1024),
      timeRemaining: _eta(task),
    );
    DownloadsProvider.instance.update(progress);
    onProgressCallback?.call(task.progress);
    _showProgressNotification(job, task);
  }

  void _report(String message) {
    try {
      onError?.call(message);
    } catch (_) {}
  }

  Future<bool> _ensureNotifications() async {
    if (_notificationsReady) return true;
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
      return false;
    }
    try {
      await _notifications.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/launcher_icon'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      final android = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        BackgroundDownloadService.channelId,
        BackgroundDownloadService.channelName,
        description: 'Shows download progress',
        importance: Importance.low,
        enableVibration: false,
        playSound: false,
      ));
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        'downloads_complete',
        'Completed Downloads',
        description: 'Download finished or failed',
        importance: Importance.high,
      ));
      _notificationsReady = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
    return _notificationsReady;
  }

  Future<void> _requestNotificationPermission() async {
    if (!SettingsService.instance.downloadNotifications) return;
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }
    } catch (_) {}
  }

  Future<void> _showProgressNotification(
      DownloadJob job, _ActiveTask task) async {
    if (!SettingsService.instance.downloadNotifications) return;
    final now = DateTime.now();
    if (now.difference(_lastNotification) < const Duration(seconds: 1)) {
      return;
    }
    _lastNotification = now;
    if (!await _ensureNotifications()) return;
    final percent = (task.progress * 100).clamp(0, 100).toInt();
    final body = task.status == DownloadStatus.merging
        ? 'Finishing…'
        : task.status == DownloadStatus.preparing
            ? 'Preparing…'
            : '$percent%  •  ${(task.speedBytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s'
                '${_queue.isNotEmpty ? '  •  ${_queue.length} queued' : ''}';
    try {
      await _notifications.show(
        _progressNotificationId,
        job.displayTitle,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            BackgroundDownloadService.channelId,
            BackgroundDownloadService.channelName,
            importance: Importance.low,
            priority: Priority.low,
            onlyAlertOnce: true,
            showProgress: true,
            maxProgress: 100,
            progress: percent,
            indeterminate: task.status != DownloadStatus.downloading,
            ongoing: true,
            autoCancel: false,
            icon: '@mipmap/launcher_icon',
          ),
        ),
      );
    } catch (e) {
      debugPrint('Progress notification failed: $e');
    }
  }

  Future<void> _cancelProgressNotification() async {
    if (!_notificationsReady) return;
    try {
      await _notifications.cancel(_progressNotificationId);
    } catch (_) {}
  }

  Future<void> _showResultNotification(DownloadJob job,
      {required bool success, String? filePath, String? error}) async {
    await _cancelProgressNotification();
    if (!SettingsService.instance.downloadNotifications) return;
    if (!await _ensureNotifications()) return;
    try {
      await _notifications.show(
        _resultNotificationBase + (job.key.hashCode & 0xffff),
        success ? 'Download complete' : 'Download failed',
        success ? job.displayTitle : '${job.displayTitle}: $error',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'downloads_complete',
            'Completed Downloads',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/launcher_icon',
          ),
        ),
        payload: filePath,
      );
    } catch (e) {
      debugPrint('Result notification failed: $e');
    }
  }

  String _friendlyError(Object e) {
    if (e is DioException) {
      final code = e.response?.statusCode;
      if (code == 403 || code == 401) {
        return 'The server refused the request (HTTP $code). The stream link '
            'may have expired – try another server.';
      }
      if (code == 404) return 'The stream was not found (HTTP 404)';
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
          return 'The connection timed out';
        case DioExceptionType.connectionError:
          return 'No internet connection';
        default:
          return e.message ?? 'Network error';
      }
    }
    if (e is FileSystemException) {
      return 'Storage error: ${e.osError?.message ?? e.message}';
    }
    return e.toString();
  }
}
