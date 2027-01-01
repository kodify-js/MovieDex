import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// Keeps Android's media controls in sync with the active video controller.
final class SystemMediaPlayback {
  static const _channel = MethodChannel('moviedex/now_playing');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static SystemMediaPlayback? _active;
  static int _nextToken = 0;

  VideoPlayerController? _controller;
  int? _token;
  late String _title;
  String? _subtitle;
  String? _poster;
  VoidCallback? _previous;
  VoidCallback? _next;
  final Stopwatch _clock = Stopwatch();
  ({
    String state,
    int duration,
    double speed,
    bool previous,
    bool next
  })? _published;
  int _publishedPosition = 0;

  void attach(
    VideoPlayerController controller, {
    required String title,
    String? subtitle,
    String? poster,
    VoidCallback? previous,
    VoidCallback? next,
  }) {
    if (!supported) return;
    detach();
    _active?.detach();
    _active = this;
    _token = ++_nextToken;
    _controller = controller;
    _title = title;
    _subtitle = subtitle;
    _poster = poster;
    _previous = previous;
    _next = next;
    _channel.setMethodCallHandler(_handleCommand);
    controller.addListener(_publish);
    _publish();
  }

  void updateNavigation({VoidCallback? previous, VoidCallback? next}) {
    _previous = previous;
    _next = next;
    _publish();
  }

  void detach() {
    _controller?.removeListener(_publish);
    _controller = null;
    final token = _token;
    _token = null;
    if (_active == this) {
      _active = null;
      _channel.setMethodCallHandler(null);
    }
    if (token != null && _published != null) {
      unawaited(_invoke('clear', {'token': token}));
    }
    _published = null;
    _clock
      ..stop()
      ..reset();
  }

  void _publish() {
    final value = _controller?.value;
    final token = _token;
    if (value == null || token == null) return;
    if (value.hasError) {
      detach();
      return;
    }
    if (!value.isInitialized || (_published == null && !value.isPlaying)) {
      return;
    }

    final state = value.isPlaying
        ? (value.isBuffering ? 'buffering' : 'playing')
        : 'paused';
    final position = value.position.inMilliseconds;
    final snapshot = (
      state: state,
      duration: value.duration.inMilliseconds,
      speed: value.playbackSpeed,
      previous: _previous != null,
      next: _next != null,
    );
    final expectedPosition = _publishedPosition +
        (_published?.state == 'playing'
            ? _clock.elapsedMilliseconds * snapshot.speed
            : 0);
    if (snapshot == _published && (expectedPosition - position).abs() < 1500) {
      return;
    }
    _published = snapshot;
    _publishedPosition = position;
    _clock
      ..reset()
      ..start();
    unawaited(_invoke('update', {
      'token': token,
      'title': _title,
      'subtitle': _subtitle,
      'poster': _poster,
      'state': snapshot.state,
      'position': position,
      'duration': snapshot.duration,
      'speed': snapshot.speed,
      'previous': snapshot.previous,
      'next': snapshot.next,
    }));
  }

  Future<void> _handleCommand(MethodCall call) async {
    final controller = _controller;
    final arguments = call.arguments;
    if (controller == null ||
        _active != this ||
        arguments is! Map ||
        arguments['token'] != _token ||
        !controller.value.isInitialized) {
      return;
    }
    try {
      switch (call.method) {
        case 'play':
          await controller.play();
        case 'pause':
          await controller.pause();
        case 'stop':
          await controller.pause();
        case 'seek':
          final position = arguments['position'];
          if (position is int) {
            await controller.seekTo(Duration(
              milliseconds:
                  position.clamp(0, controller.value.duration.inMilliseconds),
            ));
          }
        case 'previous':
          _previous?.call();
        case 'next':
          _next?.call();
      }
    } catch (error) {
      debugPrint('System media command failed: $error');
    }
  }

  Future<void> _invoke(String method, Map<String, Object?> arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // A player can still run before the Android bridge is available.
    } on PlatformException catch (error) {
      debugPrint('System media update failed: ${error.code}');
    }
  }
}
