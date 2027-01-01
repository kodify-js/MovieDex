/**
 * MovieDex Video Player Component
 * 
 * Advanced video player with features:
 * - Multi-source video playback
 * - Quality selection (Auto, 1080p, 720p, etc.)
 * - Multiple audio tracks support
 * - Playback speed control
 * - Picture-in-picture mode
 * - Double-tap seeking
 * - Pinch-to-zoom
 * - Auto-play next episode
 * - Watch history tracking
 * - Proxy support for region-locked content
 * - Custom controls overlay
 * 
 * Part of MovieDex - MIT Licensed
 * Copyright (c) 2024 MovieDex Contributors
 */

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/class/server_class.dart';
import 'package:moviedex/api/class/source_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/components/episode_list_player.dart';
import 'package:moviedex/pages/embed_player_page.dart';
import 'package:moviedex/pages/local_player_page.dart'
    show PlayerControls, PlayerHud;
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/components/next_episode_button.dart';
import 'package:moviedex/services/m3u_playlist.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/system_media_playback.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:moviedex/widgets/player_keyboard.dart';
import 'package:moviedex/widgets/player_tap_area.dart';
import '../api/class/subtitle_class.dart';
import '../services/subtitle_service.dart';
import '../widgets/player_waiting.dart';
import '../widgets/motion.dart';

// Add window_manager import for desktop platforms
import 'package:window_manager/window_manager.dart';

/// Advanced video player supporting multiple sources and features
class ContentPlayer extends StatefulWidget {
  /// Content metadata
  final Contentclass data;

  /// Available video streams
  final List<StreamClass> streams;

  /// Content type (movie/tv)
  final String contentType;

  /// Current episode number for TV shows
  final int? currentEpisode;
  final int? currentSeason;
  final bool resumeFromProgress;

  /// Content title
  final String title;

  /// Episode list for TV shows
  final List<Episode>? episodes;

  /// Callback when episode is selected
  final ValueChanged<Episode>? onEpisodeSelected;
  final Episode? nextEpisode;
  final Episode? previousEpisode;

  final List<SubtitleClass>? subtitles;

  final List<ServerClass> servers;
  final Function(int)? onServerChanged;
  final Function(int)? onActiveServerReset;
  final ValueChanged<int>? onPlaybackReady;
  final int currentServerIndex;

  /// Where to start instead of the saved position.
  final Duration? startPosition;

  /// Continues in the web player from the given position.
  final ValueChanged<Duration?>? onUseWebPlayer;

  const ContentPlayer({
    super.key,
    required this.data,
    required this.streams,
    required this.contentType,
    this.currentEpisode,
    this.currentSeason,
    this.resumeFromProgress = false,
    required this.title,
    this.episodes,
    this.onEpisodeSelected,
    this.nextEpisode,
    this.previousEpisode,
    this.subtitles,
    required this.servers,
    this.onServerChanged,
    this.onActiveServerReset,
    this.onPlaybackReady,
    required this.currentServerIndex,
    this.startPosition,
    this.onUseWebPlayer,
  });

  @override
  State<ContentPlayer> createState() => _ContentPlayerState();
}

class _ContentPlayerState extends State<ContentPlayer>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // Add WidgetsBindingObserver mixin
  // Controller and state variables
  VideoPlayerController? _controller;
  final _systemMedia = SystemMediaPlayback();
  int _playbackRequest = 0;
  Timer? _hideTimer;
  bool _isPlaying = false;
  bool _isCountrollesVisible = true;
  bool _isFullScreen = false;
  bool _isSettingsVisible = false;
  bool _isEpisodesVisible = false;
  bool _isBuffering = false;
  String _currentQuality = 'Auto';
  String _currentLanguage = 'original';
  String _settingsPage = 'main';
  Duration? _duration;
  Duration? _position;
  Duration? _lastSavedPosition;
  bool _canSaveProgress = false;
  bool _hasStartedPlayback = false;

  /// Don't start by itself once loaded: the web player took over meanwhile.
  bool _holdPlayback = false;
  bool _historyRecorded = false;
  var _progress = 0.0;
  var _bufferingProgress = 0.0;
  List settingElements = [
    "Quality",
    "Language",
    "Speed",
    "Subtitles",
    "Servers"
  ];
  bool _showForwardIndicator = false;
  bool _showRewindIndicator = false;
  late AnimationController _seekAnimationController;
  late Animation<double> _seekIconAnimation;
  late Animation<double> _seekTextAnimation;
  bool _isDraggingSlider = false;

  // Where the latest unfinished seek is heading; quick seeks add up from here.
  Duration? _seekTarget;

  // Add these new variables
  int _consecutiveTaps = 0;
  Timer? _consecutiveTapTimer;

  // Add new variables for playback speed
  double _playbackSpeed = 1.0;
  final List<Map<String, dynamic>> _speedOptions = [
    {'label': '0.25x', 'value': 0.25},
    {'label': '0.5x', 'value': 0.5},
    {'label': '0.75x', 'value': 0.75},
    {'label': 'Normal', 'value': 1.0},
    {'label': '1.25x', 'value': 1.25},
    {'label': '1.5x', 'value': 1.5},
    {'label': '1.75x', 'value': 1.75},
    {'label': '2x', 'value': 2.0},
  ];

  // Add new variable for initialization state
  bool _isInitialized = false;

  // Add new animation controllers for double tap indicators
  late AnimationController _seekForwardAnimationController;
  late AnimationController _seekRewindAnimationController;
  late Animation<double> _seekForwardRotation;
  late Animation<double> _seekRewindRotation;

  //_settings
  late Box _settingsBox;
  bool _useCustomProxy = false;
  bool _autoPlayNext = true;
  bool _autoAdvanceDismissed = false;
  bool _nearEpisodeEnd = false;
  bool _completed = false;
  bool _appIsActive = true;
  bool _resumeOnForeground = false;
  bool _switchingEpisode = false;
  bool _useHardwareDecoding = true;
  String _defaultQuality = 'Auto';
  String _preferredLanguage = 'original';

  // Add lock state
  bool _isLocked = false;

  // Add new state variables
  SubtitleClass? _currentSubtitle;
  List<SubtitleEntry>? _subtitleEntries;
  String? _currentSubtitleText;
  bool _subtitlesEnabled = true;

  String? _currentPlaybackUrl; // Track current playback URL for reinitializing
  final Set<String> _failedPlaybackUrls = {};
  bool _loggedControllerError = false;

  // Add new variables for volume control
  double _volume = 1.0;
  bool _isMuted = false;

  /// Short feedback for a keyboard shortcut ("40%").
  ({IconData icon, String text, double? level})? _hud;
  Timer? _hudTimer;

  /// The track to restore when subtitles are turned back on.
  SubtitleClass? _lastSubtitle;

  final FocusNode _playerFocusNode = FocusNode();

  // Add flag to track if we're on a desktop platform
  bool _isDesktopPlatform = false;
  WindowListener? _windowListener;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isDesktopPlatform = switch (Theme.of(context).platform) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS =>
        true,
      _ => false,
    };
  }

  // Store pre-fullscreen window bounds
  Rect? _windowBoundsBeforeFullScreen;

  String getSourceOfQuality(StreamClass data) {
    final source = data.sources
        .where((source) => source.quality == _currentQuality)
        .toList();
    if (source.isEmpty) {
      _currentQuality = 'Auto';
      return data.url;
    } else {
      return source[0].url;
    }
  }

  int? get _playbackSeason =>
      widget.contentType == 'tv' ? widget.currentSeason ?? 1 : null;

  int? get _playbackEpisode =>
      widget.contentType == 'tv' ? widget.currentEpisode ?? 1 : null;

  Future<void> _savePlaybackProgress({bool flush = false}) async {
    final value = _controller?.value;
    if (!_canSaveProgress ||
        value == null ||
        !value.isInitialized ||
        value.duration <= Duration.zero ||
        SettingsService.instance.isIncognito) {
      return;
    }
    final position = value.position;
    final previous = _lastSavedPosition;
    if (position == previous ||
        (previous == null && position <= Duration.zero)) {
      if (flush) WatchHistoryService.instance.flushPendingProgressSync();
      return;
    }
    const saveInterval = Duration(seconds: 5);
    if (!flush &&
        (position - (previous ?? Duration.zero)).abs() < saveInterval) {
      return;
    }
    _lastSavedPosition = position;
    try {
      await WatchHistoryService.instance.savePlaybackProgress(
        widget.data,
        season: _playbackSeason,
        episode: _playbackEpisode,
        position: position,
        duration: value.duration,
        syncNow: flush,
      );
    } catch (e) {
      if (_lastSavedPosition == position) _lastSavedPosition = previous;
      debugPrint('Could not save playback progress: $e');
    }
  }

  Future<void> _recordWatchHistory() async {
    if (_historyRecorded || SettingsService.instance.isIncognito) return;
    _historyRecorded = true;
    try {
      await WatchHistoryService.instance.addToHistory(widget.data);
    } catch (e) {
      _historyRecorded = false;
      debugPrint('Could not save watch history: $e');
    }
  }

  void _onControllerUpdate() {
    final value = _controller?.value;
    if (!mounted || value == null) return;
    if (value.hasError && !_loggedControllerError) {
      _loggedControllerError = true;
      _logPlayback(
          'Playback error ${_playbackErrorDetails(value.errorDescription ?? '')}');
    }
    if (!value.isInitialized || !_canSaveProgress || _isDraggingSlider) return;

    final duration = value.duration;
    final position = value.position;
    final completed = value.isCompleted;
    final nearEnd =
        NextEpisodeButton.shouldOffer(position, duration, completed: completed);
    final buffered = value.buffered.isNotEmpty && duration > Duration.zero
        ? (value.buffered.last.end.inMilliseconds / duration.inMilliseconds)
            .clamp(0.0, 1.0)
        : 0.0;
    final subtitle = _subtitlesEnabled
        ? _subtitleEntries
            ?.where((entry) => position >= entry.start && position < entry.end)
            .firstOrNull
            ?.text
        : null;

    unawaited(_savePlaybackProgress(
        flush: (_isPlaying && !value.isPlaying) || completed));
    if (position.inSeconds >= 30) unawaited(_recordWatchHistory());

    final moved = (position - (_position ?? Duration.zero)).abs() >=
        const Duration(milliseconds: 250);
    if (moved ||
        duration != _duration ||
        value.isPlaying != _isPlaying ||
        value.isBuffering != _isBuffering ||
        (buffered - _bufferingProgress).abs() >= 0.01 ||
        subtitle != _currentSubtitleText ||
        nearEnd != _nearEpisodeEnd ||
        completed != _completed) {
      setState(() {
        _duration = duration;
        _position = position;
        _isPlaying = value.isPlaying;
        _isBuffering = value.isBuffering;
        _progress = duration > Duration.zero
            ? (position.inMilliseconds / duration.inMilliseconds)
                .clamp(0.0, 1.0)
            : 0.0;
        _bufferingProgress = buffered;
        _currentSubtitleText = subtitle;
        _nearEpisodeEnd = nearEnd;
        _completed = completed;
        if (!nearEnd) _autoAdvanceDismissed = false;
        if (completed && !_isLocked) _isCountrollesVisible = true;
      });
    }
  }

  Future<void> _saveSetting(String key, dynamic value) async {
    await _settingsBox.put(key, value);
  }

  Future<void> _initSettings() async {
    _settingsBox = await HiveHelper.openBox('settings');
    _defaultQuality = _settingsBox.get('defaultQuality', defaultValue: 'Auto');
    _preferredLanguage =
        _settingsBox.get('preferredLanguage', defaultValue: 'original');
    _useCustomProxy = _settingsBox.get('useCustomProxy', defaultValue: false);
    _autoPlayNext = SettingsService.instance.isAutoPlayNext;
    _useHardwareDecoding =
        _settingsBox.get('useHardwareDecoding', defaultValue: true);
    // Start at the user's default speed (applied once the controller is ready).
    _playbackSpeed = SettingsService.instance.defaultPlaybackSpeed;
  }

  /// Seconds skipped by double-tap, arrow keys and the skip buttons.
  int get _seekSeconds => SettingsService.instance.seekDuration;

  IconData _seekIcon({required bool forward}) {
    switch (_seekSeconds) {
      case 5:
        return forward ? Icons.forward_5_rounded : Icons.replay_5_rounded;
      case 10:
        return forward ? Icons.forward_10_rounded : Icons.replay_10_rounded;
      case 30:
        return forward ? Icons.forward_30_rounded : Icons.replay_30_rounded;
      default:
        return forward ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded;
    }
  }

  /// Keeps the screen awake only when enabled in Settings.
  void _enableWakelock() {
    if (SettingsService.instance.keepScreenOn) {
      WakelockPlus.enable();
    }
  }

  void _tryUsePreferredLanguage() {
    if (_preferredLanguage != 'original' && widget.streams.isNotEmpty) {
      // Look for streams with preferred language
      final preferredStreams = widget.streams
          .where((stream) => stream.language == _preferredLanguage)
          .toList();
      if (preferredStreams.isNotEmpty) {
        _currentLanguage = _preferredLanguage;
      } else {
        // Fallback to default language if preferred not available
        _currentLanguage = widget.streams[0].language;
      }
    } else {
      // Use first available language if no preference
      _currentLanguage =
          widget.streams.isNotEmpty ? widget.streams[0].language : 'original';
    }
  }

  void _tryUsePreferredSubtitle() {
    // Subtitles are off by default when disabled in Settings (the user can
    // still pick a track from the player menu).
    if (!SettingsService.instance.subtitlesEnabled) return;
    if (widget.subtitles != null && widget.subtitles!.isNotEmpty) {
      final preferredSubtitleLanguage =
          _settingsBox.get('preferredSubtitleLanguage', defaultValue: null);

      if (preferredSubtitleLanguage != null) {
        final preferredSubtitles = widget.subtitles!
            .where((subtitle) => subtitle.language == preferredSubtitleLanguage)
            .toList();
        if (preferredSubtitles.isNotEmpty) {
          _currentSubtitle = preferredSubtitles.first;
        } else {
          _currentSubtitle = widget.subtitles!.first;
        }
      } else {
        _currentSubtitle = widget.subtitles!.first;
      }

      _loadSubtitles();
    }
  }

  Future<void> _initializeVideoPlayer(String url,
      {Duration? startPosition}) async {
    final request = ++_playbackRequest;
    // Store the current URL for possible reinitialization
    _currentPlaybackUrl = url;
    _loggedControllerError = false;
    _canSaveProgress = false;
    final elapsed = Stopwatch()..start();
    try {
      bool hasUrl(StreamClass stream) =>
          stream.url == url ||
          stream.sources.any((source) => source.url == url);
      final stream = widget.streams.firstWhere(
        (stream) => stream.language == _currentLanguage && hasUrl(stream),
        orElse: () => widget.streams
            .firstWhere(hasUrl, orElse: () => widget.streams.first),
      );
      final headers = stream.headersFor(url);
      final uri = Uri.parse(url);
      final format =
          M3uPlaylist.hasExtension(uri) || stream.formatHint == VideoFormat.hls
              ? VideoFormat.hls
              : VideoFormat.other;
      _logPlayback('Initializing host=${uri.host} format=${format.name} '
          'originHeader=${headers.containsKey('origin')} '
          'refererHeader=${headers.containsKey('referer')}');
      // Normal initialization without proxy
      final controller = VideoPlayerController.networkUrl(
        uri,
        formatHint: format,
        httpHeaders: headers,
        videoPlayerOptions: VideoPlayerOptions(
          mixWithOthers: false,
          allowBackgroundPlayback: true, // Allow background buffering
        ),
      );
      final previous = _controller;
      _systemMedia.detach();
      setState(() {
        _controller = controller;
        _isInitialized = false;
        _seekTarget = null;
        _isDraggingSlider = false;
        _nearEpisodeEnd = false;
        _completed = false;
        _bufferingProgress = 0;
      });
      if (previous != null) {
        previous.removeListener(_onControllerUpdate);
        unawaited(previous.dispose());
      }
      // Set a longer timeout for initialization
      await controller.initialize().timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          throw TimeoutException('Video initialization timed out');
        },
      );

      if (!mounted || !identical(_controller, controller)) return;
      startPosition ??= _hasStartedPlayback ? _position : widget.startPosition;
      if (startPosition == null &&
          !_hasStartedPlayback &&
          (widget.resumeFromProgress ||
              SettingsService.instance.resumePlayback)) {
        startPosition = WatchHistoryService.instance.resumePosition(
          widget.data,
          season: _playbackSeason,
          episode: _playbackEpisode,
        );
      }
      if (startPosition != null && startPosition < controller.value.duration) {
        try {
          await controller.seekTo(startPosition);
        } catch (e) {
          debugPrint('Could not restore playback position: $e');
        }
      }

      if (mounted && identical(_controller, controller)) {
        _hasStartedPlayback = true;
        _canSaveProgress = true;
        _failedPlaybackUrls.clear();
        _logPlayback('Initialized in ${elapsed.elapsedMilliseconds}ms');
        widget.onPlaybackReady?.call(widget.currentServerIndex);
        _systemMedia.attach(
          controller,
          title: widget.title,
          poster: widget.data.poster,
          subtitle: _playbackEpisode == null
              ? null
              : 'Season $_playbackSeason, episode $_playbackEpisode',
          previous: _episodeAction(widget.previousEpisode),
          next: _episodeAction(widget.nextEpisode),
        );
        setState(() {
          _isInitialized = true;
          _duration = _controller!.value.duration;
          _position = _controller!.value.position;
          _controller!.addListener(_onControllerUpdate);
          if (_holdPlayback) {
            _holdPlayback = false;
          } else if (_appIsActive || SystemMediaPlayback.supported) {
            _controller!.play();
          } else {
            _resumeOnForeground = true;
          }

          // Set volume to match current state
          _controller!.setVolume(_isMuted ? 0.0 : _volume);

          // Set playback speed to match current state
          if (_playbackSpeed != 1.0) {
            _controller!.setPlaybackSpeed(_playbackSpeed);
          }
        });
      }
    } catch (e) {
      if (mounted && request == _playbackRequest) {
        final failed = _controller;
        _controller = null;
        _systemMedia.detach();
        if (failed != null) {
          failed.removeListener(_onControllerUpdate);
          unawaited(failed.dispose());
        }
        final reason = switch (e) {
          PlatformException() =>
            '${e.code} ${_playbackErrorDetails(e.message ?? '')}',
          TimeoutException() => 'timed out',
          _ => '${e.runtimeType}',
        };
        _logPlayback(
            'Initialization failed after ${elapsed.elapsedMilliseconds}ms '
            'host=${Uri.tryParse(url)?.host ?? 'unknown'} reason=$reason');
        _failedPlaybackUrls.add(url);
        // Handle playback error by trying alternative sources
        await _handlePlaybackError();
      }
    }
  }

  void _logPlayback(String message) {
    final index = widget.currentServerIndex;
    final server = index >= 0 && index < widget.servers.length
        ? widget.servers[index].name
        : 'unknown';
    debugPrint('[Player] server=$server track=$_currentLanguage '
        'quality=$_currentQuality $message');
  }

  String _playbackErrorDetails(String message) {
    // Native errors can contain signed stream URLs. Report only known diagnostics.
    final status = RegExp(
            r'(?:response code|status(?: code)?|HTTP(?:/\d(?:\.\d)?)?)\s*[:=]?\s*([45]\d{2})\b',
            caseSensitive: false)
        .firstMatch(message)
        ?.group(1);
    final lower = message.toLowerCase();
    return [
      if (status != null) 'HTTP $status',
      if (lower.contains('source error')) 'source error',
      if (lower.contains('decoder')) 'decoder error',
      if (lower.contains('unsupported')) 'unsupported media',
      if (lower.contains('timed out')) 'timed out',
      if (lower.contains('cleartext')) 'cleartext blocked',
    ].join(', ');
  }

  /// Handles playback errors by trying alternative sources in this order:
  /// 1. Try different quality of same language
  /// 2. Try different language if available
  /// 3. Try different server if available
  Future<void> _handlePlaybackError() async {
    // Check if Auto quality and try specific quality instead
    if (_currentQuality == 'Auto') {
      final currentStream = widget.streams
          .where((stream) => stream.language == _currentLanguage)
          .toList();

      final remainingSources = currentStream.isEmpty
          ? <SourceClass>[]
          : currentStream.first.sources
              .where((source) => !_failedPlaybackUrls.contains(source.url));
      if (remainingSources.isNotEmpty) {
        // Try first specific quality instead of Auto
        final sourceToTry = remainingSources.first;
        debugPrint(
            'Trying specific quality: ${sourceToTry.quality} instead of Auto');

        setState(() {
          _isBuffering = true;
          _currentQuality = sourceToTry.quality;
        });

        return _initializeVideoPlayer(sourceToTry.url)
            .catchError((_) => _tryNextLanguageOrServer());
      } else {
        return _tryNextLanguageOrServer();
      }
    } else {
      // Already using specific quality, try next language or server
      return _tryNextLanguageOrServer();
    }
  }

  /// Try next available language or server
  Future<void> _tryNextLanguageOrServer() async {
    // First try a different language if available
    final availableStreams = widget.streams.where((stream) =>
        stream.language != _currentLanguage &&
        !_failedPlaybackUrls.contains(stream.url));

    if (availableStreams.isNotEmpty) {
      final nextLanguageStream = availableStreams.first;
      _logPlayback('Trying next track ${nextLanguageStream.language}');

      setState(() {
        _isBuffering = true;
        _currentLanguage = nextLanguageStream.language;
        _currentQuality = 'Auto'; // Reset quality for new language
      });

      return _initializeVideoPlayer(nextLanguageStream.url)
          .catchError((_) => _tryNextServer());
    } else {
      _logPlayback('No untried playback tracks remain on this server');
      return _tryNextServer();
    }
  }

  /// Try next available server
  Future<void> _tryNextServer() async {
    final resetServer = widget.onActiveServerReset;
    if (resetServer != null) {
      for (final (index, server) in widget.servers.indexed) {
        if (index == widget.currentServerIndex ||
            server.status == ServerStatus.unavailable) {
          continue;
        }
        debugPrint('Trying next server: ${server.name}');

        // Show a notification to the user
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Playback error. Trying server: ${server.name}'),
            duration: Duration(seconds: 2),
          ),
        );

        await resetServer(index);
        return;
      }
    }

    // If we've tried everything, show error dialog
    _showPlaybackErrorDialog();
  }

  void _showPlaybackErrorDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Playback Error'),
        content: const Text(
          'Unable to play this content with current settings. '
          'Please try a different server, quality or check your connection.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void initPlayer() {
    _tryUsePreferredLanguage();
    StreamClass streamToUse;
    if (widget.streams.isNotEmpty) {
      final preferredStreams = widget.streams
          .where((stream) => stream.language == _currentLanguage)
          .toList();
      streamToUse = preferredStreams.isNotEmpty
          ? preferredStreams.first
          : widget.streams.first;
      _currentLanguage = streamToUse.language;
      // Try to use preferred quality if available
      List<SourceClass> sources = streamToUse.sources
          .where((e) => e.quality == _defaultQuality.replaceAll("p", ""))
          .toList();

      if (sources.isNotEmpty) {
        setState(() {
          _currentQuality = _defaultQuality.replaceAll("p", "");
        });
        _initializeVideoPlayer(sources.first.url);
      } else {
        // Fallback to Auto quality
        setState(() {
          _currentQuality = 'Auto';
        });
        _initializeVideoPlayer(streamToUse.url);
      }
    }

    // Load preferred subtitle if available
    _tryUsePreferredSubtitle();
  }

  @override
  void initState() {
    super.initState();
    // Register observer for app lifecycle changes
    WidgetsBinding.instance.addObserver(this);

    // Request focus when player is initialized
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _playerFocusNode.requestFocus();
      }
    });

    _enableWakelock();
    _initSettings().then((_) {
      if (mounted) initPlayer();
    });

    _startHideTimer();

    _seekAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _seekIconAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _seekAnimationController,
      curve: Curves.easeOut,
    ));

    _seekTextAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _seekAnimationController,
      curve: Curves.easeOut,
    ));

    // Initialize seek indicator animations
    _seekForwardAnimationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _seekRewindAnimationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    _seekForwardRotation = Tween(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _seekForwardAnimationController,
        curve: Curves.easeInOut,
      ),
    );
    _seekRewindRotation = Tween(begin: 0.0, end: -1.0).animate(
      CurvedAnimation(
        parent: _seekRewindAnimationController,
        curve: Curves.easeInOut,
      ),
    );

    // Initialize subtitles if available
    if (SettingsService.instance.subtitlesEnabled &&
        widget.subtitles != null &&
        widget.subtitles!.isNotEmpty) {
      _currentSubtitle = widget.subtitles!.first;
      _loadSubtitles();
    }

    // Initialize window manager for desktop platforms
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initWindowManager();
    });
  }

  Future<void> _initWindowManager() async {
    if (mounted && _isDesktopPlatform) {
      // Initialize window manager
      await windowManager.ensureInitialized();
      if (!mounted) return;

      final listener = _WindowListenerImpl(
        onEnterFullScreen: () {
          if (!_isFullScreen && mounted) {
            setState(() => _isFullScreen = true);
          }
        },
        onLeaveFullScreen: () {
          if (_isFullScreen && mounted) {
            setState(() => _isFullScreen = false);
          }
        },
      );
      _windowListener = listener;
      windowManager.addListener(listener);
    }
  }

  @override
  void dispose() {
    // Remove observer when disposing
    WidgetsBinding.instance.removeObserver(this);
    final windowListener = _windowListener;
    if (windowListener != null) windowManager.removeListener(windowListener);

    // Dispose of focus node
    _playerFocusNode.dispose();

    WakelockPlus.disable();
    unawaited(_savePlaybackProgress(flush: true));
    // Also record short videos that finish before the 30-second history point.
    if (_progress >= 0.9) {
      unawaited(_recordWatchHistory());
    }
    _seekAnimationController.dispose();
    _consecutiveTapTimer?.cancel();
    _systemMedia.detach();
    _controller?.dispose();
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _seekForwardAnimationController.dispose();
    _seekRewindAnimationController.dispose();

    // Exit fullscreen if active before disposing
    if (_isFullScreen && _isDesktopPlatform) {
      windowManager.setFullScreen(false).catchError((error) {
        debugPrint('Error exiting fullscreen on dispose: $error');
      });
    }

    super.dispose();
  }

  // Add this method to handle app lifecycle changes
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_appIsActive != active) setState(() => _appIsActive = active);
    if (state == AppLifecycleState.resumed) {
      // App is back in foreground
      if (_controller != null &&
          !_controller!.value.isInitialized &&
          _currentPlaybackUrl != null) {
        // Only reinitialize if the controller is no longer initialized
        // to avoid unnecessary video reloading
        _reinitializeVideoPlayer();
      } else if (_controller?.value.isInitialized == true &&
          _resumeOnForeground) {
        _resumeOnForeground = false;
        _controller!.play();
      }

      // Re-enable wakelock that might have been disabled in inactive state
      _enableWakelock();

      // Re-request focus for keyboard events
      _playerFocusNode.requestFocus();
    } else {
      unawaited(_savePlaybackProgress(flush: true));
      // Android keeps playing for its media controls. Other platforms pause.
      WakelockPlus.disable();
      if (SystemMediaPlayback.supported) return;
      if (_controller != null && _controller!.value.isInitialized) {
        if (_controller!.value.isPlaying) {
          _resumeOnForeground = true;
          _controller!.pause();
        }
      }
    }
  }

  // Create a separate method for reinitialization to simplify the code
  Future<void> _reinitializeVideoPlayer() async {
    if (!mounted || _currentPlaybackUrl == null) return;

    setState(() {
      _isBuffering = true;
    });

    try {
      await _initializeVideoPlayer(_currentPlaybackUrl!,
          startPosition: _position);
    } finally {
      if (mounted) {
        setState(() {
          _isBuffering = false;
        });
      }
    }
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isPlaying && !_isSettingsVisible && !_isEpisodesVisible) {
        setState(() {
          _isCountrollesVisible = false;
        });
      }
    });
  }

  void _cancelAndRestartHideTimer() {
    _hideTimer?.cancel();
    setState(() {
      _isCountrollesVisible = true;
    });
    _startHideTimer();
  }

  // Improved fullscreen toggle with better error handling
  void _toggleFullScreen() async {
    try {
      // For desktop platforms, use window_manager
      if (_isDesktopPlatform) {
        if (!_isFullScreen) {
          // Store current window bounds before going fullscreen
          _windowBoundsBeforeFullScreen = await windowManager.getBounds();

          // Enter fullscreen mode
          await windowManager.setFullScreen(true);
          setState(() => _isFullScreen = true);
        } else {
          // Exit fullscreen mode
          await windowManager.setFullScreen(false);

          // Restore previous window bounds if available
          if (_windowBoundsBeforeFullScreen != null) {
            try {
              await windowManager.setBounds(_windowBoundsBeforeFullScreen!);
            } catch (e) {
              debugPrint('Error restoring window bounds: $e');
            }
          }
          setState(() => _isFullScreen = false);
        }
      } else {
        // For mobile platforms, use the existing implementation
        setState(() {
          _isFullScreen = !_isFullScreen;

          if (_isFullScreen) {
            // Enter fullscreen mode - hide system UI
            SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

            // Set orientation for all platforms
            SystemChrome.setPreferredOrientations([
              DeviceOrientation.landscapeRight,
              DeviceOrientation.landscapeLeft,
            ]);
          } else {
            // Exit fullscreen mode - restore system UI
            SystemChrome.setEnabledSystemUIMode(
              SystemUiMode.manual,
              overlays: SystemUiOverlay.values,
            );

            // For mobile, maintain landscape orientation
            SystemChrome.setPreferredOrientations([
              DeviceOrientation.landscapeRight,
              DeviceOrientation.landscapeLeft,
            ]);
          }
        });
      }

      // Re-request focus to ensure keyboard events still work
      _playerFocusNode.requestFocus();
    } catch (e) {
      debugPrint('Error toggling fullscreen: $e');
      // Reset fullscreen state if an error occurs
      setState(() => _isFullScreen = false);
    }
  }

  // Add volume control methods
  void _changeVolume(double amount) {
    if (_controller == null) return;

    setState(() {
      _volume = (_volume + amount).clamp(0.0, 1.0);
      _controller!.setVolume(_volume);
      _isMuted = _volume == 0;
    });
    _showVolumeHud();
  }

  void _toggleMute() {
    if (_controller == null) return;

    setState(() {
      if (_isMuted) {
        // Unmute - restore previous volume or set to 50% if was 0
        _volume = _volume == 0 ? 0.5 : _volume;
        _controller!.setVolume(_volume);
        _isMuted = false;
      } else {
        // Store current volume and mute
        _controller!.setVolume(0);
        _isMuted = true;
      }
    });
    _showVolumeHud();
  }

  void _showHud(IconData icon, String text, {double? level}) {
    _hudTimer?.cancel();
    setState(() => _hud = (icon: icon, text: text, level: level));
    _hudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _hud = null);
    });
  }

  void _showVolumeHud() {
    final level = _isMuted ? 0.0 : _volume;
    _showHud(
      _isMuted ? AppIcons.mute : AppIcons.volume,
      _isMuted ? 'Muted' : '${(level * 100).round()}%',
      level: level,
    );
  }

  void _seekWithKeyboard(int seconds) {
    if (!_isInitialized) return;
    _seekRelative(seconds);
    _cancelAndRestartHideTimer();
    _showHud(seconds < 0 ? AppIcons.seekBack : AppIcons.seekForward,
        '${seconds.abs()} seconds');
  }

  void _toggleSubtitles() {
    final available = widget.subtitles ?? const <SubtitleClass>[];
    if (available.isEmpty) {
      _showHud(AppIcons.captions, 'No subtitles');
      return;
    }
    final on = _currentSubtitle == null;
    if (on) {
      _selectSubtitle(_lastSubtitle ?? available.first);
    } else {
      _lastSubtitle = _currentSubtitle;
      _selectSubtitle(null);
    }
    _showHud(AppIcons.captions, on ? 'Subtitles on' : 'Subtitles off');
  }

  bool _handleShortcut(PlayerShortcut shortcut, int digit) {
    if (_isEpisodesVisible) {
      // Other keys navigate the episode list.
      if (shortcut != PlayerShortcut.back && shortcut != PlayerShortcut.queue) {
        return false;
      }
      _closeEpisodes();
      return true;
    }
    if (_isLocked) {
      // Leaving fullscreen must always be possible.
      if (shortcut == PlayerShortcut.back && _isFullScreen) {
        _toggleFullScreen();
      } else if (shortcut == PlayerShortcut.lock) {
        _handleLockToggle();
      }
      return true;
    }

    // With the settings menu open, keys go to its focused item.
    final inMenu = _isSettingsVisible && !_playerFocusNode.hasPrimaryFocus;
    switch (shortcut) {
      case PlayerShortcut.playPause:
        if (inMenu) return false;
        _togglePlayPause();
      case PlayerShortcut.seekBack || PlayerShortcut.seekForward:
        if (_isSettingsVisible) return false;
        _seekWithKeyboard(shortcut == PlayerShortcut.seekForward
            ? _seekSeconds
            : -_seekSeconds);
      case PlayerShortcut.volumeUp || PlayerShortcut.volumeDown:
        if (_isSettingsVisible) return false;
        _changeVolume(shortcut == PlayerShortcut.volumeUp ? 0.1 : -0.1);
      case PlayerShortcut.seekPercent:
        final duration = _controller?.value.duration;
        if (!_isInitialized || duration == null) break;
        unawaited(_seekTo(duration * (digit / 10)));
        _cancelAndRestartHideTimer();
        _showHud(AppIcons.seekForward, '${digit * 10}%');
      case PlayerShortcut.mute:
        _toggleMute();
      case PlayerShortcut.fullscreen:
        _toggleFullScreen();
      case PlayerShortcut.subtitles:
        _toggleSubtitles();
      case PlayerShortcut.slower || PlayerShortcut.faster:
        final speed = stepSpeed(
          [for (final option in _speedOptions) option['value'] as double],
          _playbackSpeed,
          faster: shortcut == PlayerShortcut.faster,
        );
        _selectSpeed(speed);
        _showHud(AppIcons.speed, '$speed×');
      case PlayerShortcut.previous:
        if (widget.previousEpisode case final episode?) {
          _handleEpisodeSelected(episode);
        }
      case PlayerShortcut.next:
        if (widget.nextEpisode case final episode?) {
          _handleEpisodeSelected(episode);
        }
      case PlayerShortcut.queue:
        if (widget.contentType == 'tv') _toggleEpisodesMenu();
      case PlayerShortcut.lock:
        _handleLockToggle();
      case PlayerShortcut.back:
        if (_isSettingsVisible) {
          _handleSettingsBack();
        } else if (_isFullScreen) {
          _toggleFullScreen();
        } else {
          return false;
        }
      case PlayerShortcut.help:
        unawaited(showPlayerShortcuts(context));
    }
    return true;
  }

  void _toggleSettingsMenu() {
    setState(() {
      _isSettingsVisible = !_isSettingsVisible;
      _settingsPage = 'main';
      _cancelAndRestartHideTimer();
    });
  }

  void _useWebPlayer() {
    // The browser opens next to the app on some platforms, so stop here.
    unawaited(_controller?.pause());
    _holdPlayback = !_isInitialized;
    WakelockPlus.disable();
    setState(() => _isSettingsVisible = false);
    widget.onUseWebPlayer!(
        _hasStartedPlayback ? _position : widget.startPosition);
  }

  void _toggleEpisodesMenu() {
    if (_isEpisodesVisible) {
      _closeEpisodes();
      return;
    }
    _hideTimer?.cancel();
    setState(() {
      _isEpisodesVisible = true;
      _isSettingsVisible = false;
    });
  }

  void _closeEpisodes() {
    setState(() => _isEpisodesVisible = false);
    _playerFocusNode.requestFocus();
    _startHideTimer();
  }

  void _setEpisodeAutoplay(bool enabled) {
    setState(() => _autoPlayNext = enabled);
    unawaited(SettingsService.instance.setAutoPlayNext(enabled));
  }

  void _showSettingsOptions(String page) {
    setState(() {
      _isSettingsVisible = true;
      _settingsPage = page;
      _cancelAndRestartHideTimer();
    });
  }

  void _handleSettingsBack() {
    setState(() {
      if (_settingsPage == 'main') {
        _isSettingsVisible = false;
      } else {
        _settingsPage = 'main';
      }
      _cancelAndRestartHideTimer();
    });
  }

  void _selectQuality(String quality, String url) async {
    if (_currentQuality != quality) {
      // Store current position before disposing
      final currentPosition = _controller?.value.position ?? Duration.zero;
      unawaited(_savePlaybackProgress(flush: true));

      setState(() {
        _currentQuality = quality;
        _saveSetting('defaultQuality', '${quality}p');
        _isSettingsVisible = false;
      });
      unawaited(_initializeVideoPlayer(url, startPosition: currentPosition));
    }
  }

  void _selectLanguage(StreamClass data) async {
    if (_currentLanguage != data.language) {
      // Store current position
      final currentPosition = _controller?.value.position ?? Duration.zero;
      unawaited(_savePlaybackProgress(flush: true));
      final newUrl =
          _currentQuality == 'Auto' ? data.url : getSourceOfQuality(data);

      setState(() {
        _currentLanguage = data.language;
        _saveSetting('preferredLanguage', data.language);
        _isSettingsVisible = false;
      });
      unawaited(_initializeVideoPlayer(newUrl, startPosition: currentPosition));
    }
  }

  void _selectSpeed(double speed) {
    setState(() {
      _playbackSpeed = speed;
      _controller?.setPlaybackSpeed(speed);
      _isSettingsVisible = false;
    });
  }

  void _selectSubtitle(SubtitleClass? subtitle) async {
    setState(() {
      _currentSubtitle = subtitle;
      _currentSubtitleText = '';
      _subtitleEntries = null;
    });

    if (subtitle != null) {
      await _loadSubtitles();
      _saveSetting('preferredSubtitleLanguage', subtitle.language);
    }

    _isSettingsVisible = false;
  }

  Future<void> _loadSubtitles() async {
    final subtitle = _currentSubtitle;
    if (subtitle == null) return;
    final entries = await SubtitleService.instance.loadSubtitles(subtitle.url);
    if (!mounted || !identical(subtitle, _currentSubtitle)) return;
    _subtitleEntries = entries;
    _onControllerUpdate();
  }

  @override
  void didUpdateWidget(ContentPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _systemMedia.updateNavigation(
      previous: _episodeAction(widget.previousEpisode),
      next: _episodeAction(widget.nextEpisode),
    );
    if (_isInitialized &&
        _currentSubtitle == null &&
        (oldWidget.subtitles?.isEmpty ?? true) &&
        widget.subtitles?.isNotEmpty == true) {
      _tryUsePreferredSubtitle();
    }
  }

  VoidCallback? _episodeAction(Episode? episode) =>
      episode == null ? null : () => _handleEpisodeSelected(episode);

  void _handleTap() {
    if (_isLocked) return;
    setState(() {
      _isCountrollesVisible = !_isCountrollesVisible;
      if (_isCountrollesVisible) {
        _startHideTimer();
      } else {
        _hideTimer?.cancel();
        // Hide settings and episodes menu when hiding controls
        _isSettingsVisible = false;
        _isEpisodesVisible = false;
      }
    });
  }

  void _handleDoubleTapSeek(bool forward) {
    if (_isLocked || _controller?.value.isInitialized != true) return;

    setState(() {
      // Changing direction starts a new count.
      if (forward ? _showRewindIndicator : _showForwardIndicator) {
        _consecutiveTaps = 0;
      }
      _consecutiveTaps++;
      _showForwardIndicator = forward;
      _showRewindIndicator = !forward;
      _isCountrollesVisible = false;
    });
    (forward ? _seekForwardAnimationController : _seekRewindAnimationController)
        .forward(from: 0);
    _seekRelative(forward ? _seekSeconds : -_seekSeconds);

    _consecutiveTapTimer?.cancel();
    _consecutiveTapTimer = Timer(PlayerTapArea.seekWindow, () {
      if (!mounted) return;
      setState(() {
        _consecutiveTaps = 0;
        _showRewindIndicator = false;
        _showForwardIndicator = false;
      });
    });
  }

  void _seekRelative(int seconds) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final from = _seekTarget ?? controller.value.position;
    final position = (from.inMilliseconds + seconds * 1000)
        .clamp(0, controller.value.duration.inMilliseconds);
    unawaited(_seekTo(Duration(milliseconds: position)));
  }

  Future<void> _seekTo(Duration position) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    _seekTarget = position;
    try {
      await controller.seekTo(position);
    } catch (error) {
      debugPrint('Seek failed: $error');
    } finally {
      if (identical(position, _seekTarget)) _seekTarget = null;
      if (mounted && identical(controller, _controller)) {
        setState(() => _isDraggingSlider = false);
        _onControllerUpdate();
      }
    }
  }

  void _togglePlayPause() {
    if (_controller?.value.isInitialized != true) return;

    // The controller's listener updates _isPlaying during play() and pause(),
    // so flipping it afterwards would undo that.
    final playing = _controller!.value.isPlaying;
    setState(() {
      if (playing) {
        _controller!.pause();
        WakelockPlus.disable();
      } else {
        if (_completed) _autoAdvanceDismissed = true;
        _controller!.play();
        _enableWakelock();
      }
      _isPlaying = !playing;
      _isCountrollesVisible = true;
      _cancelAndRestartHideTimer();
    });
  }

  void _handleProgressChanged(double milliseconds) {
    if (_controller?.value.isInitialized != true) return;
    _hideTimer?.cancel();
    setState(() {
      _isDraggingSlider = true;
      _position = Duration(milliseconds: milliseconds.round());
    });
  }

  void _handleProgressChangeEnd(double milliseconds) {
    unawaited(_seekTo(Duration(milliseconds: milliseconds.round())));
    // The slider takes focus, and with it the arrow keys.
    _playerFocusNode.requestFocus();
    _startHideTimer();
  }

  Widget _buildSettingsMenu() {
    final menuWidth =
        (MediaQuery.sizeOf(context).width * 0.9).clamp(0.0, 330.0);
    return AnimatedPositioned(
      duration: Motion.of(context, Motion.medium),
      right: _isSettingsVisible ? 0 : -menuWidth,
      top: 0,
      bottom: 0,
      width: menuWidth,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          bottomLeft: Radius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: Colors.white.withOpacity(0.1),
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      _settingsPage == 'main' ? AppIcons.close : AppIcons.back,
                      color: Colors.white,
                    ),
                    onPressed: _handleSettingsBack,
                  ),
                  Expanded(
                    child: Text(
                      _settingsPage == 'main'
                          ? 'Playback options'
                          : _settingsPage == 'quality'
                              ? 'Quality'
                              : _settingsPage == 'language'
                                  ? 'Language'
                                  : _settingsPage == 'subtitles'
                                      ? 'Subtitles'
                                      : _settingsPage == 'servers'
                                          ? 'Servers'
                                          : 'Speed',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: _settingsPage == 'main'
                    ? Column(
                        children: [
                          ...settingElements.map(
                            (element) => ListTile(
                              onTap: () =>
                                  _showSettingsOptions(element.toLowerCase()),
                              title: Text(
                                element,
                                style: const TextStyle(color: Colors.white),
                              ),
                              trailing: SizedBox(
                                width:
                                    120, // Constrain width of trailing widget
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        element == 'Quality'
                                            ? _currentQuality
                                            : element == 'Language'
                                                ? _currentLanguage
                                                : element == 'Subtitles'
                                                    ? (_currentSubtitle
                                                            ?.label ??
                                                        'Off')
                                                    : element == 'Servers'
                                                        ? (widget.servers
                                                                .isNotEmpty
                                                            ? widget
                                                                .servers[widget
                                                                    .currentServerIndex]
                                                                .name
                                                            : 'Default')
                                                        : _playbackSpeed == 1.0
                                                            ? 'Normal'
                                                            : '${_playbackSpeed}x',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.7),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.chevron_right,
                                        color: Colors.white.withOpacity(0.7)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (widget.onUseWebPlayer != null)
                            ListTile(
                              onTap: _useWebPlayer,
                              title: Text(
                                EmbedPlayerPage.isSupported
                                    ? 'Use web player'
                                    : 'Use web player in browser',
                                style: const TextStyle(color: Colors.white),
                              ),
                              trailing: const Icon(AppIcons.language,
                                  size: 20, color: Colors.white),
                            ),
                        ],
                      )
                    : Column(
                        children: _settingsPage == 'servers' &&
                                widget.servers.isNotEmpty
                            ? widget.servers
                                .asMap()
                                .entries
                                .map(
                                  (entry) => ListTile(
                                    onTap: entry.value.status !=
                                            ServerStatus.unavailable
                                        ? () {
                                            widget.onServerChanged
                                                ?.call(entry.key);
                                            setState(() =>
                                                _isSettingsVisible = false);
                                          }
                                        : null,
                                    title: Text(
                                      entry.value.name,
                                      style: TextStyle(
                                        color: entry.value.status ==
                                                ServerStatus.unavailable
                                            ? Colors.grey
                                            : Colors.white,
                                      ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (entry.value.status ==
                                            ServerStatus.active)
                                          Icon(
                                            Icons.check_circle,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          )
                                        else if (entry.value.status ==
                                            ServerStatus.unavailable)
                                          const Icon(
                                            Icons.error,
                                            color: Colors.red,
                                          ),
                                        if (entry.key ==
                                            widget.currentServerIndex)
                                          const SizedBox(width: 8),
                                        if (entry.key ==
                                            widget.currentServerIndex)
                                          const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                          ),
                                      ],
                                    ),
                                    enabled: entry.value.status !=
                                        ServerStatus.unavailable,
                                  ),
                                )
                                .toList()
                            : _settingsPage == 'quality'
                                ? _buildCurrentQualityOptions()
                                : _settingsPage == 'language'
                                    ? _buildCurrentLanguageOptions()
                                    : _settingsPage == 'subtitles'
                                        ? [
                                            _buildOptionTile(
                                              'Off',
                                              _currentSubtitle == null,
                                              () => _selectSubtitle(null),
                                            ),
                                            if (widget.subtitles != null)
                                              ...widget.subtitles!.map(
                                                  (subtitle) =>
                                                      _buildOptionTile(
                                                        subtitle.label ??
                                                            subtitle.language,
                                                        _currentSubtitle
                                                                ?.language ==
                                                            subtitle.language,
                                                        () => _selectSubtitle(
                                                            subtitle),
                                                      )),
                                          ]
                                        : _speedOptions
                                            .map((option) => ListTile(
                                                  onTap: () => _selectSpeed(
                                                      option['value']),
                                                  title: Text(
                                                    option['label'],
                                                    style: const TextStyle(
                                                        color: Colors.white),
                                                  ),
                                                  trailing: _playbackSpeed ==
                                                          option['value']
                                                      ? Icon(Icons.check,
                                                          color:
                                                              Theme.of(context)
                                                                  .colorScheme
                                                                  .primary)
                                                      : null,
                                                  selected: _playbackSpeed ==
                                                      option['value'],
                                                  selectedTileColor: Colors
                                                      .white
                                                      .withOpacity(0.1),
                                                ))
                                            .toList(),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // New methods to display only current available options
  List<Widget> _buildCurrentQualityOptions() {
    // Find available qualities for current language
    final currentStream = widget.streams
        .where((stream) => stream.language == _currentLanguage)
        .toList();
    if (currentStream.isEmpty) return [];

    // Always add Auto option
    final widgets = [
      _buildOptionTile('Auto', _currentQuality == 'Auto',
          () => _selectQuality('Auto', currentStream[0].url)),
    ];

    // Add available qualities for current stream
    final sources = currentStream[0].sources;
    for (var source in sources) {
      if (source.quality != 'Auto') {
        widgets.add(_buildOptionTile(
          '${source.quality}p',
          _currentQuality == source.quality,
          () => _selectQuality(source.quality, source.url),
        ));
      }
    }

    return widgets;
  }

  List<Widget> _buildCurrentLanguageOptions() {
    // Show only available languages for current video
    return widget.streams
        .map((stream) => _buildOptionTile(stream.language,
            _currentLanguage == stream.language, () => _selectLanguage(stream)))
        .toList();
  }

  Widget _buildOptionTile(String title, bool isSelected, [Function()? onTap]) {
    return ListTile(
      onTap: onTap,
      title: Text(
        title,
        style: const TextStyle(color: Colors.white),
      ),
      trailing: isSelected
          ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
          : null,
      selected: isSelected,
      selectedTileColor: Colors.white.withOpacity(0.1),
    );
  }

  Widget _buildControlsOverlay() {
    final episodeNumber = widget.currentEpisode;
    final episode = widget.episodes
        ?.where((item) => item.episode == episodeNumber)
        .firstOrNull;
    final episodeLabel = episodeNumber == null
        ? null
        : 'S${widget.currentSeason ?? 1} E$episodeNumber';
    final nextEpisode = widget.nextEpisode;
    final previousEpisode = widget.previousEpisode;
    return PlayerControls(
      title: widget.title,
      subtitle:
          episode == null ? episodeLabel : '$episodeLabel · ${episode.name}',
      ready: _isInitialized,
      buffering: !_isInitialized || _isBuffering,
      playing: _isPlaying,
      position: _position ?? Duration.zero,
      duration: _duration ?? Duration.zero,
      bufferedFraction: _bufferingProgress,
      speed: _playbackSpeed,
      seekSeconds: _seekSeconds,
      navigationItemLabel: 'episode',
      onClose: () => Navigator.of(context).pop(),
      onPlayPause: _togglePlayPause,
      onSeekBy: _seekRelative,
      onDrag: _handleProgressChanged,
      onDragEnd: _handleProgressChangeEnd,
      onSpeed: _selectSpeed,
      onSpeedMenuOpened: () => _hideTimer?.cancel(),
      onSpeedMenuClosed: _startHideTimer,
      onOptions: _toggleSettingsMenu,
      onSubtitles: widget.subtitles?.isNotEmpty == true
          ? () => _showSettingsOptions('subtitles')
          : null,
      subtitlesOn: _subtitlesEnabled && _currentSubtitle != null,
      onLock: _handleLockToggle,
      onQueue: widget.contentType == 'tv' ? _toggleEpisodesMenu : null,
      onPrevious: previousEpisode == null
          ? null
          : () => _handleEpisodeSelected(previousEpisode),
      onNext: nextEpisode == null
          ? null
          : () => _handleEpisodeSelected(nextEpisode),
      onFullscreen: _isDesktopPlatform ? _toggleFullScreen : null,
      fullscreen: _isFullScreen,
    );
  }

  Widget _buildTapOverlay() {
    return Positioned.fill(
      child: PlayerTapArea(
        seekEnabled: !_isLocked && !_isSettingsVisible && !_isEpisodesVisible,
        onTap: _handleTap,
        onSeek: _handleDoubleTapSeek,
      ),
    );
  }

  void _handleEpisodeSelected(Episode episode) {
    final select = widget.onEpisodeSelected;
    if (select == null ||
        _switchingEpisode ||
        (episode.season == widget.currentSeason &&
            episode.episode == widget.currentEpisode)) {
      return;
    }
    _switchingEpisode = true;
    unawaited(_savePlaybackProgress(flush: true));
    select(episode);
  }

  void _handleLockToggle() {
    setState(() {
      _isLocked = !_isLocked;
      if (_isLocked) {
        _isCountrollesVisible = false;
        _isSettingsVisible = false;
        _isEpisodesVisible = false;
        _hideTimer?.cancel();
      } else {
        _isCountrollesVisible = true;
        _startHideTimer();
      }
    });
  }

  Widget _buildLockButton() {
    return Positioned(
      left: 16,
      top: MediaQuery.of(context).size.height * 0.5 - 24, // Center vertically
      child: AnimatedOpacity(
        opacity: _isCountrollesVisible || _isLocked ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 300),
        child: GestureDetector(
          onTap: _handleLockToggle,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(
              _isLocked ? Icons.lock : Icons.lock_open,
              color: Colors.white,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }

  // Add this function to detect RTL languages
  bool _isRTL(String text) {
    if (text.isEmpty) return false;

    // Arabic, Hebrew, Persian, and other RTL Unicode character ranges
    final rtlRegex = RegExp(
        r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\u0590-\u05FF\uFB50-\uFDFF\uFE70-\uFEFF]');

    // Check if the text contains RTL characters
    return rtlRegex.hasMatch(text);
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null) {
      return PlayerWaitingView(
        backdrop: widget.data.backdrop,
        title: widget.title,
        onBack: () => Navigator.of(context).pop(),
      );
    }

    final nextEpisode = widget.nextEpisode;
    final showNextEpisode = nextEpisode != null &&
        _nearEpisodeEnd &&
        _appIsActive &&
        !_isDraggingSlider &&
        !_isLocked &&
        !_isEpisodesVisible &&
        !_isSettingsVisible;

    return PopScope(
      // Silent while the page fades out.
      onPopInvokedWithResult: (popped, _) {
        if (popped) _controller?.pause();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: PlayerKeyboard(
          focusNode: _playerFocusNode,
          onShortcut: _handleShortcut,
          child: Stack(
            children: [
              Center(
                child: Container(
                  width: MediaQuery.of(context).size.width,
                  height: MediaQuery.of(context).size.height,
                  color: Colors.black,
                  // Pinch to zoom only; double taps belong to seeking.
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 2.5,
                    panEnabled: !_isLocked,
                    scaleEnabled: !_isLocked,
                    child: SizedBox(
                      width: MediaQuery.of(context).size.width,
                      height: MediaQuery.of(context).size.height,
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _controller!.value.isInitialized
                              ? _controller!.value.aspectRatio
                              : 16 / 9,
                          child: VideoPlayer(_controller!),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // The title's artwork until the first frame is ready.
              if (!_isInitialized)
                Positioned.fill(
                  child: PlayerBackdrop(imageUrl: widget.data.backdrop),
                ),

              // Controls Layer - make sure it's above the video
              Positioned.fill(
                child: Stack(
                  children: [
                    if (_showRewindIndicator || _showForwardIndicator)
                      _buildSeekIndicators(),
                    _buildTapOverlay(),
                    if (_isCountrollesVisible &&
                        !_isLocked &&
                        !_isEpisodesVisible)
                      _buildControlsOverlay(),
                    if (showNextEpisode)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: MediaQuery.paddingOf(context).bottom +
                            (_isCountrollesVisible ? 104 : 12),
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: NextEpisodeButton(
                              key: ValueKey(
                                  (nextEpisode.season, nextEpisode.episode)),
                              episode: nextEpisode,
                              autoAdvance: _completed &&
                                  _autoPlayNext &&
                                  !_autoAdvanceDismissed,
                              onPlay: () => _handleEpisodeSelected(nextEpisode),
                              onCancel: () =>
                                  setState(() => _autoAdvanceDismissed = true),
                            ),
                          ),
                        ),
                      ),
                    if (_isSettingsVisible) _buildSettingsMenu(),
                    if (_isLocked) _buildLockButton(),
                  ],
                ),
              ),

              // Add subtitle overlay to the Stack
              if (_subtitlesEnabled &&
                  _currentSubtitleText != "" &&
                  _currentSubtitleText != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: _isCountrollesVisible ? 106 : 24,
                  child: IgnorePointer(
                      child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: SettingsService.instance.subtitleBackground
                            ? Colors.black.withValues(alpha: 0.7)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Directionality(
                        textDirection: _isRTL(_currentSubtitleText!)
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: Text(
                          _currentSubtitleText!,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: SettingsService.instance.subtitleFontSize,
                            fontFamily:
                                'Arial', // Use a font that supports Arabic well
                            shadows: const [
                              Shadow(
                                blurRadius: 4.0,
                                color: Colors.black,
                                offset: Offset(2.0, 2.0),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  )),
                ),
              if (_hud case final hud?)
                Positioned.fill(
                  child: PlayerHud(
                      icon: hud.icon, text: hud.text, level: hud.level),
                ),
              if (_isEpisodesVisible) _buildEpisodePanel(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEpisodePanel() {
    return Positioned.fill(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _closeEpisodes();
        },
        child: Stack(
          children: [
            ModalBarrier(
              color: Colors.black26,
              onDismiss: _closeEpisodes,
              semanticsLabel: 'Close episode panel',
            ),
            EpisodeListForPlayer(
              season: widget.currentSeason ?? 1,
              episodes: widget.episodes ?? const [],
              currentEpisode: widget.currentEpisode,
              autoplay: _autoPlayNext,
              onAutoplayChanged: _setEpisodeAutoplay,
              onClose: _closeEpisodes,
              onEpisodeSelected: (episode) {
                _closeEpisodes();
                _handleEpisodeSelected(episode);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeekIndicators() {
    return Row(
      children: [
        Expanded(
          child: AnimatedOpacity(
            opacity: _showRewindIndicator ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: _buildSeekIndicator(
                _seekIcon(forward: false), "-${_seekSeconds}s", false),
          ),
        ),
        SizedBox(width: MediaQuery.of(context).size.width * 0.2),
        Expanded(
          child: AnimatedOpacity(
            opacity: _showForwardIndicator ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: _buildSeekIndicator(
                _seekIcon(forward: true), "+${_seekSeconds}s", true),
          ),
        ),
      ],
    );
  }

  Widget _buildSeekIndicator(IconData icon, String text, bool isForward) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RotationTransition(
              turns: isForward ? _seekForwardRotation : _seekRewindRotation,
              child: Icon(
                icon,
                color: Colors.white,
                size: 45,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              // Display shows the cumulative taps * seek duration
              '${isForward ? '+' : '-'}${_consecutiveTaps * _seekSeconds}s',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Concrete implementation of WindowListener with renamed fields
class _WindowListenerImpl extends WindowListener {
  final VoidCallback? onEnterFullScreen; // Renamed from onWindowEnterFullScreen
  final VoidCallback? onLeaveFullScreen; // Renamed from onWindowLeaveFullScreen

  _WindowListenerImpl({
    this.onEnterFullScreen,
    this.onLeaveFullScreen,
  });

  @override
  void onWindowEnterFullScreen() {
    // Call the renamed callback
    onEnterFullScreen?.call();
  }

  @override
  void onWindowLeaveFullScreen() {
    // Call the renamed callback
    onLeaveFullScreen?.call();
  }
}
