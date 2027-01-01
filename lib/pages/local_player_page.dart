import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// True if the in-app player can play local files on this platform.
bool get canPlayLocalFilesInApp =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows);

/// Opens a downloaded file: in-app where supported, otherwise with the
/// system's default video player.
Future<void> openDownloadedFile(BuildContext context,
    {required String path, required String title}) async {
  if (!File(path).existsSync()) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('File not found. It may have been deleted.')),
    );
    return;
  }
  if (canPlayLocalFilesInApp) {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LocalPlayerPage(filePath: path, title: title),
      ),
    );
    return;
  }
  await openWithSystemPlayer(context, path);
}

Future<void> openWithSystemPlayer(BuildContext context, String path) async {
  try {
    final result = await OpenFilex.open(path, type: 'video/*');
    if (result.type != ResultType.done && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open file: ${result.message}')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open file: $e')),
      );
    }
  }
}

/// Minimal, robust offline player for downloaded files.
class LocalPlayerPage extends StatefulWidget {
  final String filePath;
  final String title;

  const LocalPlayerPage({
    super.key,
    required this.filePath,
    required this.title,
  });

  @override
  State<LocalPlayerPage> createState() => _LocalPlayerPageState();
}

class _LocalPlayerPageState extends State<LocalPlayerPage> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  String? _error;
  bool _showControls = true;
  Timer? _hideTimer;
  Timer? _saveTimer;
  double _speed = 1.0;

  String get _positionKey => 'local_position:${widget.filePath}';

  @override
  void initState() {
    super.initState();
    _speed = SettingsService.instance.defaultPlaybackSpeed;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _controller = VideoPlayerController.file(File(widget.filePath));
    _init();
  }

  Future<void> _init() async {
    try {
      await _controller.initialize();
      final saved = HiveHelper.boxIfOpen('content_progress')?.get(_positionKey);
      if (SettingsService.instance.resumePlayback && saved is int) {
        final position = Duration(milliseconds: saved);
        if (position < _controller.value.duration - const Duration(seconds: 10)) {
          await _controller.seekTo(position);
        }
      }
      await _controller.setPlaybackSpeed(_speed);
      await _controller.play();
      if (SettingsService.instance.keepScreenOn) {
        WakelockPlus.enable().catchError((_) {});
      }
      _controller.addListener(_onTick);
      _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _savePosition());
      if (mounted) setState(() => _initialized = true);
      _scheduleHide();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  void _savePosition() {
    if (!_initialized) return;
    final box = HiveHelper.boxIfOpen('content_progress');
    final value = _controller.value;
    if (box == null) return;
    if (value.duration > Duration.zero &&
        value.position >= value.duration - const Duration(seconds: 5)) {
      box.delete(_positionKey);
    } else {
      box.put(_positionKey, value.position.inMilliseconds);
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controller.value.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHide();
  }

  void _seekBy(int seconds) {
    final target = _controller.value.position + Duration(seconds: seconds);
    _controller.seekTo(target < Duration.zero ? Duration.zero : target);
    _scheduleHide();
  }

  String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  void dispose() {
    _savePosition();
    _hideTimer?.cancel();
    _saveTimer?.cancel();
    _controller.removeListener(_onTick);
    _controller.dispose();
    WakelockPlus.disable().catchError((_) {});
    restoreUiAfterPlayer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seek = SettingsService.instance.seekDuration;
    return Scaffold(
      backgroundColor: Colors.black,
      body: _error != null
          ? _buildError()
          : !_initialized
              ? const Center(child: CircularProgressIndicator())
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleControls,
                  onDoubleTapDown: (details) {
                    final half = MediaQuery.sizeOf(context).width / 2;
                    _seekBy(details.globalPosition.dx < half ? -seek : seek);
                  },
                  onDoubleTap: () {},
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: AspectRatio(
                          aspectRatio: _controller.value.aspectRatio,
                          child: VideoPlayer(_controller),
                        ),
                      ),
                      AnimatedOpacity(
                        opacity: _showControls ? 1 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: IgnorePointer(
                          ignoring: !_showControls,
                          child: _buildControls(seek),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildError() {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.white70, size: 48),
              const SizedBox(height: 16),
              const Text(
                'This file can\'t be played in the app.',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(_error!,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Back'),
                  ),
                  FilledButton.icon(
                    onPressed: () => openWithSystemPlayer(context, widget.filePath),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open with…'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls(int seek) {
    final value = _controller.value;
    final duration = value.duration;
    final position = value.position > duration ? duration : value.position;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black54, Colors.transparent, Colors.transparent, Colors.black87],
          stops: [0, 0.25, 0.65, 1],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                PopupMenuButton<double>(
                  tooltip: 'Playback speed',
                  icon: const Icon(Icons.speed, color: Colors.white),
                  initialValue: _speed,
                  onSelected: (speed) {
                    setState(() => _speed = speed);
                    _controller.setPlaybackSpeed(speed);
                  },
                  itemBuilder: (_) => const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                      .map((s) => PopupMenuItem(value: s, child: Text('${s}x')))
                      .toList(),
                ),
              ],
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.replay_10, color: Colors.white),
                  onPressed: () => _seekBy(-seek),
                ),
                const SizedBox(width: 24),
                IconButton(
                  iconSize: 64,
                  icon: Icon(
                    value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                    color: Colors.white,
                  ),
                  onPressed: () {
                    value.isPlaying ? _controller.pause() : _controller.play();
                    _scheduleHide();
                  },
                ),
                const SizedBox(width: 24),
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.forward_10, color: Colors.white),
                  onPressed: () => _seekBy(seek),
                ),
              ],
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(_format(position), style: const TextStyle(color: Colors.white)),
                  Expanded(
                    child: Slider(
                      value: position.inMilliseconds
                          .toDouble()
                          .clamp(0, duration.inMilliseconds.toDouble().clamp(1, double.infinity)),
                      max: duration.inMilliseconds.toDouble().clamp(1, double.infinity),
                      onChanged: (v) {
                        _controller.seekTo(Duration(milliseconds: v.round()));
                        _scheduleHide();
                      },
                    ),
                  ),
                  Text(_format(duration), style: const TextStyle(color: Colors.white)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
