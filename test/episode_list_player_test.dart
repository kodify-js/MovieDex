import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/components/episode_list_player.dart';

void main() {
  testWidgets('episode selection opens on the right and keeps its actions',
      (tester) async {
    const episode = Episode(
      id: 24,
      name: 'A new chapter',
      episode: 4,
      season: 2,
      description: '',
      airDate: '',
      image: '',
    );
    Episode? selected;
    bool? autoplay;
    var closed = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EpisodeListForPlayer(
          season: 2,
          episodes: const [episode],
          currentEpisode: 4,
          autoplay: true,
          onEpisodeSelected: (value) => selected = value,
          onAutoplayChanged: (value) => autoplay = value,
          onClose: () => closed = true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final toggle = find.byType(SwitchListTile);
    expect(tester.getTopRight(toggle).dx,
        tester.getTopRight(find.byType(Scaffold)).dx);
    expect(tester.getTopLeft(toggle).dx, greaterThan(0));
    expect(find.text('Episode 4 · Playing'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.tap(toggle);
    expect(autoplay, isFalse);
    await tester.tap(find.text('A new chapter'));
    expect(selected, same(episode));
    await tester.tap(find.byTooltip('Close episodes'));
    expect(closed, isTrue);
  });

  testWidgets('the active episode color stays below the header when scrolled',
      (tester) async {
    final boundary = GlobalKey();
    Future<void> pump(int? current) async {
      await tester.pumpWidget(MaterialApp(
        home: RepaintBoundary(
          key: boundary,
          child: Scaffold(
            body: EpisodeListForPlayer(
              season: 1,
              episodes: [
                for (var i = 1; i <= 20; i++)
                  Episode(
                    id: i,
                    name: 'Chapter',
                    episode: i,
                    season: 1,
                    description: '',
                    airDate: '',
                    image: '',
                  ),
              ],
              currentEpisode: current,
              autoplay: true,
              onEpisodeSelected: (_) {},
              onAutoplayChanged: (_) {},
              onClose: () {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    // Everything above the list, as painted.
    Future<List<int>> header() async {
      final height = tester.getTopLeft(find.byType(ListView)).dy.floor();
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final pixels = await tester.runAsync(() async {
        final image = await render.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final bytes = data!.buffer.asUint8List(0, image.width * 4 * height);
        image.dispose();
        return bytes;
      });
      return pixels!;
    }

    await pump(null);
    await tester.drag(find.byType(ListView), const Offset(0, -60));
    await tester.pumpAndSettle();
    final expected = await header();
    await pump(1);
    expect(listEquals(await header(), expected), isTrue);
  });
}
