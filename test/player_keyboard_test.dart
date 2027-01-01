import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/components/content_player.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:moviedex/widgets/player_keyboard.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _FakeVideo extends VideoPlayerPlatform {
  bool playing = false;
  double volume = 1;
  double speed = 1;
  bool loads = true;
  Duration position = Duration.zero;

  @override
  Future<void> init() async {}
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => loads
      ? Stream.value(VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 100),
          size: const Size(1600, 900),
        ))
      : const Stream.empty();
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool value) async {}
  @override
  Future<void> play(int playerId) async => playing = true;
  @override
  Future<void> pause(int playerId) async => playing = false;
  @override
  Future<void> setVolume(int playerId, double value) async => volume = value;
  @override
  Future<void> setPlaybackSpeed(int playerId, double value) async =>
      speed = value;
  @override
  Future<void> seekTo(int playerId, Duration value) async => position = value;
  @override
  Future<Duration> getPosition(int playerId) async => position;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

void main() {
  late _FakeVideo video;

  // In memory: a file write started in a test's fake time never completes.
  setUpAll(() async {
    final settings = await Hive.openBox('settings', bytes: Uint8List(0));
    await settings.put('incognitoMode', true);
    await Hive.openBox('content_progress', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  setUp(() {
    video = _FakeVideo();
    VideoPlayerPlatform.instance = video;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key,
      {String? character}) async {
    await tester.sendKeyEvent(key, character: character);
    await settle(tester);
  }

  /// Checks that hold for both players, which have a 100 s video open.
  Future<void> checkCommonKeys(WidgetTester tester) async {
    expect(video.playing, isTrue);
    await press(tester, LogicalKeyboardKey.space);
    expect(video.playing, isFalse);
    await press(tester, LogicalKeyboardKey.keyK);
    expect(video.playing, isTrue);

    await press(tester, LogicalKeyboardKey.digit5, character: '5');
    expect(video.position, const Duration(seconds: 50));
    await press(tester, LogicalKeyboardKey.arrowRight);
    final forward = video.position;
    expect(forward, greaterThan(const Duration(seconds: 50)));
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(video.position, const Duration(seconds: 50));

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(video.volume, closeTo(0.9, 0.001));
    expect(find.text('90%'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyM);
    expect(video.volume, 0);
    await press(tester, LogicalKeyboardKey.keyM);
    expect(video.volume, closeTo(0.9, 0.001));

    await press(tester, LogicalKeyboardKey.period, character: '>');
    expect(video.speed, 1.25);
    await press(tester, LogicalKeyboardKey.comma, character: '<');
    expect(video.speed, 1);

    // Holding Space toggles once.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(video.playing, isFalse);

    // Locked: only L works.
    await press(tester, LogicalKeyboardKey.keyL);
    await press(tester, LogicalKeyboardKey.space);
    expect(video.playing, isFalse);
    await press(tester, LogicalKeyboardKey.keyL);
    await press(tester, LogicalKeyboardKey.space);
    expect(video.playing, isTrue);

    // Help opens, closes with Esc, and gives the keys back.
    await press(tester, LogicalKeyboardKey.slash, character: '?');
    expect(find.text('Keyboard shortcuts'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Keyboard shortcuts'), findsNothing);
    await press(tester, LogicalKeyboardKey.space);
    expect(video.playing, isFalse);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> openStreamingPlayer(WidgetTester tester,
      {Duration? startPosition,
      ValueChanged<Duration?>? onUseWebPlayer}) async {
    await tester.pumpWidget(MaterialApp(
      home: ContentPlayer(
        data: Contentclass(
          id: 1,
          backdrop: '',
          title: 'Example',
          language: 'en',
          genres: [],
          type: 'movie',
          description: '',
          poster: '',
        ),
        streams: [
          StreamClass(
              language: 'original',
              url: 'https://example.com/a.m3u8',
              sources: []),
        ],
        contentType: 'movie',
        title: 'Example',
        servers: const [],
        currentServerIndex: 0,
        startPosition: startPosition,
        onUseWebPlayer: onUseWebPlayer,
      ),
    ));
    await settle(tester);
  }

  testWidgets('speed selection works after the controls would auto-hide',
      (tester) async {
    await openStreamingPlayer(tester);
    await tester.tap(find.text('1.0×'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    await tester.tap(find.text('1.5×'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 250));
    expect(video.speed, 1.5);
    expect(find.text('1.5×'), findsOneWidget);

    await tester.tap(find.text('1.5×'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('1.5×'), findsNothing);
    await close(tester);
  });

  testWidgets('streaming player', (tester) async {
    await openStreamingPlayer(tester);
    await checkCommonKeys(tester);

    // Dragging the seek bar must not take the arrow keys away.
    await tester.tap(find.byType(Slider).first);
    await settle(tester);
    await press(tester, LogicalKeyboardKey.digit2, character: '2');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(video.position, greaterThan(const Duration(seconds: 20)));
    expect(video.position, lessThan(const Duration(seconds: 60)));
    await close(tester);
  });

  testWidgets('downloads player', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: LocalPlayerPage(
        queue: [MediaItem(uri: 'https://example.com/a.mp4', title: 'Example')],
        index: 0,
        remember: false,
      ),
    ));
    await settle(tester);
    await checkCommonKeys(tester);
    await close(tester);
  });

  testWidgets('loading spinner sits between the seek buttons', (tester) async {
    video.loads = false;
    tester.view.physicalSize = const Size(1200, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: LocalPlayerPage(
        queue: [
          MediaItem(uri: 'https://example.com/a.mp4', title: 'A'),
          MediaItem(uri: 'https://example.com/b.mp4', title: 'B'),
        ],
        remember: false,
      ),
    ));
    await settle(tester);
    for (var open = 0; open < 2; open++) {
      // One spinner only, also while the queue moves the controls aside.
      final spinner = tester.getCenter(find.byType(CircularProgressIndicator));
      final back = tester.getCenter(find.byTooltip('Back 10 seconds'));
      final forward = tester.getCenter(find.byTooltip('Forward 10 seconds'));
      expect(spinner.dx, closeTo((back.dx + forward.dx) / 2, 0.5));
      expect(spinner.dy, closeTo(back.dy, 0.5));
      await press(tester, LogicalKeyboardKey.keyE);
    }
    await close(tester);
  });

  testWidgets('switching to the web player keeps the position', (tester) async {
    Duration? handedOver;
    await openStreamingPlayer(tester,
        startPosition: const Duration(seconds: 40),
        onUseWebPlayer: (position) => handedOver = position);
    expect(video.position, const Duration(seconds: 40));
    expect(video.playing, isTrue);

    await tester.tap(find.byTooltip('Playback options'));
    await tester.pump(const Duration(milliseconds: 600));
    final option = find.textContaining('Use web player');
    await tester.ensureVisible(option);
    await settle(tester);
    await tester.tap(option);
    await settle(tester);
    expect(handedOver, const Duration(seconds: 40));
    expect(video.playing, isFalse);
    await close(tester);
  });

  test('speed steps stop at the ends', () {
    const speeds = [0.5, 1.0, 2.0];
    expect(stepSpeed(speeds, 1, faster: true), 2);
    expect(stepSpeed(speeds, 2, faster: true), 2);
    expect(stepSpeed(speeds, 0.5, faster: false), 0.5);
  });
}
