import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moviedex/api/contentproviders/anime_providers/anivault.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:video_player/video_player.dart';

void main() {
  test('AniVault is excluded from playback and download choices', () {
    for (final isDownloadMode in [false, true]) {
      for (final isAnime in [false, true]) {
        final providers = ContentProvider(
          id: 1,
          title: 'Example',
          type: 'tv',
          isAnime: isAnime,
          isDownloadMode: isDownloadMode,
        ).providers.whereType<AniVault>();
        expect(providers, isEmpty);
      }
    }
  });

  test('matches the title ID and returns HLS mirrors, qualities and captions',
      () async {
    final logs = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = previousDebugPrint);

    final provider = AniVault(
      title: 'Fun & Games',
      type: 'tv',
      episodeNumber: 3,
    );
    final requests = <String>[];
    final streams = await http.runWithClient(provider.getStream, () {
      return MockClient((request) async {
        requests.add(request.url.path);
        switch (request.url.path) {
          case '/api/search':
            expect(request.method, 'GET');
            expect(request.url.queryParameters, {'keyword': 'Fun & Games'});
            return _json([
              {'id': 'special', 'name': 'Fun & Games Special'},
              {
                'id': 'series-id',
                'watchCode': 'different-code',
                'name': 'Another Display Title',
                'romanizedName': 'Fun & Games',
                'format': 'Series',
              },
            ]);
          case '/api/titles/series-id/episodes/3':
            expect(request.method, 'POST');
            return _json({
              'tracks': [
                {
                  'track': 'ssub',
                  'streams': [
                    {
                      'url': 'https://media.example/sub/master.m3u8?token=abc',
                      'captions': [
                        {
                          'src': 'https://media.example/forced.jpeg',
                          'language': 'en',
                          'label': 'English (Forced)',
                        },
                        {
                          'src': 'https://media.example/english.jpeg',
                          'language': 'en',
                          'label': 'English',
                          'default': true,
                        },
                      ],
                    },
                    {'url': 'https://media.example/mirror.m3u8'},
                    {
                      'url': 'https://media.example/expired.m3u8',
                      'expires_at': '2000-01-01T00:00:00Z',
                    },
                  ],
                },
                {
                  'track': 'dub',
                  'streams': [
                    {'url': 'https://media.example/dub.m3u8'},
                  ],
                },
              ],
            });
          case '/sub/master.m3u8':
            expect(request.url.queryParameters['token'], 'abc');
            expect(request.headers['referer'], 'https://anivault.tv/');
            return http.Response('''#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1280x720
720/index.m3u8
''', 200);
          case '/mirror.m3u8':
          case '/dub.m3u8':
            return http.Response('', 503);
          default:
            fail('Unexpected request ${request.url}');
        }
      });
    });

    expect(
        requests.take(2), ['/api/search', '/api/titles/series-id/episodes/3']);
    expect(requests, isNot(contains('/expired.m3u8')));
    expect(streams.map((stream) => stream.language), ['Sub', 'Sub (2)', 'Dub']);
    expect(streams.first.formatHint, VideoFormat.hls);
    expect(streams.first.baseUrl, 'https://anivault.tv');
    expect(
        streams.first.url, 'https://media.example/sub/master.m3u8?token=abc');
    expect(streams.first.sources.single.quality, '720');
    expect(streams.first.sources.single.url,
        'https://media.example/sub/720/index.m3u8');
    expect(streams.first.subtitles!.first.label, 'English');
    expect(streams.first.subtitles!.first.url,
        'https://media.example/english.jpeg');
    expect(streams.last.sources, isEmpty);
    expect(streams.last.url, 'https://media.example/dub.m3u8');
    expect(logs, contains(contains('Matched title ID series-id')));
    expect(logs,
        contains(contains('POST /api/titles/series-id/episodes/3 HTTP 200')));
    expect(
        logs, contains(contains('Dub playlist host=media.example HTTP 503')));
    expect(logs, contains(contains('Sub (3) skipped because it expired')));
    expect(logs.join('\n'), isNot(contains('token=abc')));
    expect(logs.join('\n'), isNot(contains('/sub/master.m3u8')));
  });

  test('later seasons use the season title and keep the selected episode',
      () async {
    final provider = AniVault(
      title: 'Example',
      type: 'tv',
      seasonNumber: 2,
      episodeNumber: 4,
    );
    final requests = <String>[];
    final streams = await http.runWithClient(provider.getStream, () {
      return MockClient((request) async {
        final key = request.url.queryParameters['keyword'] ?? request.url.path;
        requests.add(key);
        switch (key) {
          case 'Example Season 2':
            return _json([]);
          case 'Example':
            return _json([
              {'id': 'first', 'name': 'Example'},
              {'id': 'second', 'name': 'Example 2nd Season'},
            ]);
          case '/api/titles/second/episodes/4':
            expect(request.method, 'POST');
            return http.Response('', 404);
          default:
            fail('Unexpected request ${request.url}');
        }
      });
    });

    expect(requests,
        ['Example Season 2', 'Example', '/api/titles/second/episodes/4']);
    expect(streams, isEmpty);
  });
}

http.Response _json(Object data) => http.Response(
      jsonEncode(data),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
