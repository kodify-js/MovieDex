import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/services/cache_service.dart';
import 'package:moviedex/services/content_store.dart';

void main() {
  testWidgets('movie downloads can switch providers after an empty result',
      (tester) async {
    final directory = Directory.systemTemp.createTempSync('movie_download');
    addTearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });

    final storage = await tester.runAsync(() async {
      Hive.init(directory.path);
      final storage = await ContentStore.open(id: 123, type: 'movie');
      await storage!.put('episode', 'E1');
      await storage.put('season', 1);
      await CacheService.instance.set(
        '/details/movie/123',
        Contentclass(
          id: 123,
          backdrop: '',
          title: 'Example Movie',
          language: 'en',
          genres: [],
          type: 'movie',
          description: '',
          poster: '',
        ).toJson(),
      );
      await CacheService.instance.set('/recommendations/movie/123', []);
      return storage;
    });

    Future<void> tapOption(String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    final requestedProviders = <String>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(MaterialApp(
          home: Infopage(
            id: 123,
            type: 'movie',
            title: 'Example Movie',
            storage: storage,
          ),
        ));
        await tester.pumpAndSettle();

        await tapOption('Download');
        expect(find.text('Automatic'), findsOneWidget);
        expect(requestedProviders, isEmpty);

        await tapOption('fortress');
        expect(find.text('fortress did not return a downloadable stream.'),
            findsOneWidget);
        expect(requestedProviders, ['fortress']);

        await tapOption('meteora');
        expect(requestedProviders, ['fortress', 'meteora']);
        expect(find.text('Choose quality'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Choose quality'), findsNothing);
      },
      () => MockClient((request) async {
        if (request.url.path == '/api/providers') {
          return http.Response('{"data":["fortress","meteora"]}', 200);
        }
        expect(request.url.path, '/api/provider');
        final provider = request.url.queryParameters['provider']!;
        requestedProviders.add(provider);
        if (provider == 'fortress') {
          return http.Response('{"data":{"sources":[]}}', 200);
        }
        return http.Response('''{"data":{"sources":[
          {"quality":"720p","url":"https://media.example/720.m3u8"},
          {"quality":"480p","url":"https://media.example/480.m3u8"}
        ]}}''', 200);
      }),
    );
  });
}
