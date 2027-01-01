import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/services/system_media_playback.dart';
import 'package:video_player/video_player.dart';

class _Player extends VideoPlayerController {
  _Player() : super.networkUrl(Uri.parse('https://example.test/movie.mp4')) {
    value = value.copyWith(
      isInitialized: true,
      duration: const Duration(minutes: 2),
    );
  }

  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);

  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);

  @override
  Future<void> seekTo(Duration position) async =>
      value = value.copyWith(position: position);
}

void main() {
  testWidgets('publishes and clears now playing for the active video',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('moviedex/now_playing');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final media = SystemMediaPlayback();
    addTearDown(media.detach);
    final controller = _Player();
    final nextController = _Player();
    addTearDown(controller.dispose);
    addTearDown(nextController.dispose);
    var skips = 0;

    media.attach(controller,
        title: 'Movie',
        subtitle: 'Season 1, episode 2',
        poster: 'https://example.test/poster.jpg',
        next: () => skips++);
    expect(calls, isEmpty);
    await controller.play();
    final update = calls.single;
    expect(update.method, 'update');
    expect(update.arguments['title'], 'Movie');
    expect(update.arguments['subtitle'], 'Season 1, episode 2');
    expect(update.arguments['poster'], 'https://example.test/poster.jpg');
    expect(update.arguments['state'], 'playing');
    expect(update.arguments['next'], isTrue);
    final token = update.arguments['token'];

    Future<void> command(String method, {Object? position, Object? owner}) {
      return messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, {
          'token': owner ?? token,
          'position': position,
        })),
        (_) {},
      );
    }

    await command('pause');
    expect(controller.value.isPlaying, isFalse);
    expect(calls.last.arguments['state'], 'paused');
    await command('seek', position: 180000);
    expect(controller.value.position, const Duration(minutes: 2));
    await command('next');
    expect(skips, 1);

    media.attach(nextController, title: 'Next movie');
    expect(calls.last.method, 'clear');
    await command('play');
    expect(nextController.value.isPlaying, isFalse);
    await nextController.play();
    final newToken = calls.last.arguments['token'];
    expect(newToken, isNot(token));

    media.detach();
    expect(calls.last.method, 'clear');
    expect(calls.last.arguments['token'], newToken);
  });
}
