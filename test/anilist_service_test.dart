import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/contentproviders/anime_providers/shonen.dart';
import 'package:moviedex/services/anilist_service.dart';

/// A season of weekly episodes.
List<Episode> _season(int season, int count, DateTime start,
        {int firstNumber = 1}) =>
    [
      for (var i = 0; i < count; i++)
        Episode(
          id: 0,
          name: '',
          episode: firstNumber + i,
          season: season,
          description: '',
          airDate: DateTime(start.year, start.month, start.day + 7 * i)
              .toIso8601String(),
          image: '',
        ),
    ];

AniListEntry _entry(int id, int? episodes, DateTime start,
        {String format = 'TV'}) =>
    AniListEntry(id: id, episodes: episodes, start: start, format: format);

Map<String, Object?> _media(int id, String title, int episodes, List<int> date,
        {String format = 'TV', int? sequel}) =>
    {
      'id': id,
      'format': format,
      'episodes': episodes,
      'startDate': {'year': date[0], 'month': date[1], 'day': date[2]},
      'title': {'english': title},
      'synonyms': [],
      'relations': {
        'edges': [
          if (sequel != null)
            {
              'relationType': 'SEQUEL',
              'node': {'id': sequel},
            },
        ],
      },
    };

void main() {
  setUp(AniListService.clearCache);

  (int, int)? locate(List<AniListEntry> series, List<Episode> order, int season,
      int episode) {
    final found = AniListService.locate(
        series: series, order: order, season: season, episode: episode);
    return found == null ? null : (found.id, found.episode);
  }

  test('finds seasons that TMDB joined into one', () {
    final series = [
      _entry(1, 24, DateTime(2020, 10, 3)),
      _entry(9, 1, DateTime(2021, 12, 24), format: 'MOVIE'),
      _entry(2, 23, DateTime(2023, 7, 6)),
      _entry(3, 12, DateTime(2026, 1, 9)),
    ];
    final order = [
      ..._season(1, 24, DateTime(2020, 10, 3)),
      ..._season(1, 23, DateTime(2023, 7, 6), firstNumber: 25),
      // One day before the AniList date.
      ..._season(1, 12, DateTime(2026, 1, 8), firstNumber: 48),
    ];
    expect(locate(series, order, 1, 24), (1, 24));
    expect(locate(series, order, 1, 25), (2, 1));
    expect(locate(series, order, 1, 47), (2, 23));
    expect(locate(series, order, 1, 48), (3, 1));
    expect(locate(series, order, 1, 59), (3, 12));
    expect(locate(series, order, 1, 60), isNull);
  });

  test('counts on through seasons that TMDB made up', () {
    final series = [_entry(1, 148, DateTime(2011, 10, 2))];
    final order = [
      ..._season(1, 62, DateTime(2011, 10, 2)),
      ..._season(2, 74, DateTime(2012, 12, 16)),
      // Some shows keep counting instead of starting at 1, or have no dates.
      for (final item
          in _season(3, 12, DateTime(2014, 7, 7), firstNumber: 137))
        Episode(
            id: 0,
            name: '',
            episode: item.episode,
            season: 3,
            description: '',
            airDate: '',
            image: ''),
    ];
    expect(locate(series, order, 2, 1), (1, 63));
    expect(locate(series, order, 3, 148), (1, 148));
  });

  test('refuses an episode past the end of the matched season', () {
    final series = [_entry(1, 12, DateTime(2020, 1, 5))];
    final order = [
      ..._season(1, 12, DateTime(2020, 1, 5)),
      ..._season(2, 12, DateTime(2022, 1, 5)),
    ];
    expect(locate(series, order, 2, 1), isNull);
  });

  /// Returns the IDs and episodes requested from Shonen.
  Future<Set<String>> requested(Shonen provider,
      {List<Map<String, Object?>> search = const [],
      List<Map<String, Object?>> sequels = const [],
      List<Map<String, Object?>> catalog = const [],
      int aniListStatus = 200}) async {
    final requests = <String>{};
    http.Response json(Object data, [int status = 200]) =>
        http.Response(jsonEncode(data), status,
            headers: {'content-type': 'application/json; charset=utf-8'});
    await http.runWithClient(
      provider.getStream,
      () => MockClient((request) async {
        if (request.url.host == 'graphql.anilist.co') {
          final ids = jsonDecode(request.body)['variables']['ids'] as List?;
          return json({
            'data': {
              'Page': {
                'media': ids == null
                    ? search
                    : [
                        for (final item in sequels)
                          if (ids.contains(item['id'])) item,
                      ],
              },
            },
          }, aniListStatus);
        }
        if (request.url.path == '/suggest') return json(catalog);
        final query = request.url.queryParameters;
        requests.add('${query['id']}:${query['episode']}');
        return http.Response('', 404);
      }),
    );
    return requests;
  }

  test('asks Shonen for the AniList season and episode', () async {
    final provider = Shonen(
      title: 'Example',
      type: 'tv',
      seasonNumber: 1,
      episodeNumber: 14,
      releaseDate: '2020-01-05',
      loadEpisodeOrder: () async => [
        ..._season(1, 12, DateTime(2020, 1, 5)),
        ..._season(1, 12, DateTime(2022, 1, 5), firstNumber: 13),
      ],
    );
    final first = _media(1, 'Example', 12, [2020, 1, 5], sequel: 2);
    expect(
      await requested(provider,
          search: [
            _media(7, 'Example Shorts', 12, [2020, 6, 1]),
            first,
          ],
          sequels: [
            first,
            _media(2, 'Example: Another Name', 12, [2022, 1, 5]),
          ]),
      {'2:2'},
    );
  });

  test('ignores long-vowel marks and punctuation in names', () {
    expect(AniListService.normalizeTitle('Naruto Shippūden'),
        AniListService.normalizeTitle('Naruto: Shippuden'));
  });

  test('matches movies by name, or by release day', () async {
    Shonen movie() => Shonen(
        title: 'Example', type: 'movie', year: 2016, releaseDate: '2016-08-26');
    expect(
      await requested(movie(), search: [
        _media(1, 'Other', 1, [2016, 2, 1], format: 'MOVIE'),
        _media(2, 'Example.', 1, [2016, 8, 26], format: 'MOVIE'),
      ]),
      {'2:1'},
    );
    AniListService.clearCache();
    expect(
      await requested(movie(), search: [
        _media(1, 'Other', 1, [2016, 2, 1], format: 'MOVIE'),
        _media(3, 'Japanese Name', 1, [2016, 8, 26], format: 'MOVIE'),
      ]),
      {'3:1'},
    );
  });

  test('searches for the season by name when AniList is down', () async {
    Future<Set<String>> search(String seasonTitle) => requested(
          Shonen(
            title: 'Example',
            type: 'tv',
            seasonNumber: 2,
            episodeNumber: 3,
            year: 2026,
            releaseDate: '2017-10-03',
            loadEpisodeOrder: () async => [],
          ),
          aniListStatus: 500,
          catalog: [
            {'id': 1, 'title': 'Example', 'meta': 'TV / 2017'},
            {'id': 2, 'title': seasonTitle, 'meta': 'TV / 2026'},
          ],
        );
    expect(await search('Example Season 2'), {'2:3'});
    expect(await search('Example II'), {'2:3'});
  });
}
