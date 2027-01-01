import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/models/downloads_manager.dart';

Contentclass _content({int id = 42, String type = 'tv'}) => Contentclass(
      id: id,
      backdrop: '',
      title: 'Mission: Impossible / Test',
      language: 'en',
      genres: const [],
      type: type,
      description: '',
      poster: 'https://example.com/p.jpg',
    );

void main() {
  late Directory tmp;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('moviedex_test_');
    Hive.init(tmp.path);
    await DownloadsManager.instance.init();
  });

  tearDownAll(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  group('keys', () {
    test('movies and episodes get distinct keys', () {
      expect(DownloadsManager.keyFor(1), '1');
      expect(DownloadsManager.keyFor(1, season: 2, episode: 3), '1_s2_e3');
      expect(DownloadsManager.keyFor(1, season: 2), '1');
    });
  });

  group('DownloadItem.tryParse', () {
    test('accepts legacy string numbers', () {
      final item = DownloadItem.tryParse({
        'contentId': '7',
        'title': 'X',
        'episodeNumber': '3',
        'seasonNumber': 1,
        'downloadDate': 'garbage',
      });
      expect(item, isNotNull);
      expect(item!.contentId, 7);
      expect(item.episodeNumber, 3);
      expect(item.key, '7_s1_e3');
    });

    test('rejects junk', () {
      expect(DownloadItem.tryParse(null), isNull);
      expect(DownloadItem.tryParse('x'), isNull);
      expect(DownloadItem.tryParse({'title': 'no id'}), isNull);
    });
  });

  group('DownloadJob', () {
    test('round-trips through json', () {
      final job = DownloadJob(
        contentId: 5,
        title: 'Show',
        poster: '',
        type: 'tv',
        url: 'https://example.com/a.m3u8',
        quality: '720',
        headers: const {'Referer': 'https://example.com/'},
        seasonNumber: 1,
        episodeNumber: 2,
      );
      final copy = DownloadJob.tryParse(job.toJson())!;
      expect(copy.key, job.key);
      expect(copy.headers['Referer'], 'https://example.com/');
      expect(copy.displayTitle, 'Show S01E02');
    });
  });

  group('storage', () {
    test('episodes do not overwrite each other and delete removes files',
        () async {
      final manager = DownloadsManager.instance;
      final f1 = File('${tmp.path}/e1.mp4')..writeAsStringSync('a');
      final f2 = File('${tmp.path}/e2.mp4')..writeAsStringSync('bb');

      await manager.addDownload(_content(), f1.path, '720',
          seasonNumber: 1, episodeNumber: 1);
      await manager.addDownload(_content(), f2.path, '720',
          seasonNumber: 1, episodeNumber: 2);

      expect(manager.getDownloadsForSeason(42, seasonNumber: 1).length, 2);
      expect(manager.hasEpisodeDownload(42, seasonNumber: 1, episodeNumber: 2),
          isTrue);
      expect(manager.hasDownload(42), isFalse,
          reason: 'a show is not a downloaded movie');

      final item = manager.getDownload(42, seasonNumber: 1, episodeNumber: 1)!;
      await manager.removeDownloadItem(item);
      expect(f1.existsSync(), isFalse);
      expect(f2.existsSync(), isTrue);

      await manager.removeDownload(42);
      expect(f2.existsSync(), isFalse);
      expect(manager.hasAnyDownload(42), isFalse);
    });

    test('prunes entries whose file disappeared', () async {
      final manager = DownloadsManager.instance;
      final f = File('${tmp.path}/movie.mp4')..writeAsStringSync('x');
      await manager.addDownload(_content(id: 9, type: 'movie'), f.path, 'Auto');
      expect(manager.hasDownload(9), isTrue);
      f.deleteSync();
      await manager.pruneMissingFiles();
      expect(manager.hasDownload(9), isFalse);
    });

    test('jobs persist and are listed as pending when paused', () async {
      final manager = DownloadsManager.instance;
      final job = DownloadJob(
        contentId: 77,
        title: 'Movie',
        poster: '',
        type: 'movie',
        url: 'https://example.com/v.m3u8',
        quality: 'Auto',
        status: DownloadStatus.paused,
      );
      await manager.saveJob(job);
      expect(manager.getPendingJobs().map((j) => j.key), contains('77'));
      await manager.removeJob('77');
      expect(manager.getJob('77'), isNull);
    });
  });
}
