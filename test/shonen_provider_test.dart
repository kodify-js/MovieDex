import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/contentproviders/anime_providers/shonen.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:video_player/video_player.dart';

void main() {
  test('Shonen is the first server for anime and absent otherwise', () async {
    for (final download in [false, true]) {
      for (final isAnime in [false, true]) {
        final content = ContentProvider(
          id: 1,
          type: 'tv',
          title: 'Example',
          isAnime: isAnime,
          isDownloadMode: download,
        );
        await http.runWithClient(
          content.loadRiveProviders,
          () => MockClient((_) async => _json({
                'data': ['astron'],
              })),
        );
        expect(content.providers.map((provider) => provider.name),
            [if (isAnime) 'Shonen', 'astron']);
      }
    }
  });

  test('only Japanese animation counts as anime', () {
    Contentclass content(String language, List<String> genres) => Contentclass(
          id: 1,
          backdrop: '',
          title: 'Example',
          language: language,
          genres: genres,
          type: 'tv',
          description: '',
          poster: '',
          releaseDate: '2011-10-02',
          seasons: [
            Season(id: 1, season: 1, airDate: '2011-10-02'),
            Season(id: 2, season: 2, airDate: '2013-01-01'),
          ],
        );
    expect(content('ja', ['Animation']).isAnime, isTrue);
    expect(content('en', ['Animation']).isAnime, isFalse);
    expect(content('ja', ['Drama']).isAnime, isFalse);
    expect(content('ja', []).releaseYear(season: 2), 2013);
    expect(content('ja', []).releaseYear(season: 3), isNull);
    expect(content('ja', []).releaseYear(), 2011);
  });

  test('uses the release year and type to tell same-name titles apart',
      () async {
    Future<Set<String?>> requestedIds(String type, int? year) async {
      final ids = <String?>{};
      final provider =
          Shonen(title: 'Example', type: type, episodeNumber: 1, year: year);
      await http.runWithClient(
        provider.getStream,
        () => MockClient((request) async {
          if (request.url.path == '/suggest') {
            return _json([
              {'id': 1, 'title': 'Example', 'meta': 'TV / 1999'},
              {'id': 2, 'title': 'Example (2011)', 'meta': 'TV / 2011'},
              {'id': 3, 'title': 'Example', 'meta': 'Movie / 2011'},
            ]);
          }
          ids.add(request.url.queryParameters['id']);
          return http.Response('', 404);
        }),
      );
      return ids;
    }

    expect(await requestedIds('tv', 1999), {'1'});
    expect(await requestedIds('tv', 2011), {'2'});
    expect(await requestedIds('movie', 2011), {'3'});
    expect(await requestedIds('tv', 2024), isEmpty);
    expect(await requestedIds('tv', null), {'1'});
  });

  test('uses the matching season ID and preserves signed HLS links', () async {
    final provider = Shonen(
      title: 'Example',
      type: 'tv',
      seasonNumber: 2,
      episodeNumber: 3,
    );
    const master = '/api/v1/zoko-media?u=master&e=123&k=dub&s=xyz';
    const variant = '/api/v1/zoko-media?u=720&e=123&k=media&s=abc';

    final streams = await http.runWithClient(provider.getStream, () {
      return MockClient((request) async {
        expect(request.method, 'GET');
        switch (request.url.path) {
          case '/suggest':
            expect(request.url.queryParameters['q'], 'Example Season 2');
            return _json([
              {'id': 1, 'title': 'Example'},
              {'id': 2, 'title': 'Example 2nd Season'},
            ]);
          case '/sources/shonen':
            expect(request.url.queryParameters['id'], '2');
            expect(request.url.queryParameters['episode'], '3');
            if (request.url.queryParameters['language'] == 'sub') {
              return http.Response('', 404);
            }
            expect(request.url.queryParameters['language'], 'dub');
            return _json({
              'data': {
                'source': master,
                'sources': [
                  {'file': master, 'type': 'hls'},
                ],
              },
            });
          case '/api/v1/zoko-media':
            expect(request.url.toString(), 'https://shonen.to$master');
            return http.Response('''#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=1280x720
$variant
''', 200);
          default:
            fail('Unexpected request path ${request.url.path}');
        }
      });
    });

    final stream = streams.single;
    expect(stream.language, 'Dub');
    expect(stream.formatHint, VideoFormat.hls);
    expect(stream.url, 'https://shonen.to$master');
    expect(stream.sources.single.quality, '720');
    expect(stream.sources.single.url, 'https://shonen.to$variant');
  });
}

http.Response _json(Object data) => http.Response(
      jsonEncode(data),
      200,
      headers: {'content-type': 'application/json'},
    );
