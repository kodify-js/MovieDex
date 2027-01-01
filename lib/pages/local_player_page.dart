import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/m3u_playlist.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:moviedex/services/media_platform.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/subtitle_service.dart';
import 'package:moviedex/services/system_media_playback.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/page_header.dart';
import 'package:moviedex/widgets/player_keyboard.dart';
import 'package:moviedex/widgets/player_sheet.dart';
import 'package:moviedex/widgets/player_route.dart';
import 'package:open_filex/open_filex.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

/// True if the in-app player works on this platform (on Linux through fvp,
/// registered in main.dart).
bool get canPlayLocalFilesInApp =>
    !kIsWeb &&
    (Platform.isAndroid ||
        Platform.isIOS ||
        Platform.isMacOS ||
        Platform.isWindows ||
        Platform.isLinux);

/// Opens a downloaded file.
Future<void> openDownloadedFile(BuildContext context,
        {required String path, required String title}) =>
    openMedia(context, [MediaItem(uri: path, title: title)], remember: false);

/// Plays [queue] starting at [index]: in the built-in player where supported,
/// otherwise the selected item opens in the system's player.
Future<void> openMedia(BuildContext context, List<MediaItem> queue,
    {int index = 0, bool remember = true}) async {
  final item = queue[index];
  if (!item.isNetwork && !File(item.uri).existsSync()) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('File not found. It may have been deleted.')),
    );
    return;
  }
  if (canPlayLocalFilesInApp) {
    // An item with a duration has played before, so it is a stream.
    if (item.isPlaylist ||
        (item.isNetwork &&
            item.duration == null &&
            M3uPlaylist.mayBePlaylist(Uri.parse(item.uri)))) {
      final loaded = await showDialog<({List<MediaItem>? entries})>(
          context: context, builder: (_) => _PlaylistLoading(item));
      // Null when the user dismissed the dialog.
      if (loaded == null || !context.mounted) return;
      if (loaded.entries case final entries?) {
        // Recents keep the playlist instead of every channel watched.
        if (remember) await MediaLibrary.instance.remember(item.asPlaylist());
        if (!context.mounted) return;
        queue = entries;
        index = 0;
        remember = false;
      } else if (item.isPlaylist) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Couldn't load that playlist")));
        return;
      }
    }
    // Other playlists in the recent list can't play as part of a queue.
    final selected = queue[index];
    queue = [
      for (final m in queue)
        if (!m.isPlaylist || identical(m, selected)) m
    ];
    index = queue.indexWhere((m) => identical(m, selected));
    if (!context.mounted) return;
    await Navigator.of(context).push(
      PlayerRoute(
        // Turns to suit the video once it is known.
        landscape: false,
        builder: (_) =>
            LocalPlayerPage(queue: queue, index: index, remember: remember),
      ),
    );
    return;
  }
  if (remember) {
    for (final m in queue.reversed) {
      await MediaLibrary.instance.remember(m);
    }
  }
  if (context.mounted) await openWithSystemPlayer(context, item.uri);
}

/// Shown while a playlist link is read. Dismissing it cancels opening.
class _PlaylistLoading extends StatefulWidget {
  final MediaItem item;
  const _PlaylistLoading(this.item);

  @override
  State<_PlaylistLoading> createState() => _PlaylistLoadingState();
}

class _PlaylistLoadingState extends State<_PlaylistLoading> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await M3uPlaylist.load(widget.item);
    // Not current while the dialog is already closing.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.pop(context, (entries: entries));
    }
  }

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

Future<void> openWithSystemPlayer(BuildContext context, String uri) async {
  String? error;
  try {
    if (uri.startsWith('http://') || uri.startsWith('https://')) {
      final ok =
          await launchUrl(Uri.parse(uri), mode: LaunchMode.externalApplication);
      if (!ok) error = 'no app can open this link';
    } else {
      final result = await OpenFilex.open(uri, type: 'video/*');
      if (result.type != ResultType.done) error = result.message;
    }
  } catch (e) {
    error = '$e';
  }
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Could not open: $error')));
  }
}

/// Built-in player for local files and direct stream links, with an Up Next
/// queue.
class LocalPlayerPage extends StatefulWidget {
  final List<MediaItem> queue;
  final int index;
  final bool remember;

  const LocalPlayerPage({
    super.key,
    required this.queue,
    this.index = 0,
    this.remember = true,
  });

  @override
  State<LocalPlayerPage> createState() => _LocalPlayerPageState();
}

/// How the video fills the screen.
enum VideoFit {
  fit('Fit to screen', BoxFit.contain),
  crop('Crop to fill', BoxFit.cover),
  stretch('Stretch', BoxFit.fill);

  final String label;
  final BoxFit box;
  const VideoFit(this.label, this.box);
}

class _LocalPlayerPageState extends State<LocalPlayerPage> {
  late final List<MediaItem> _queue = [...widget.queue];
  late int _index = widget.index;
  VideoPlayerController? _controller;
  final _systemMedia = SystemMediaPlayback();
  String? _error;
  bool _showControls = true;
  bool _showQueue = false;
  bool _advancing = false;
  double? _drag;
  Timer? _hideTimer;
  Timer? _saveTimer;
  double _speed = SettingsService.instance.defaultPlaybackSpeed;

  bool _locked = false;
  VideoFit _fit = VideoFit.fit;
  bool _repeat = false;
  bool _boosting = false;
  bool? _landscape;
  bool _pipAvailable = false;

  // Subtitles
  List<SubtitleEntry> _subtitles = const [];
  bool _subtitlesOn = SettingsService.instance.subtitlesEnabled;
  Duration _subtitleDelay = Duration.zero;

  // Sleep timer
  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _sleepAtEnd = false;

  // Brightness (left) and volume (right) swipes
  bool? _swipeVolume;
  double _level = 0;
  bool _brightnessChanged = false;

  /// Short message in the middle of the screen ("Volume 40%").
  ({IconData icon, String text, double? level})? _hud;
  Timer? _hudTimer;

  final _focusNode = FocusNode();
  double _volume = 1;
  bool _muted = false;
  bool _fullscreen = false;

  static bool get _mobile => Platform.isAndroid || Platform.isIOS;

  MediaItem get _item => _queue[_index];
  bool get _ready => _controller?.value.isInitialized ?? false;
  bool get _hasNext => _index < _queue.length - 1;
  String _positionKey(MediaItem item) => MediaLibrary.positionKey(item.uri);

  @override
  void initState() {
    super.initState();
    _saveTimer =
        Timer.periodic(const Duration(seconds: 5), (_) => _savePosition());
    MediaPlatform.inPictureInPicture.addListener(_onPictureInPicture);
    MediaPlatform.pictureInPictureAvailable.then((value) {
      if (mounted) setState(() => _pipAvailable = value);
    });
    _load();
  }

  void _onPictureInPicture() {
    if (mounted) setState(() {});
  }

  /// Turns the phone to suit the video, unless the user rotated it.
  void _orient(bool landscape) {
    if (!_mobile || !PlayerRoute.isOpen(context)) return;
    _landscape = landscape;
    SystemChrome.setPreferredOrientations(landscape
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : [DeviceOrientation.portraitUp]);
  }

  Future<void> _load() async {
    final item = _item;
    final old = _controller;
    old?.removeListener(_onTick);
    _systemMedia.detach();
    final options = VideoPlayerOptions(
        allowBackgroundPlayback: SystemMediaPlayback.supported);
    final controller = item.isNetwork
        ? VideoPlayerController.networkUrl(Uri.parse(item.uri),
            // Android only recognises .m3u8 by itself.
            formatHint: M3uPlaylist.hasExtension(Uri.parse(item.uri))
                ? VideoFormat.hls
                : null,
            videoPlayerOptions: options)
        : VideoPlayerController.file(File(item.uri),
            videoPlayerOptions: options);
    setState(() {
      _controller = controller;
      _error = null;
      _drag = null;
      _advancing = false;
      _showControls = true;
      _subtitles = const [];
      _subtitleDelay = Duration.zero;
    });
    unawaited(old?.dispose());
    unawaited(_findSubtitles(item));
    try {
      await controller.initialize();
      if (!mounted || _controller != controller) return;
      if (_landscape == null || _queue.length > 1) {
        _orient(controller.value.aspectRatio >= 1);
      }
      final saved =
          HiveHelper.boxIfOpen('content_progress')?.get(_positionKey(item));
      if (SettingsService.instance.resumePlayback && saved is int) {
        final position = Duration(milliseconds: saved);
        if (position <
            controller.value.duration - const Duration(seconds: 10)) {
          await controller.seekTo(position);
        }
      }
      if (!mounted || _controller != controller) return;
      await controller.setPlaybackSpeed(_speed);
      await controller.setLooping(_repeat);
      await controller.setVolume(_muted ? 0 : _volume);
      if (!mounted || _controller != controller) return;
      _systemMedia.attach(
        controller,
        title: item.title,
        poster: item.poster,
        previous: _index > 0 ? () => _playAt(_index - 1) : null,
        next: _hasNext ? () => _playAt(_index + 1) : null,
      );
      await controller.play();
      if (!mounted || _controller != controller) return;
      if (SettingsService.instance.keepScreenOn) {
        WakelockPlus.enable().catchError((_) {});
      }
      controller.addListener(_onTick);
      setState(() {});
      _scheduleHide();
      if (widget.remember) {
        await MediaLibrary.instance
            .remember(_latest(item).withDuration(controller.value.duration));
      }
    } catch (e) {
      if (mounted && _controller == controller) {
        _systemMedia.detach();
        setState(() => _error = e.toString());
      }
    }
  }

  /// [item] as it is in the queue now (its subtitle may have changed).
  MediaItem _latest(MediaItem item) =>
      _queue.firstWhere((m) => m == item, orElse: () => item);

  /// Loads the subtitle chosen earlier, or a file named like the video next
  /// to it (film.mkv: film.srt, film.en.srt).
  Future<void> _findSubtitles(MediaItem item) async {
    try {
      var path = item.subtitle;
      if (path == null && !item.isNetwork) {
        final dot = item.uri.lastIndexOf('.');
        final base = dot > 0 ? item.uri.substring(0, dot) : item.uri;
        const types = SubtitleService.fileExtensions;
        for (final name in [
          for (final t in types) ...['$base.$t', '$base.en.$t']
        ]) {
          if (await File(name).exists()) {
            path = name;
            break;
          }
        }
      }
      if (path == null || !await File(path).exists()) return;
      final entries = await SubtitleService.instance.loadFile(path);
      if (mounted && _item == item) setState(() => _subtitles = entries);
    } catch (e) {
      debugPrint('Subtitles not loaded: $e');
    }
  }

  Future<void> _pickSubtitles() async {
    final item = _item;
    String? problem;
    try {
      // Any type: Android has no type for .srt and would hide those files.
      final result = await FilePicker.platform.pickFiles();
      final path = result?.files.single.path;
      if (path == null || !mounted) return;
      final ext = path.split('.').last.toLowerCase();
      if (!SubtitleService.fileExtensions.contains(ext)) {
        problem = 'Choose a .srt or .vtt file';
      } else {
        final entries = await SubtitleService.instance.loadFile(path);
        if (!mounted || _item != item) return;
        setState(() {
          _subtitles = entries;
          _subtitlesOn = true;
          _subtitleDelay = Duration.zero;
          _queue[_index] = item.withSubtitle(path);
        });
        if (widget.remember) {
          await MediaLibrary.instance
              .remember(_item.withDuration(_controller!.value.duration));
        }
        return;
      }
    } on FormatException catch (e) {
      problem = e.message;
    } catch (e) {
      problem = "Couldn't open that file";
      debugPrint('Subtitle file failed: $e');
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  void _onTick() {
    if (!mounted) return;
    final value = _controller!.value;
    if (value.hasError) {
      setState(() => _error = value.errorDescription ?? 'Playback failed');
      return;
    }
    if (value.isCompleted && !_advancing) {
      _advancing = true;
      HiveHelper.boxIfOpen('content_progress')?.delete(_positionKey(_item));
      if (_sleepAtEnd) {
        _sleepAtEnd = false;
      } else if (_hasNext && SettingsService.instance.isAutoPlayNext) {
        _index++;
        _load();
        return;
      }
      _showControls = true;
    } else if (!value.isCompleted) {
      _advancing = false;
    }
    setState(() {});
  }

  void _playAt(int index) {
    if (index < 0 || index >= _queue.length) return;
    _savePosition();
    _index = index;
    _load();
  }

  void _updateSystemQueue() => _systemMedia.updateNavigation(
        previous: _index > 0 ? () => _playAt(_index - 1) : null,
        next: _hasNext ? () => _playAt(_index + 1) : null,
      );

  void _savePosition() {
    if (!_ready || SettingsService.instance.isIncognito) return;
    final box = HiveHelper.boxIfOpen('content_progress');
    if (box == null) return;
    final value = _controller!.value;
    if (value.duration > Duration.zero &&
        value.position >= value.duration - const Duration(seconds: 5)) {
      box.delete(_positionKey(_item));
    } else {
      box.put(_positionKey(_item), value.position.inMilliseconds);
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || _showQueue || _drag != null) return;
      if (_locked || (_controller?.value.isPlaying ?? false)) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() {
      if (_showQueue) {
        _showQueue = false;
      } else {
        _showControls = !_showControls;
      }
    });
    if (_showControls) _scheduleHide();
  }

  void _showHud(IconData icon, String text, {double? level}) {
    _hudTimer?.cancel();
    setState(() => _hud = (icon: icon, text: text, level: level));
    _hudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _hud = null);
    });
  }

  void _seekBy(int seconds) {
    if (!_ready || _locked) return;
    final value = _controller!.value;
    var target = value.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > value.duration) target = value.duration;
    _controller!.seekTo(target);
    _showHud(seconds < 0 ? AppIcons.seekBack : AppIcons.seekForward,
        '${seconds.abs()} seconds');
    _scheduleHide();
  }

  void _togglePlay() {
    if (!_ready || _locked) return;
    final controller = _controller!;
    controller.value.isPlaying ? controller.pause() : controller.play();
    setState(() => _showControls = true);
    _scheduleHide();
  }

  void _setVolume(double volume, {bool muted = false}) {
    _volume = volume.clamp(0.0, 1.0);
    _muted = muted;
    _controller?.setVolume(_muted ? 0 : _volume);
    _showHud(
      _muted ? AppIcons.mute : AppIcons.volume,
      _muted ? 'Muted' : '${(_volume * 100).round()}%',
      level: _muted ? 0 : _volume,
    );
  }

  Future<void> _setFullscreen(bool on) async {
    if (_mobile || on == _fullscreen) return;
    setState(() => _fullscreen = on);
    try {
      await windowManager.ensureInitialized();
      await windowManager.setFullScreen(on);
    } catch (e) {
      debugPrint('Could not change fullscreen: $e');
      if (mounted) setState(() => _fullscreen = !on);
    }
  }

  bool _handleShortcut(PlayerShortcut shortcut, int digit) {
    if (_locked) {
      if (shortcut == PlayerShortcut.lock) {
        _setLocked(false);
      } else if (shortcut == PlayerShortcut.back) {
        _fullscreen ? _setFullscreen(false) : Navigator.maybePop(context);
      }
      return true;
    }
    final seek = SettingsService.instance.seekDuration;
    switch (shortcut) {
      case PlayerShortcut.playPause:
        _togglePlay();
      case PlayerShortcut.seekBack:
        _seekBy(-seek);
      case PlayerShortcut.seekForward:
        _seekBy(seek);
      case PlayerShortcut.seekPercent:
        if (!_ready) break;
        _controller!.seekTo(_controller!.value.duration * (digit / 10));
        _showHud(AppIcons.seekForward, '${digit * 10}%');
        _scheduleHide();
      case PlayerShortcut.volumeUp:
        _setVolume(_volume + 0.1);
      case PlayerShortcut.volumeDown:
        _setVolume(_volume - 0.1);
      case PlayerShortcut.mute:
        _setVolume(_volume, muted: !_muted);
      case PlayerShortcut.fullscreen:
        _setFullscreen(!_fullscreen);
      case PlayerShortcut.subtitles:
        if (_subtitles.isNotEmpty) _subtitlesOn = !_subtitlesOn;
        _showHud(
            AppIcons.captions,
            _subtitles.isEmpty
                ? 'No subtitles'
                : _subtitlesOn
                    ? 'Subtitles on'
                    : 'Subtitles off');
      case PlayerShortcut.slower || PlayerShortcut.faster:
        _setSpeed(stepSpeed(PlayerControls.speeds, _speed,
            faster: shortcut == PlayerShortcut.faster));
        _showHud(AppIcons.speed, '$_speed×');
      case PlayerShortcut.previous:
        if (_index > 0) _playAt(_index - 1);
      case PlayerShortcut.next:
        if (_hasNext) _playAt(_index + 1);
      case PlayerShortcut.queue:
        if (_queue.length > 1) setState(() => _showQueue = !_showQueue);
      case PlayerShortcut.lock:
        _setLocked(true);
      case PlayerShortcut.back:
        if (_showQueue) {
          setState(() => _showQueue = false);
        } else if (_fullscreen) {
          _setFullscreen(false);
        } else {
          Navigator.maybePop(context);
        }
      case PlayerShortcut.help:
        unawaited(showPlayerShortcuts(context));
    }
    return true;
  }

  void _setLocked(bool locked) {
    setState(() {
      _locked = locked;
      _showQueue = false;
      _showControls = true;
    });
    _scheduleHide();
  }

  void _setSpeed(double speed) {
    setState(() => _speed = speed);
    _controller?.setPlaybackSpeed(speed);
  }

  void _setFit(VideoFit fit) {
    setState(() => _fit = fit);
    _showHud(AppIcons.fit, fit.label);
  }

  /// Hold anywhere to play at double speed.
  void _boost(bool on) {
    if (!_ready || _locked || on == _boosting) return;
    if (on && !_controller!.value.isPlaying) return;
    setState(() => _boosting = on);
    _controller!.setPlaybackSpeed(on ? 2 : _speed);
  }

  Future<void> _startSwipe(DragStartDetails details) async {
    _swipeVolume = null;
    final size = MediaQuery.sizeOf(context);
    final at = details.localPosition;
    // Leave the screen edges to the system's own gestures.
    if (_locked || !_mobile || at.dy < 48 || at.dy > size.height - 48) return;
    final volume = at.dx > size.width / 2;
    try {
      final level = volume
          ? await VolumeController().getVolume()
          : await ScreenBrightness().current;
      if (!mounted) return;
      _level = level;
      _swipeVolume = volume;
    } catch (e) {
      debugPrint('Swipe control unavailable: $e');
    }
  }

  void _updateSwipe(DragUpdateDetails details) {
    final volume = _swipeVolume;
    if (volume == null) return;
    final travel = MediaQuery.sizeOf(context).height * 0.7;
    _level = (_level - details.primaryDelta! / travel).clamp(0.0, 1.0);
    final percent = '${(_level * 100).round()}%';
    if (volume) {
      VolumeController().setVolume(_level, showSystemUI: false);
      _showHud(_level == 0 ? AppIcons.mute : AppIcons.volume, percent,
          level: _level);
    } else {
      _brightnessChanged = true;
      ScreenBrightness().setScreenBrightness(_level).catchError((_) {});
      _showHud(AppIcons.brightness, percent, level: _level);
    }
  }

  void _setSleep(int minutes) {
    _sleepTimer?.cancel();
    setState(() {
      _sleepAtEnd = minutes < 0;
      _sleepAt =
          minutes > 0 ? DateTime.now().add(Duration(minutes: minutes)) : null;
    });
    if (minutes <= 0) return;
    _sleepTimer = Timer(Duration(minutes: minutes), () {
      if (!mounted) return;
      _controller?.pause();
      WakelockPlus.disable().catchError((_) {});
      setState(() {
        _sleepAt = null;
        _showControls = true;
      });
    });
  }

  String get _sleepLabel {
    if (_sleepAtEnd) return 'End of video';
    final at = _sleepAt;
    if (at == null) return 'Off';
    final left = (at.difference(DateTime.now()).inSeconds / 60).ceil();
    return '$left min left';
  }

  static String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  static String _speedLabel(double s) =>
      s == 1 ? 'Normal' : '${s.toString().replaceFirst(RegExp(r'\.0$'), '')}×';

  // --- Menus ---------------------------------------------------------------

  Future<T?> _choose<T>(String title, Map<T, String> options, T selected) {
    return showPlayerSheet<T>(
      context,
      title: title,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 22),
              title: Text(label),
              trailing: value == selected
                  ? Icon(AppIcons.check,
                      color: Theme.of(ctx).colorScheme.primary)
                  : null,
              onTap: () => Navigator.pop(ctx, value),
            ),
        ],
      ),
    );
  }

  Future<void> _openOptions() async {
    final action = await showPlayerSheet<VoidCallback>(
      context,
      title: 'Playback',
      builder: (ctx) {
        Widget row(IconData icon, String label, String? value,
                VoidCallback action) =>
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 22),
              leading: Icon(icon, size: 21),
              title: Text(label),
              trailing: value == null
                  ? null
                  : Text(value,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 14)),
              onTap: () => Navigator.pop(ctx, action),
            );
        return ListView(
          shrinkWrap: true,
          children: [
            row(AppIcons.speed, 'Speed', _speedLabel(_speed), () async {
              final s = await _choose(
                  'Speed',
                  {
                    for (final s in PlayerControls.speeds) s: _speedLabel(s),
                  },
                  _speed);
              if (s != null) _setSpeed(s);
            }),
            row(
                AppIcons.captions,
                'Subtitles',
                _subtitles.isNotEmpty && _subtitlesOn ? 'On' : 'Off',
                _openSubtitles),
            row(AppIcons.audio, 'Audio track', null, _openAudio),
            row(AppIcons.fit, 'Picture size', _fit.label, () async {
              final f = await _choose('Picture size',
                  {for (final f in VideoFit.values) f: f.label}, _fit);
              if (f != null) _setFit(f);
            }),
            row(AppIcons.repeat, 'Repeat this video', _repeat ? 'On' : 'Off',
                () {
              setState(() => _repeat = !_repeat);
              _controller?.setLooping(_repeat);
              _showHud(AppIcons.repeat, _repeat ? 'Repeat on' : 'Repeat off');
            }),
            row(AppIcons.timer, 'Sleep timer', _sleepLabel, () async {
              final m = await _choose(
                  'Sleep timer',
                  {
                    0: 'Off',
                    for (final m in const [15, 30, 45, 60, 90]) m: '$m minutes',
                    -1: 'End of video',
                  },
                  _sleepAtEnd ? -1 : (_sleepAt == null ? 0 : null));
              if (m != null) _setSleep(m);
            }),
            if (_pipAvailable)
              row(AppIcons.pip, 'Picture in picture', null, () {
                if (_ready) {
                  MediaPlatform.enterPictureInPicture(_controller!.value.size);
                }
              }),
            row(AppIcons.openExternal, 'Open with another app', null, () {
              _controller?.pause();
              openWithSystemPlayer(context, _item.uri);
            }),
          ],
        );
      },
    );
    if (mounted) action?.call();
  }

  Future<void> _openAudio() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    var tracks = const <VideoAudioTrack>[];
    try {
      if (controller.isAudioTrackSupportAvailable()) {
        tracks = await controller.getAudioTracks();
      }
    } catch (e) {
      debugPrint('Audio tracks unavailable: $e');
    }
    if (!mounted) return;
    if (tracks.length < 2) {
      _showHud(AppIcons.audio, 'This video has one audio track');
      return;
    }
    final selected = tracks.where((t) => t.isSelected).firstOrNull?.id;
    final id = await _choose<String?>(
        'Audio track',
        {
          for (final (i, t) in tracks.indexed)
            t.id: [
              t.label ?? 'Track ${i + 1}',
              if (t.language case final l? when l.isNotEmpty && l != 'und')
                l.toUpperCase(),
            ].join(' · '),
        },
        selected);
    if (id == null || !mounted || _controller != controller) return;
    try {
      await controller.selectAudioTrack(id);
    } catch (e) {
      debugPrint('Audio track not changed: $e');
      if (mounted) _showHud(AppIcons.audio, "Couldn't switch audio track");
    }
  }

  Future<void> _openSubtitles() {
    final settings = SettingsService.instance;
    return showPlayerSheet<void>(
      context,
      title: 'Subtitles',
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        void change(VoidCallback fn) {
          setState(fn);
          refresh(() {});
        }

        final has = _subtitles.isNotEmpty;
        final size = settings.subtitleFontSize;
        final delay = _subtitleDelay.inMilliseconds / 1000;
        return ListView(
          shrinkWrap: true,
          children: [
            if (has)
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 22),
                title: const Text('Show subtitles'),
                value: _subtitlesOn,
                onChanged: (v) => change(() => _subtitlesOn = v),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 22),
              leading: const Icon(AppIcons.folderOpen, size: 21),
              title: Text(has ? 'Choose another file' : 'Choose a file'),
              subtitle: const Text('SRT or WebVTT'),
              onTap: () {
                Navigator.pop(ctx);
                _pickSubtitles();
              },
            ),
            if (has) ...[
              _Stepper(
                label: 'Timing',
                value: delay == 0
                    ? 'In sync'
                    : '${delay > 0 ? '+' : ''}${delay.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '')} s',
                onLess: () => change(
                    () => _subtitleDelay -= const Duration(milliseconds: 250)),
                onMore: () => change(
                    () => _subtitleDelay += const Duration(milliseconds: 250)),
              ),
              _Stepper(
                label: 'Text size',
                value: '${size.round()}',
                onLess: size <= 12
                    ? null
                    : () => change(() => settings.saveSetting(
                        SettingKeys.subtitleFontSize, size - 2)),
                onMore: size >= 40
                    ? null
                    : () => change(() => settings.saveSetting(
                        SettingKeys.subtitleFontSize, size + 2)),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 22),
                title: const Text('Dark background'),
                value: settings.subtitleBackground,
                onChanged: (v) => change(() =>
                    settings.saveSetting(SettingKeys.subtitleBackground, v)),
              ),
            ],
          ],
        );
      }),
    );
  }

  @override
  void dispose() {
    _savePosition();
    _hideTimer?.cancel();
    _saveTimer?.cancel();
    _sleepTimer?.cancel();
    _hudTimer?.cancel();
    MediaPlatform.inPictureInPicture.removeListener(_onPictureInPicture);
    _systemMedia.detach();
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    WakelockPlus.disable().catchError((_) {});
    if (_brightnessChanged) {
      ScreenBrightness().resetScreenBrightness().catchError((_) {});
    }
    _focusNode.dispose();
    if (_fullscreen) {
      unawaited(windowManager.setFullScreen(false).catchError((_) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return _buildError();
    final seek = SettingsService.instance.seekDuration;
    final controller = _controller;
    final pip = MediaPlatform.inPictureInPicture.value;
    final subtitle = _ready && _subtitlesOn
        ? SubtitleService.textAt(
            _subtitles, controller!.value.position, _subtitleDelay)
        : null;
    final controls = _showControls && !pip;
    final buffering = !_ready || controller!.value.isBuffering;
    return PopScope(
      canPop: !_locked,
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          _controller?.pause();
        } else {
          // Locked: show how to unlock instead of closing.
          setState(() => _showControls = true);
          _scheduleHide();
        }
      },
      child: PlayerKeyboard(
        focusNode: _focusNode,
        onShortcut: _handleShortcut,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Behind the controls: a double-tap detector above them would
              // delay every button press.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                onDoubleTapDown: (details) {
                  final half = MediaQuery.sizeOf(context).width / 2;
                  _seekBy(details.globalPosition.dx < half ? -seek : seek);
                },
                onDoubleTap: () {},
                onLongPressStart: (_) => _boost(true),
                onLongPressEnd: (_) => _boost(false),
                onLongPressCancel: () => _boost(false),
                onVerticalDragStart: _mobile ? _startSwipe : null,
                onVerticalDragUpdate: _mobile ? _updateSwipe : null,
                onVerticalDragEnd: _mobile ? (_) => _swipeVolume = null : null,
                child: _ready
                    ? ClipRect(
                        child: FittedBox(
                          fit: _fit.box,
                          child: SizedBox.fromSize(
                            size: controller!.value.size,
                            child: VideoPlayer(controller),
                          ),
                        ),
                      )
                    : null,
              ),
              if (subtitle != null)
                SubtitleText(subtitle, raised: controls && !_locked),
              // The controls show it in place of the play button.
              if (buffering && (!controls || _locked))
                IgnorePointer(
                  child: Padding(
                    padding: EdgeInsets.only(
                        right: _showQueue &&
                                !pip &&
                                UpNextPanel.fitsBeside(context)
                            ? 380
                            : 0),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                ),
              AnimatedOpacity(
                opacity: controls ? 1 : 0,
                duration: Motion.of(context, Motion.medium),
                child: IgnorePointer(
                  ignoring: !controls,
                  child: _locked
                      ? LockedControls(onUnlock: () => _setLocked(false))
                      : PlayerControls(
                          title: _item.title,
                          subtitle: _queue.length > 1
                              ? '${_index + 1} of ${_queue.length}'
                              : null,
                          ready: _ready,
                          buffering: buffering,
                          playing: controller?.value.isPlaying ?? false,
                          position: _drag != null
                              ? Duration(milliseconds: _drag!.round())
                              : controller?.value.position ?? Duration.zero,
                          duration: controller?.value.duration ?? Duration.zero,
                          speed: _speed,
                          seekSeconds: seek,
                          queueOpen: _showQueue,
                          subtitlesOn: _subtitles.isNotEmpty && _subtitlesOn,
                          onClose: () => Navigator.pop(context),
                          onPlayPause: _togglePlay,
                          onSeekBy: _seekBy,
                          onDrag: (v) => setState(() => _drag = v),
                          onDragEnd: (v) async {
                            await controller
                                ?.seekTo(Duration(milliseconds: v.round()));
                            if (!mounted) return;
                            setState(() => _drag = null);
                            // The slider takes focus and the arrow keys.
                            _focusNode.requestFocus();
                            _scheduleHide();
                          },
                          onSpeed: _setSpeed,
                          onSpeedMenuOpened: () => _hideTimer?.cancel(),
                          onSpeedMenuClosed: _scheduleHide,
                          onPrevious:
                              _index > 0 ? () => _playAt(_index - 1) : null,
                          onNext: _hasNext ? () => _playAt(_index + 1) : null,
                          onQueue: _queue.length > 1
                              ? () => setState(() => _showQueue = !_showQueue)
                              : null,
                          onLock: () => _setLocked(true),
                          onSubtitles: _openSubtitles,
                          onOptions: _openOptions,
                          onFit: () => _setFit(VideoFit.values[
                              (_fit.index + 1) % VideoFit.values.length]),
                          onRotate: _mobile
                              ? () => _orient(!(_landscape ?? true))
                              : null,
                          onFullscreen: _mobile
                              ? null
                              : () => _setFullscreen(!_fullscreen),
                          fullscreen: _fullscreen,
                        ),
                ),
              ),
              if (_boosting)
                const PlayerHud(icon: AppIcons.speed, text: '2× speed')
              else if (_hud case final hud? when !pip)
                PlayerHud(icon: hud.icon, text: hud.text, level: hud.level),
              if (_showQueue && !pip)
                UpNextPanel(
                  queue: _queue,
                  index: _index,
                  onSelect: _playAt,
                  onClose: () => setState(() => _showQueue = false),
                  onReorder: (from, to) => setState(() {
                    final current = _item;
                    _queue.insert(to, _queue.removeAt(from));
                    _index = _queue.indexWhere((m) => identical(m, current));
                    _updateSystemQueue();
                  }),
                  onRemove: (i) => setState(() {
                    _queue.removeAt(i);
                    if (i < _index) _index--;
                    _updateSystemQueue();
                  }),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return AmbientScaffold(
      body: StatusView(
        icon: AppIcons.error,
        title: "This video can't be played here",
        message: _error,
        action: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back')),
            if (_hasNext)
              OutlinedButton.icon(
                icon: const Icon(AppIcons.next),
                label: const Text('Play next'),
                onPressed: () => _playAt(_index + 1),
              ),
            FilledButton.icon(
              icon: const Icon(AppIcons.openExternal),
              label: const Text('Open with another app'),
              onPressed: () => openWithSystemPlayer(context, _item.uri),
            ),
          ],
        ),
      ),
    );
  }
}

/// Subtitle line over the video, in the size and style set in Settings.
class SubtitleText extends StatelessWidget {
  final String text;

  /// Moves up while the controls are showing.
  final bool raised;
  const SubtitleText(this.text, {super.key, this.raised = false});

  static final _rtl = RegExp(r'[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]');

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;
    return IgnorePointer(
      child: SafeArea(
        child: AnimatedPadding(
          duration: Motion.of(context, Motion.medium),
          padding: EdgeInsets.fromLTRB(24, 24, 24, raised ? 124 : 24),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: settings.subtitleBackground
                    ? const Color(0xB3000000)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  textDirection: _rtl.hasMatch(text)
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: settings.subtitleFontSize,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    shadows: const [
                      Shadow(blurRadius: 3, offset: Offset(0, 1)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Short-lived message over the video: volume, brightness, seek, speed.
class PlayerHud extends StatelessWidget {
  final IconData icon;
  final String text;
  final double? level;
  const PlayerHud({required this.icon, required this.text, this.level});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SafeArea(
        minimum: const EdgeInsets.all(20),
        child: Align(
          alignment: Alignment.topCenter,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xCC18181B),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: Colors.white),
                  const SizedBox(width: 10),
                  if (level case final level?) ...[
                    SizedBox(
                      width: 110,
                      child: LinearProgressIndicator(
                        value: level,
                        minHeight: 3,
                        color: Colors.white,
                        backgroundColor: Colors.white24,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Text(text,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onLess;
  final VoidCallback? onMore;
  const _Stepper(
      {required this.label, required this.value, this.onLess, this.onMore});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 22, right: 10),
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Less: $label',
            onPressed: onLess,
            icon: const Icon(AppIcons.minus, size: 18),
          ),
          SizedBox(
            width: 68,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(fontSize: 14)),
            ),
          ),
          IconButton(
            tooltip: 'More: $label',
            onPressed: onMore,
            icon: const Icon(AppIcons.add, size: 18),
          ),
        ],
      ),
    );
  }
}

/// All that shows while the screen is locked against touches.
class LockedControls extends StatelessWidget {
  final VoidCallback onUnlock;
  const LockedControls({super.key, required this.onUnlock});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.all(28),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF202124),
            foregroundColor: Colors.white,
          ),
          icon: const Icon(AppIcons.unlock),
          label: const Text('Unlock controls'),
          onPressed: onUnlock,
        ),
      ),
    );
  }
}

/// Player controls. Stateless, so any playback engine can drive it.
class PlayerControls extends StatelessWidget {
  static const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

  final String title;
  final String? subtitle;
  final bool ready;
  final bool playing;
  final Duration position;
  final Duration duration;
  final double speed;
  final int seekSeconds;
  final bool queueOpen;
  final bool subtitlesOn;
  final bool buffering;
  final double bufferedFraction;
  final String navigationItemLabel;
  final VoidCallback onClose;
  final VoidCallback onPlayPause;
  final ValueChanged<int> onSeekBy;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final ValueChanged<double> onSpeed;
  final VoidCallback? onSpeedMenuOpened;
  final VoidCallback? onSpeedMenuClosed;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onQueue;
  final VoidCallback? onLock;
  final VoidCallback? onSubtitles;
  final VoidCallback? onOptions;
  final VoidCallback? onFit;
  final VoidCallback? onRotate;
  final VoidCallback? onFullscreen;
  final bool fullscreen;

  const PlayerControls({
    super.key,
    required this.title,
    this.subtitle,
    required this.ready,
    required this.playing,
    required this.position,
    required this.duration,
    required this.speed,
    required this.seekSeconds,
    this.queueOpen = false,
    this.subtitlesOn = false,
    this.buffering = false,
    this.bufferedFraction = 0,
    this.navigationItemLabel = 'video',
    required this.onClose,
    required this.onPlayPause,
    required this.onSeekBy,
    required this.onDrag,
    required this.onDragEnd,
    required this.onSpeed,
    this.onSpeedMenuOpened,
    this.onSpeedMenuClosed,
    this.onPrevious,
    this.onNext,
    this.onQueue,
    this.onLock,
    this.onSubtitles,
    this.onOptions,
    this.onFit,
    this.onRotate,
    this.onFullscreen,
    this.fullscreen = false,
  });

  static Widget _icon(IconData icon, String tooltip, VoidCallback? onPressed,
          {Color? color}) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        color: color ?? Colors.white,
        icon: Icon(icon, size: 21),
      );

  @override
  Widget build(BuildContext context) {
    final max = duration.inMilliseconds.toDouble();
    final enabled = ready && max > 0;
    final accent = Theme.of(context).colorScheme.primary;
    const time = TextStyle(
      color: Colors.white,
      fontSize: 13,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Stack(fit: StackFit.expand, children: [
      const IgnorePointer(
          child: DecoratedBox(
              decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xB3000000),
            Colors.transparent,
            Colors.transparent,
            Color(0xD9000000),
          ],
          stops: [0, 0.3, 0.6, 1],
        ),
      ))),
      SafeArea(
        // Stay clear of the queue when it opens at the side.
        minimum: EdgeInsets.fromLTRB(12, 10,
            queueOpen && UpNextPanel.fitsBeside(context) ? 392 : 12, 14),
        child: Column(
          children: [
            Row(
              children: [
                _icon(AppIcons.chevronDown, 'Close player', onClose),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600),
                      ),
                      if (subtitle != null)
                        Text(subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                if (onSubtitles != null)
                  _icon(AppIcons.captions, 'Subtitles', onSubtitles,
                      color: subtitlesOn ? accent : null),
                if (onOptions != null)
                  _icon(AppIcons.tune, 'Playback options', onOptions),
              ],
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _SeekButton(
                          forward: false,
                          seconds: seekSeconds,
                          onPressed: () => onSeekBy(-seekSeconds)),
                      const SizedBox(width: 36),
                      if (buffering)
                        const SizedBox(
                          width: 76,
                          height: 76,
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else
                        IconButton(
                          tooltip: playing ? 'Pause' : 'Play',
                          constraints: const BoxConstraints.tightFor(
                              width: 76, height: 76),
                          onPressed: ready ? onPlayPause : null,
                          icon: AnimatedSwitcher(
                            duration: Motion.of(context, Motion.short),
                            child: Icon(
                              playing ? AppIcons.pause : AppIcons.play,
                              key: ValueKey(playing),
                              size: 46,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      const SizedBox(width: 36),
                      _SeekButton(
                          forward: true,
                          seconds: seekSeconds,
                          onPressed: () => onSeekBy(seekSeconds)),
                    ],
                  ),
                ),
              ),
            ),
            LayoutBuilder(builder: (context, box) {
              // Narrow screens reach speed and picture size via the options.
              final wide = box.maxWidth >= 460;
              return Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 8),
                        Text(_LocalPlayerPageState._format(position),
                            textScaler: TextScaler.noScaling, style: time),
                        Expanded(
                          child: SizedBox(
                            height: 32,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                inactiveTrackColor: Colors.white24,
                                secondaryActiveTrackColor: Colors.white54,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 5),
                              ),
                              child: Slider(
                                value: enabled
                                    ? position.inMilliseconds
                                        .toDouble()
                                        .clamp(0.0, max)
                                    : 0,
                                max: enabled ? max : 1,
                                secondaryTrackValue:
                                    enabled && bufferedFraction > 0
                                        ? bufferedFraction.clamp(0.0, 1.0) * max
                                        : null,
                                semanticFormatterCallback: (v) =>
                                    _LocalPlayerPageState._format(
                                        Duration(milliseconds: v.round())),
                                onChanged: enabled ? onDrag : null,
                                onChangeEnd: enabled ? onDragEnd : null,
                              ),
                            ),
                          ),
                        ),
                        Text(_LocalPlayerPageState._format(duration),
                            textScaler: TextScaler.noScaling, style: time),
                        const SizedBox(width: 8),
                      ],
                    ),
                    Row(
                      children: [
                        if (onLock != null)
                          _icon(AppIcons.lock, 'Lock controls', onLock),
                        if (onRotate != null)
                          _icon(AppIcons.rotate, 'Rotate', onRotate),
                        if (onFit != null && wide)
                          _icon(AppIcons.fit, 'Picture size', onFit),
                        if (onFullscreen != null)
                          _icon(
                            fullscreen
                                ? Icons.fullscreen_exit
                                : Icons.fullscreen,
                            fullscreen ? 'Exit fullscreen' : 'Fullscreen',
                            onFullscreen,
                          ),
                        const Spacer(),
                        if (wide || onOptions == null)
                          PopupMenuButton<double>(
                            tooltip: 'Playback speed',
                            initialValue: speed,
                            onOpened: onSpeedMenuOpened,
                            onCanceled: onSpeedMenuClosed,
                            onSelected: (value) {
                              onSpeed(value);
                              onSpeedMenuClosed?.call();
                            },
                            itemBuilder: (_) => [
                              for (final s in speeds)
                                PopupMenuItem(value: s, child: Text('$s×')),
                            ],
                            child: SizedBox(
                              width: 56,
                              height: 48,
                              child: Center(
                                child: Text('$speed×',
                                    textScaler: TextScaler.noScaling,
                                    style: time.copyWith(
                                        fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ),
                        if (onPrevious != null || onNext != null) ...[
                          _icon(AppIcons.previous,
                              'Previous $navigationItemLabel', onPrevious),
                          _icon(AppIcons.next, 'Next $navigationItemLabel',
                              onNext),
                        ],
                        if (onQueue != null)
                          _icon(AppIcons.queue, 'Up next', onQueue,
                              color: queueOpen ? accent : null),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    ]);
  }
}

class _SeekButton extends StatelessWidget {
  final bool forward;
  final int seconds;
  final VoidCallback onPressed;
  const _SeekButton(
      {required this.forward, required this.seconds, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '${forward ? 'Forward' : 'Back'} $seconds seconds',
      constraints: const BoxConstraints.tightFor(width: 60, height: 60),
      onPressed: onPressed,
      icon: Stack(
        alignment: Alignment.center,
        children: [
          Icon(forward ? AppIcons.seekForward : AppIcons.seekBack,
              size: 36, color: Colors.white),
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              '$seconds',
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Up Next panel: side panel on wide screens, bottom panel on phones
/// held upright.
class UpNextPanel extends StatelessWidget {
  final List<MediaItem> queue;
  final int index;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onRemove;
  final void Function(int from, int to) onReorder;
  final VoidCallback onClose;

  const UpNextPanel({
    super.key,
    required this.queue,
    required this.index,
    required this.onSelect,
    required this.onRemove,
    required this.onReorder,
    required this.onClose,
  });

  /// Whether the controls still have room next to the open panel.
  static bool fitsBeside(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 760;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final side = size.width > 600;
    final accent = Theme.of(context).colorScheme.primary;
    return Align(
      alignment: side ? Alignment.centerRight : Alignment.bottomCenter,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: Motion.of(context, const Duration(milliseconds: 420)),
        curve: Motion.enter,
        builder: (_, t, child) => Transform.translate(
          offset: side ? Offset(t * 380, 0) : Offset(0, t * 400),
          child: child,
        ),
        child: SafeArea(
          minimum: const EdgeInsets.all(16),
          child: SizedBox(
            width: side ? 360 : double.infinity,
            height: side ? double.infinity : size.height * 0.6,
            // Absorbs taps so the video underneath doesn't react.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('Up next',
                                style: Theme.of(context).textTheme.titleLarge),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: onClose,
                            icon: const Icon(AppIcons.close, size: 20),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: ReorderableListView.builder(
                          buildDefaultDragHandles: false,
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                          itemCount: queue.length,
                          onReorderItem: onReorder,
                          itemBuilder: (context, i) {
                            final item = queue[i];
                            final current = i == index;
                            return ReorderableDelayedDragStartListener(
                              key: ObjectKey(item),
                              index: i,
                              child: ListTile(
                                selected: current,
                                selectedTileColor:
                                    Colors.white.withValues(alpha: 0.14),
                                selectedColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                leading: Icon(
                                  current
                                      ? AppIcons.playCircleFill
                                      : item.isNetwork
                                          ? AppIcons.link
                                          : AppIcons.film,
                                  color: current ? accent : Colors.white,
                                ),
                                title: Text(item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                trailing: current
                                    ? null
                                    : IconButton(
                                        tooltip: 'Remove from queue',
                                        onPressed: () => onRemove(i),
                                        icon: const Icon(AppIcons.close,
                                            size: 18),
                                      ),
                                onTap: current ? null : () => onSelect(i),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
