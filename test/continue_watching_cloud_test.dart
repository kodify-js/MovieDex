import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/services/appwrite_service.dart';
import 'package:moviedex/services/watch_history_service.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('merges newer remote playback and updates a private device row',
      () async {
    final directory = await Directory.systemTemp.createTemp('progress_cloud');
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => directory.path,
    );
    Hive.init(directory.path);
    Hive.registerAdapter(ListItemAdapter());

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await server.close(force: true);
      await Hive.close();
      await directory.delete(recursive: true);
    });

    const userId = 'test-user';
    const latest = '2025-01-01T00:00:00.000Z';
    final rows = <String, Map<String, dynamic>>{
      'other-device': {
        r'$id': 'other-device',
        r'$sequence': 1,
        'user_id': userId,
        'content_id': 42,
        'title': 'Example show',
        'poster': '',
        'type': 'tv',
        'added_at': latest,
        'season': 3,
        'episode': 4,
        'position_ms': 45000,
        'duration_ms': 100000,
      },
    };
    final writes = <(String, Map<String, dynamic>)>[];
    server.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.json;
      if (request.uri.path == '/v1/account') {
        response.write(jsonEncode({
          r'$id': userId,
          'status': true,
          'emailVerification': true,
          'phoneVerification': false,
          'mfa': false,
          'prefs': {},
          'targets': [],
        }));
      } else if (request.method == 'GET' &&
          request.uri.path.endsWith('/rows')) {
        response.write(
            jsonEncode({'total': rows.length, 'rows': rows.values.toList()}));
      } else if (request.method == 'PUT' &&
          request.uri.path.contains('/rows/')) {
        final id = request.uri.pathSegments.last;
        final body = jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, dynamic>;
        writes.add((id, body));
        final row = <String, dynamic>{
          ...body['data'] as Map<String, dynamic>,
          r'$id': id,
          r'$sequence': 2,
        };
        rows[id] = row;
        response.write(jsonEncode(row));
      } else {
        response.statusCode = 404;
      }
      await response.close();
    });
    HttpOverrides.runWithHttpOverrides(
      () => AppwriteService.instance.client
          .setEndpoint('http://127.0.0.1:${server.port}/v1'),
      _LoopbackHttpOverrides(),
    );

    final history = WatchHistoryService.instance;
    await history.init();
    final legacy = ListItem(
      contentId: 42,
      title: 'Example show',
      poster: '',
      type: 'tv',
      addedAt: DateTime.utc(2024),
      season: 2,
      episode: 3,
      positionMs: 30000,
      durationMs: 100000,
    );
    await Hive.box<ListItem>(WatchHistoryService.continueBoxName)
        .put('tv:42', legacy);
    await history.syncContinueWatching();
    final pulled = history.getContinueWatching().single;
    expect((pulled.season, pulled.episode, pulled.positionMs), (3, 4, 45000));
    expect(writes, isEmpty);

    final show = Contentclass(
      id: 42,
      title: 'Example show',
      type: 'tv',
      poster: '',
      backdrop: '',
      language: 'en',
      genres: [],
      description: '',
    );
    Future<void> save(int seconds) async {
      await history.savePlaybackProgress(show,
          season: 3,
          episode: 4,
          position: Duration(seconds: seconds),
          duration: const Duration(seconds: 100));
      await history.syncContinueWatching();
    }

    await save(55);
    await save(65);
    expect(writes, hasLength(2));
    expect(writes.first.$1, writes.last.$1);
    expect(writes.last.$1, isNot('other-device'));
    expect(writes.last.$2['data']['position_ms'], 65000);
    expect(writes.last.$2['permissions'], [
      'read("user:$userId")',
      'update("user:$userId")',
      'delete("user:$userId")',
    ]);

    await history.setProgressAccount('another-user');
    expect(history.getContinueWatching(), isEmpty);
    await history.setProgressAccount(userId);
    expect(history.resumePosition(show, season: 3, episode: 4),
        const Duration(seconds: 65));
  }, skip: !AppwriteService.isConfigured);
}

class _LoopbackHttpOverrides extends HttpOverrides {}
