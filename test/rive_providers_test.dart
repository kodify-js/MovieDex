import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/api/contentproviders/rive_providers/rive.dart';

void main() {
  test('retries unreachable Rive API requests through cors.dev', () async {
    final content = ContentProvider(
      id: 123,
      type: 'tv',
      title: 'Example',
      seasonNumber: 2,
      episodeNumber: 3,
    );
    final relayed = <Uri>[];

    await http.runWithClient(() async {
      await content.loadRiveProviders();
      await content.providers.single.getStream();
    },
        () => MockClient((request) async {
              if (request.url.host == 'scrapper.rivestream.app') {
                expect(request.url.scheme, 'https');
                throw http.ClientException('Connection failed', request.url);
              }
              expect(request.url.host, 'proxy.cors.dev');
              final destination = Uri.parse(request.url.pathSegments.single);
              relayed.add(destination);
              return http.Response(
                  destination.path == '/api/providers'
                      ? '{"data":["astron"]}'
                      : '{"data":{"sources":[]}}',
                  200);
            }));

    expect(relayed.map((uri) => uri.path), ['/api/providers', '/api/provider']);
    expect(relayed.last.queryParameters, {
      'provider': 'astron',
      'id': '123',
      'season': '2',
      'episode': '3',
    });
  });

  test('registers only Rive and keeps reported servers last', () async {
    final content = ContentProvider(
      id: 123,
      type: 'tv',
      title: 'Example',
      seasonNumber: 2,
      episodeNumber: 3,
    );

    await http.runWithClient(
      content.loadRiveProviders,
      () => MockClient(
        (_) async => http.Response(
            '{"data":["nomis","kaizo","faye","astron","faya","vaultis"]}', 200),
      ),
    );

    expect(content.providers.map((provider) => provider.name), [
      'kaizo',
      'astron',
      'vaultis',
      'nomis',
      'faye',
      'faya',
    ]);
    expect(content.riveProviders.first.seasonNumber, 2);
    expect(content.riveProviders.first.episodeNumber, 3);
  });

  test('uses direct Rive URLs for playlist requests and quality options',
      () async {
    const labeledUrl = 'https://media.example/1080/index_266.m3u8?token=a%2Fb';
    const numericUrl = 'https://media.example/720/index_266.m3u8';
    const unwrappedUrl = 'https://media.example/480/index_266.m3u8?url=keep';
    const referer = 'https://origin.example/embed/123';
    const userAgent = 'Rive test player';

    String wrap(String url) => Uri.https('cors.corsflix.net', '/m3u8', {
          'url': url,
          'headers': jsonEncode({'Referer': referer, 'User-Agent': userAgent}),
        }).toString();

    final rive = Rive(id: 123, type: 'movie', name: 'fortress');
    final streams = await http.runWithClient(
      rive.getStream,
      () => MockClient((request) async {
        if (request.url.path == '/api/provider') {
          return http.Response(
            jsonEncode({
              'data': {
                'sources': [
                  {'quality': '1080p | English', 'url': wrap(labeledUrl)},
                  {'quality': '720p', 'url': wrap(numericUrl)},
                  {
                    'quality': '480p',
                    'url': unwrappedUrl,
                    'headers': {'Origin': 'https://alternate.example'},
                  },
                ],
                'captions': [],
              },
            }),
            200,
          );
        }
        expect(request.url.toString(), labeledUrl);
        expect(request.headers['referer'], referer);
        expect(request.headers['user-agent'], userAgent);
        expect(request.headers['origin'], 'https://origin.example');
        return http.Response('#EXTM3U\n#EXTINF:10,\nsegment.ts\n', 200);
      }),
    );

    expect(streams.map((stream) => stream.url), [labeledUrl, numericUrl]);
    expect(streams.first.baseUrl, referer);
    expect(streams.first.sources.single.url, labeledUrl);
    expect(streams.first.headersFor(labeledUrl)['user-agent'], userAgent);
    expect(streams.last.sources.map((source) => source.url), [
      numericUrl,
      unwrappedUrl,
    ]);
    expect(streams.last.headersFor(numericUrl)['referer'], referer);
    expect(streams.last.headersFor(unwrappedUrl), {
      'origin': 'https://alternate.example',
      'referer': 'https://rivestream.app',
    });
  });
}
