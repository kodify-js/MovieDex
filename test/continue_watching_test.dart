import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/widgets/media_rails.dart';

void main() {
  final history = WatchHistoryService.instance;
  late Directory directory;
  final show = Contentclass(
    id: 42,
    backdrop: '',
    title: 'Example Series',
    language: 'en',
    genres: [],
    type: 'tv',
    description: '',
    poster: '',
  );

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('watch_progress');
    Hive.init(directory.path);
    Hive.registerAdapter(ListItemAdapter());
    await history.init();
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test(
      'saves an episode position, hides completed entries, and respects incognito',
      () async {
    final legacy = ListItem(
      contentId: show.id,
      title: show.title,
      poster: show.poster,
      type: show.type,
      addedAt: DateTime(2024),
    );
    await Hive.box<ListItem>('watch_history').put('42', legacy);
    expect(history.getContinueWatching().single.watchedFraction, isNull);

    Future<void> save(int seconds) => history.savePlaybackProgress(
          show,
          season: 2,
          episode: 3,
          position: Duration(seconds: seconds),
          duration: const Duration(seconds: 100),
        );

    await save(40);
    final entry = history.getContinueWatching().single;
    expect(entry.watchedFraction, 0.4);
    expect((entry.season, entry.episode), (2, 3));
    expect(history.resumePosition(show, season: 2, episode: 3),
        const Duration(seconds: 40));
    expect(history.resumePosition(show, season: 2, episode: 4), isNull);

    final settings = Hive.box('settings');
    await settings.put('incognitoMode', true);
    await save(60);
    expect(history.getContinueWatching().single.positionMs, 40000);
    await settings.put('incognitoMode', false);

    await save(96);
    expect(history.getContinueWatching(), isEmpty);
    expect(history.resumePosition(show, season: 2, episode: 3), isNull);
    expect(history.getWatchHistory(), [legacy]);
  });

  testWidgets(
      'saved poster shows a progress bar and opens the selected episode',
      (tester) async {
    final entry = ListItem(
      contentId: show.id,
      title: show.title,
      poster: show.poster,
      type: show.type,
      addedAt: DateTime(2024),
      season: 2,
      episode: 3,
      positionMs: 40000,
      durationMs: 100000,
    );
    ListItem? opened;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SavedRail(
          title: 'Continue watching',
          heroScope: 'resume',
          items: [entry],
          caption: (_) => 'S2 E3',
          onOpen: (item) => opened = item,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final bar = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 0.4);
    expect(find.text('S2 E3'), findsOneWidget);
    await tester.tap(find.byType(InkWell).first);
    expect(opened, same(entry));
  });
}
