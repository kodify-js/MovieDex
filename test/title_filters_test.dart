import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/title_filters.dart';
import 'package:moviedex/api/title_feed.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/title_browser.dart';

Genre genre(String name) =>
    [...browseGenres, ...browseThemes].firstWhere((g) => g.name == name);

Contentclass content(TmdbItem item) => Contentclass(
    id: item['id'],
    backdrop: '',
    title: item['title'],
    language: 'en',
    genres: [],
    type: item['media_type'],
    description: '',
    releaseDate: item['release_date'],
    poster: '');

TmdbItem item(int id, num popularity, [String type = 'movie']) => {
      'id': id,
      'popularity': popularity,
      'title': 'Title $type $id',
      'media_type': type,
    };

void main() {
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('moviedex_filters_test');
    Hive.init(dir.path);
    await HiveHelper.openBox('settings');
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  // The loading indicator never settles.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final now = DateTime(2027, 1, 1);
  const movie = ContentType.movie, tv = ContentType.tv;

  group('discover queries', () {
    test('Action + Rom-com needs every genre, per type', () {
      final f = TitleFilters(genres: {genre('Action'), genre('Rom-com')});
      final movies = f.discoverQueries(movie, now).single;
      expect(movies['with_genres'], '28,35,10749');
      expect(movies.containsKey('with_keywords'), isFalse);
      final shows = f.discoverQueries(tv, now).single;
      expect(shows['with_genres'], '10759,35');
      expect(shows['with_keywords'], '9840');
    });

    test('any of: one query when possible, else one per genre', () {
      final plain = TitleFilters(
          genres: {genre('Action'), genre('Comedy')}, matchAny: true);
      expect(plain.discoverQueries(movie, now).single['with_genres'], '28|35');
      final mixed = TitleFilters(
          genres: {genre('Action'), genre('Rom-com')}, matchAny: true);
      expect([
        for (final q in mixed.discoverQueries(movie, now)) q['with_genres'],
      ], [
        '28',
        '35,10749'
      ]);
      final anime = plain.copyWith(anime: true);
      expect([
        for (final q in anime.discoverQueries(movie, now)) q['with_genres'],
      ], [
        '16,28',
        '16,35'
      ]);
    });

    test('a genre the type lacks', () {
      final f = TitleFilters(genres: {genre('Reality'), genre('Comedy')});
      expect(f.discoverQueries(movie, now), isEmpty);
      expect(
          f.copyWith(matchAny: true).discoverQueries(movie, now), hasLength(1));
      expect(f.copyWith(type: () => movie).genres, {genre('Comedy')});
    });

    test('period, rating, length, language and sorting', () {
      final q = const TitleFilters(
        type: movie,
        period: ReleasePeriod.y1990,
        minRating: 7,
        length: MovieLength.medium,
        language: 'hi',
        sort: TitleSort.newest,
      ).discoverQueries(movie, now).single;
      expect(q['primary_release_date.gte'], '1990-01-01');
      expect(q['primary_release_date.lte'], '1999-12-31');
      expect(q['vote_average.gte'], '7');
      expect(q['with_runtime.gte'], '90');
      expect(q['with_runtime.lte'], '120');
      expect(q['with_original_language'], 'hi');
      expect(q['sort_by'], 'primary_release_date.desc');
    });

    test('never looks into the future', () {
      expect(ReleasePeriod.y2020.range(now).to, '2027-01-01');
      expect(ReleasePeriod.pastYear.range(now).from, '2026-01-01');
      expect(ReleasePeriod.older.range(now), (from: null, to: '1979-12-31'));
    });
  });

  test('length only applies to movies', () {
    const f = TitleFilters(type: movie, length: MovieLength.short);
    expect(f.copyWith(type: () => null).length, isNull);
  });

  test('search results are checked against the filters', () {
    final show = {
      'first_air_date': '2020-05-01',
      'vote_average': 7.5,
      'original_language': 'en',
      'genre_ids': [35, 18],
    };
    bool ok(TitleFilters f, {Set<int>? keywords}) => f.matches(show, tv, now,
        details: keywords == null ? null : (keywords: keywords, runtime: null));
    expect(ok(const TitleFilters()), isTrue);
    expect(ok(const TitleFilters(type: movie)), isFalse);
    expect(ok(const TitleFilters(minRating: 8)), isFalse);
    expect(ok(const TitleFilters(language: 'ko')), isFalse);
    expect(ok(const TitleFilters(period: ReleasePeriod.y2010)), isFalse);
    expect(
        ok(TitleFilters(genres: {genre('Comedy'), genre('Crime')})), isFalse);
    expect(
        ok(TitleFilters(
            genres: {genre('Comedy'), genre('Crime')}, matchAny: true)),
        isTrue);
    final romcom = TitleFilters(genres: {genre('Rom-com')});
    expect(romcom.needsDetails(tv), isTrue);
    expect(romcom.needsDetails(movie), isFalse);
    expect(ok(romcom, keywords: {9840}), isTrue);
    expect(ok(romcom, keywords: {}), isFalse);
  });

  group('feed', () {
    TitleFeed feed(List<TmdbPageFetcher> sources) => TitleFeed(
        sources: sources,
        compare: const TitleFilters().compare,
        convert: content);

    test('merges sources in order without duplicates', () async {
      final f = feed([
        (page) async => (
              items: page == 1 ? [item(1, 90), item(2, 50)] : [item(3, 10)],
              totalPages: 2
            ),
        (page) async => (
              items: [item(1, 90), item(2, 70, 'tv'), item(4, 40)],
              totalPages: 1
            ),
      ]);
      final found = await f.next();
      expect([for (final c in found) '${c.type}${c.id}'],
          ['movie1', 'tv2', 'movie2', 'movie4', 'movie3']);
      expect(f.hasMore, isFalse);
    });

    test('keeps what it has when a page fails', () async {
      var fail = true;
      final f = feed([
        (page) async {
          if (page == 2 && fail) throw 'offline';
          return (items: [item(page, 10 - page)], totalPages: 2);
        },
      ]);
      await expectLater(f.next(), throwsA('offline'));
      fail = false;
      expect([for (final c in await f.next()) c.id], [1, 2]);
    });
  });

  Future<List<(TitleFilters, String)>> pump(WidgetTester tester,
      {Size size = const Size(390, 844),
      double textScale = 1,
      bool empty = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <(TitleFilters, String)>[];
    var filters = const TitleFilters();
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => Theme(
        data: ThemeProvider().getTheme(context),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true),
          child: child!,
        ),
      ),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => TitleBrowser(
            filters: filters,
            onFiltersChanged: (f) => setState(() => filters = f),
            canChangeAnime: true,
            heroScope: 'test',
            feedBuilder: (f, q) {
              requests.add((f, q));
              return TitleFeed(
                sources: [
                  (page) async => (
                        items: [
                          if (!empty)
                            for (var i = 0; i < 20; i++)
                              item(page * 100 + i, 1000 - page),
                        ],
                        totalPages: empty ? 1 : 3
                      ),
                ],
                compare: f.compare,
                convert: content,
              );
            },
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return requests;
  }

  testWidgets('genre chips filter without a keyword', (tester) async {
    final requests = await pump(tester);
    expect(find.text('Popular movies and shows'), findsOneWidget);
    await tester.tap(find.text('Action'));
    await tester.pump();
    await tester.tap(find.text('Rom-com'));
    await tester.pump();
    expect(find.text('Action + Rom-com'), findsOneWidget);
    expect(requests.last.$1.genres, {genre('Action'), genre('Rom-com')});
    expect(requests.last.$2, isEmpty);
    expect(find.text('Filters (2)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loads more while scrolling, up to the end', (tester) async {
    final requests = await pump(tester);
    for (var i = 0; i < 25; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Title movie 319'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(requests, hasLength(1));
  });

  testWidgets('no match offers to match any genre', (tester) async {
    final requests = await pump(tester, empty: true);
    await tester.tap(find.text('Action'));
    await tester.pump();
    await tester.tap(find.text('Comedy'));
    await settle(tester);
    await tester.tap(find.text('Match any genre'));
    await settle(tester);
    expect(requests.last.$1.matchAny, isTrue);
  });

  for (final size in const [Size(320, 568), Size(844, 390), Size(1440, 900)]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('filter sheet fits and applies: $size, text x$scale',
          (tester) async {
        final requests = await pump(tester, size: size, textScale: scale);
        await tester.tap(find.text('Filters'));
        await settle(tester);
        final sheet = find.byType(BottomSheet);
        Future<void> choose(String label) async {
          final pill = find.descendant(of: sheet, matching: find.text(label));
          await tester.ensureVisible(pill);
          await settle(tester);
          await tester.tap(pill);
          await settle(tester);
        }

        await choose('Movies');
        await choose('Horror');
        await choose('★ 7+');
        await choose('Under 90 min');
        // Nothing is applied before the button is pressed.
        expect(requests, hasLength(1));
        await tester.tap(find.text('Show titles'));
        await settle(tester);
        expect(
            requests.last.$1,
            TitleFilters(
                type: movie,
                genres: {genre('Horror')},
                minRating: 7,
                length: MovieLength.short));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
