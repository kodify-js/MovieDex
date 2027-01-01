import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/widgets/player_route.dart';

const _portrait = Size(390, 844);
const _landscape = Size(844, 390);

/// Orientation requests, newest last ("landscape" or "other").
final _requests = <String>[];

/// Sizes the page below was laid out at.
final _layouts = <Size>[];

Future<NavigatorState> _start(WidgetTester tester) async {
  _requests.clear();
  _layouts.clear();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = _portrait;
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'SystemChrome.setPreferredOrientations') {
      final list = (call.arguments as List).cast<String>();
      _requests.add(
          list.length == 2 && list.every((o) => o.contains('landscape'))
              ? 'landscape'
              : 'other');
    }
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));
  await tester.pumpWidget(MaterialApp(
    home: LayoutBuilder(builder: (context, constraints) {
      _layouts.add(constraints.biggest);
      return const Text('below');
    }),
  ));
  return tester.state<NavigatorState>(find.byType(Navigator));
}

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 20) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _open(WidgetTester tester, NavigatorState navigator) async {
  navigator.push(PlayerRoute<void>(builder: (_) => const Text('player')));
  await _frames(tester, 240);
  tester.view.physicalSize = _landscape;
  await _frames(tester, 500);
}

double _black(WidgetTester tester) {
  final boxes = tester.widgetList<ColoredBox>(find.byType(ColoredBox));
  return boxes.isEmpty
      ? 0
      : boxes.map((b) => b.color.a).reduce((a, b) => a > b ? a : b);
}

void main() {
  final mobile = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('turns only while black, both ways', (tester) async {
    final navigator = await _start(tester);
    navigator.push(PlayerRoute<void>(builder: (_) => const Text('player')));
    await _frames(tester, 100);
    expect(_requests, isEmpty, reason: 'the page below is still visible');
    await _frames(tester, 140);
    expect(_requests, ['landscape']);
    expect(_black(tester), 1);

    tester.view.physicalSize = _landscape;
    await _frames(tester, 500);
    expect(find.text('player'), findsOneWidget);
    expect(_black(tester), 0);

    navigator.pop();
    await _frames(tester, 60);
    expect(_requests, hasLength(1), reason: 'the video is still visible');
    await _frames(tester, 140);
    expect(_requests, hasLength(2));
    expect(_black(tester), 1);
    // Still black while the phone is turning.
    await _frames(tester, 200);
    expect(_black(tester), 1);

    tester.view.physicalSize = _portrait;
    await _frames(tester, 800);
    expect(find.text('below'), findsOneWidget);
    expect(find.text('player', skipOffstage: false), findsNothing);
    expect(_black(tester), 0);
    expect(_layouts.toSet(), {_portrait},
        reason: 'the page below is never laid out sideways');
  }, variant: mobile);

  testWidgets('still closes when the phone never turns', (tester) async {
    final navigator = await _start(tester);
    await _open(tester, navigator);
    navigator.pop();
    await _frames(tester, 1400);
    expect(find.text('below'), findsOneWidget);
    expect(find.text('player', skipOffstage: false), findsNothing);
  }, variant: mobile);

  testWidgets('closing while it opens never turns the phone', (tester) async {
    final navigator = await _start(tester);
    navigator.push(PlayerRoute<void>(builder: (_) => const Text('player')));
    await _frames(tester, 80);
    navigator.pop();
    await _frames(tester, 600);
    expect(_requests, isEmpty);
    expect(find.text('below'), findsOneWidget);
    expect(find.text('player', skipOffstage: false), findsNothing);
  }, variant: mobile);

  testWidgets('replacing one player with another stays sideways',
      (tester) async {
    final navigator = await _start(tester);
    await _open(tester, navigator);
    navigator.pushReplacement(
        PlayerRoute<void>(builder: (_) => const Text('second')));
    await _frames(tester, 800);
    expect(find.text('second'), findsOneWidget);
    expect(_requests, everyElement('landscape'));

    navigator.pop();
    await _frames(tester, 300);
    expect(_requests.last, 'other');
    tester.view.physicalSize = _portrait;
    await _frames(tester, 800);
    expect(find.text('below'), findsOneWidget);
  }, variant: mobile);

  testWidgets('a removed player restores the phone', (tester) async {
    final navigator = await _start(tester);
    await _open(tester, navigator);
    navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const Text('home')),
        (_) => false);
    await _frames(tester, 800);
    expect(_requests.last, 'other');
  }, variant: mobile);
}
