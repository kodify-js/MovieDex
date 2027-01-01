import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/services/m3u_playlist.dart';
import 'package:moviedex/services/media_library.dart';

void main() {
  final base = Uri.parse('https://tv.example/lists/all.m3u?token=1');

  test('reads titles, logos and relative addresses', () {
    final items =
        M3uPlaylist.parse('''\uFEFF#EXTM3U x-tvg-url="https://g.example"\r
#EXTINF:-1 tvg-logo="https://img.example/a.png" group-title="News, World",One, Two\r
#EXTVLCOPT:network-caching=1000\r
https://cdn.example/one.m3u8?sig=1\r
#EXTINF:-1 tvg-name="Second",\r
../two.ts\r
#EXTINF:-1,Skipped\r
rtmp://cdn.example/live\r
/three.mp4\r
''', base);
    expect(items.map((i) => i.uri), [
      'https://cdn.example/one.m3u8?sig=1',
      'https://tv.example/two.ts',
      'https://tv.example/three.mp4',
    ]);
    expect(items.map((i) => i.title), ['One, Two', 'Second', 'three']);
    expect(items.first.poster, 'https://img.example/a.png');
    expect(items[1].poster, isNull);
  });

  test('HLS streams and other text are not channel lists', () {
    for (final text in [
      '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow.m3u8',
      '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\na.ts',
      '<html>\nNot found\n</html>',
      '',
    ]) {
      expect(M3uPlaylist.parse(text, base), isEmpty, reason: text);
    }
    expect(M3uPlaylist.parse('https://a.example/1.mp4', base), hasLength(1));
  });

  test('recognises playlist links', () {
    bool check(String s) => M3uPlaylist.mayBePlaylist(Uri.parse(s));
    expect(check('https://a.example/x.m3u'), isTrue);
    expect(check('https://a.example/X.M3U8?t=1'), isTrue);
    expect(check('https://a.example/get.php?type=m3u_plus'), isTrue);
    expect(check('https://a.example/x.mp4'), isFalse);
  });

  test('the playlist flag is stored', () {
    final item = MediaItem.fromLink('$base')!.asPlaylist();
    expect(MediaItem.tryParse(item.toMap())!.isPlaylist, isTrue);
  });

  for (final (name, body, uris) in [
    (
      'a channel list becomes the queue',
      '#EXTM3U\n#EXTINF:-1,A\nhttps://a.example/a.m3u8\n'
          '#EXTINF:-1,B\nhttps://a.example/b.m3u8',
      ['https://a.example/a.m3u8', 'https://a.example/b.m3u8'],
    ),
    (
      'an HLS .m3u link plays directly',
      '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\na.ts',
      ['$base'],
    ),
  ]) {
    testWidgets(name, (tester) async {
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  openMedia(context, [MediaItem.fromLink('$base')!]),
              child: const Text('open'),
            ),
          ),
        ));
        await tester.tap(find.text('open'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final page =
            tester.widget<LocalPlayerPage>(find.byType(LocalPlayerPage));
        expect(page.queue.map((m) => m.uri), uris);
        expect(page.index, 0);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      }, () => MockClient((_) async => http.Response(body, 200)));
    });
  }
}
