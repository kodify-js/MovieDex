import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/widgets/media_rails.dart';

Contentclass _title(int id, [String type = 'movie']) => Contentclass(
      id: id,
      backdrop: '',
      title: 'Title $id',
      language: 'en',
      genres: [],
      type: type,
      description: '',
      poster: '',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final history = WatchHistoryService.instance;
  final myList = ListService.instance;
  late Directory directory;

  Future<void> watch(Contentclass title) => history.savePlaybackProgress(
        title,
        season: title.type == 'tv' ? 1 : null,
        episode: title.type == 'tv' ? 2 : null,
        position: const Duration(seconds: 40),
        duration: const Duration(seconds: 100),
      );

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('manage_titles');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => directory.path);
    Hive.init(directory.path);
    Hive.registerAdapter(ListItemAdapter());
    await history.init();
    await myList.init();
  });

  setUp(() async {
    await Hive.box<ListItem>('watch_history').clear();
    await history.clearContinueWatching();
    await Hive.box('settings').clear();
    await myList.clearList();
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('a removed title stays out of Continue Watching until played again',
      () async {
    // Same id, different type: only the chosen one goes.
    final movie = _title(1);
    final show = _title(1, 'tv');
    await history.addToHistory(movie);
    await watch(movie);
    await watch(show);

    await history
        .removeFromContinueWatching(history.getContinueWatching(type: 'movie'));
    expect(history.getContinueWatching().single.type, 'tv');
    expect(history.resumePosition(movie), isNull);
    expect(history.getWatchHistory(), hasLength(1));

    await Future<void>.delayed(const Duration(milliseconds: 5));
    await watch(movie);
    expect(history.getContinueWatching(), hasLength(2));
  });

  test('titles can be removed from history and My List, or cleared', () async {
    for (final id in [1, 2, 3]) {
      await history.addToHistory(_title(id));
      await myList.addToList(_title(id));
    }
    for (final list in [SavedTitles.history, SavedTitles.myList]) {
      await list.remove(list.load().firstWhere((i) => i.contentId == 2));
      expect(list.load().map((i) => i.contentId), unorderedEquals([1, 3]));
      await list.clear();
      expect(list.load(), isEmpty);
    }
  });

  for (final list in SavedTitles.values) {
    testWidgets('${list.title} poster can be removed from its options',
        (tester) async {
      await tester.runAsync(() async {
        await history.addToHistory(_title(1));
        await watch(_title(1));
        await myList.addToList(_title(1));
      });
      Future<void> tap(Finder finder) async {
        await tester.runAsync(() => tester.tap(finder));
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: list.changes,
            builder: (_, __) => SavedRail(
              title: list.title,
              heroScope: 'test',
              items: list.load(),
              list: list,
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      await tap(find.byTooltip('More options'));
      await tap(find.text('Remove from ${list.title}'));
      expect(list.load(), isEmpty);
      expect(find.byTooltip('More options'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
      for (final other in SavedTitles.values) {
        if (other != list) expect(other.load(), hasLength(1));
      }
    });

    testWidgets('${list.title} page removes one title, then clears all',
        (tester) async {
      await tester.runAsync(() async {
        for (final id in [1, 2, 3]) {
          await history.addToHistory(_title(id));
          await watch(_title(id));
          await myList.addToList(_title(id));
        }
      });
      Future<void> settle() async {
        // Each Hive write needs real I/O, then a pump to continue after it.
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 1));
      }

      // Tapped outside the fake clock, where Hive's file writes would hang.
      Future<void> tap(Finder finder) async {
        await tester.runAsync(() => tester.tap(finder));
        await settle();
      }

      await tester.pumpWidget(MaterialApp(home: ManageTitlesPage(list: list)));
      await settle();
      expect(find.byType(ListTile), findsNWidgets(3));

      await tap(find.byTooltip('Remove Title 2'));
      expect(find.text('Title 2'), findsNothing);
      expect(find.byType(ListTile), findsNWidgets(2));

      await tap(find.text('Clear all'));
      await tap(find.widgetWithText(FilledButton, 'Clear all'));
      expect(find.byType(ListTile), findsNothing);
      expect(find.text(list.emptyText), findsOneWidget);
      // Let the message leave before the page goes away.
      await tester.pump(const Duration(seconds: 5));
      await settle();
    });
  }
}
