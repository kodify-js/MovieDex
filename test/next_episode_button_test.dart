import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/components/next_episode_button.dart';

const _episode = Episode(
  id: 123,
  name: 'The next chapter',
  episode: 1,
  season: 2,
  description: '',
  airDate: '',
  image: '',
);

void main() {
  test('offers the next episode only near the end or at completion', () {
    bool offer(int position, int duration, {bool completed = false}) =>
        NextEpisodeButton.shouldOffer(
          Duration(seconds: position),
          Duration(seconds: duration),
          completed: completed,
        );

    expect(offer(90, 100), isTrue);
    expect(offer(89, 100), isFalse);
    expect(offer(970, 1000), isTrue);
    expect(offer(969, 1000), isFalse);
    expect(offer(0, 0), isFalse);
    expect(offer(85, 100, completed: true), isTrue);
  });

  testWidgets('next episode is manual until the countdown is enabled',
      (tester) async {
    var plays = 0;
    Widget player(bool autoAdvance) => MaterialApp(
          home: Scaffold(
            body: NextEpisodeButton(
              episode: _episode,
              autoAdvance: autoAdvance,
              onPlay: () => plays++,
              onCancel: () {},
            ),
          ),
        );

    await tester.pumpWidget(player(false));
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Up next · S2 E1'), findsOneWidget);
    expect(find.text('The next chapter'), findsOneWidget);
    expect(find.text('Next episode'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(plays, 0);

    await tester.pumpWidget(player(true));
    expect(find.text('Next episode · 5s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Next episode · 1s'), findsOneWidget);
    expect(plays, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(plays, 1);
    await tester.pump(const Duration(seconds: 5));
    expect(plays, 1);
  });

  testWidgets('staying cancels autoplay and keeps the manual button',
      (tester) async {
    var plays = 0;
    var autoAdvance = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => NextEpisodeButton(
            episode: _episode,
            autoAdvance: autoAdvance,
            onPlay: () => plays++,
            onCancel: () => setState(() => autoAdvance = false),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Stay here'));
    await tester.pump(const Duration(seconds: 6));
    expect(plays, 0);
    await tester.tap(find.text('Next episode'));
    expect(plays, 1);
  });
}
