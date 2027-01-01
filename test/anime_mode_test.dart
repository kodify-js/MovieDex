import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/title_filters.dart';
import 'package:moviedex/pages/discover_page.dart';
import 'package:moviedex/pages/home_tab.dart';
import 'package:moviedex/pages/search_page.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/anime_toggle.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('moviedex_anime_test');
    Hive.init(dir.path);
    await HiveHelper.openBox('settings');
    await SettingsService.instance.init();
  });

  setUp(() => SettingsService.instance.setAnimeMode(false));

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pump(WidgetTester tester, Widget child,
      {Size size = const Size(390, 844), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Theme(
          data: ThemeProvider().getTheme(context),
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(body: child),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> toggle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.byType(AnimeToggle));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump(const Duration(seconds: 1));
  }

  test('anime is Japanese animation only', () {
    bool isAnime(String language, List<int> genres) =>
        const TitleFilters(anime: true).matches({
          'original_language': language,
          'genre_ids': genres,
          'first_air_date': '2020-01-01',
        }, ContentType.tv, DateTime(2027));
    expect(isAnime('ja', [16, 18]), isTrue);
    expect(isAnime('en', [16]), isFalse);
    expect(isAnime('ja', [18]), isFalse);
  });

  test('chart queries', () {
    Map<String, String> query(String type, AnimeChart chart, [int? genre]) =>
        Uri.splitQueryString(Api.animeQuery(
            type: type,
            chart: chart,
            genre: genre,
            now: DateTime(2027, 1, 3)));
    final airing = query('tv', AnimeChart.airing);
    expect(airing['air_date.gte'], '2026-12-27');
    expect(airing['air_date.lte'], '2027-01-03');
    expect(airing['with_original_language'], 'ja');
    expect(airing['without_genres'], '10762|10751');
    final genre = query('movie', AnimeChart.popular, 878);
    expect(genre['with_genres'], '16,878');
    expect(query('tv', AnimeChart.popular, 10751)['without_genres'], isNull);
    expect(genre['primary_release_date.lte'], '2027-01-03');
    expect(query('tv', AnimeChart.topRated)['vote_count.gte'], '300');
  });

  testWidgets('Discover switches to anime and remembers it', (tester) async {
    await pump(tester, const DiscoverPage());
    expect(find.text('TV shows'), findsOneWidget);
    await toggle(tester);
    expect(find.text('Series'), findsOneWidget);
    expect(HiveHelper.settings!.get(SettingKeys.animeMode), isTrue);
    await toggle(tester);
    expect(find.text('TV shows'), findsOneWidget);
  });

  testWidgets('search follows anime mode', (tester) async {
    await tester.runAsync(() => SettingsService.instance.setAnimeMode(true));
    await pump(tester, const SearchPage());
    expect(find.text('Search anime'), findsOneWidget);
    expect(find.text('Popular anime'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(844, 390), Size(1440, 900)]) {
    for (final scale in [1.0, 1.6]) {
      for (final (name, page) in const [
        ('Home', HomeTab()),
        ('Discover', DiscoverPage()),
      ]) {
        testWidgets('$name header fits: $size, text x$scale', (tester) async {
          await pump(tester, page, size: size, textScale: scale);
          await toggle(tester);
          expect(SettingsService.instance.animeMode, isTrue);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
