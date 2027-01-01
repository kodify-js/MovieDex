import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/widgets/player_tap_area.dart';

void main() {
  const left = Offset(100, 300);
  const right = Offset(700, 300);
  late int taps;
  late List<bool> seeks;
  late TransformationController zoom;

  Future<void> pump(WidgetTester tester, {bool seekEnabled = true}) async {
    taps = 0;
    seeks = [];
    zoom = TransformationController();
    addTearDown(zoom.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Stack(children: [
        Positioned.fill(
          child: InteractiveViewer(
            transformationController: zoom,
            minScale: 1,
            maxScale: 2.5,
            child: const SizedBox.expand(),
          ),
        ),
        Positioned.fill(
          child: PlayerTapArea(
            seekEnabled: seekEnabled,
            onTap: () => taps++,
            onSeek: seeks.add,
          ),
        ),
      ]),
    ));
  }

  Future<void> tapAt(WidgetTester tester, Offset position) async {
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 150));
  }

  testWidgets('a single tap toggles the controls', (tester) async {
    await pump(tester);
    await tester.tapAt(left);
    await tester.pump(const Duration(seconds: 1));
    expect(taps, 1);
    expect(seeks, isEmpty);
  });

  testWidgets('double tap seeks without zooming, extra taps keep seeking',
      (tester) async {
    await pump(tester);
    await tapAt(tester, right);
    await tapAt(tester, right);
    expect(seeks, [true]);
    await tapAt(tester, right);
    expect(seeks, [true, true]);
    await tapAt(tester, left);
    await tapAt(tester, left);
    expect(seeks, [true, true, false]);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(taps, 0);
    expect(zoom.value, Matrix4.identity());
  });

  testWidgets('taps on opposite halves do not seek', (tester) async {
    await pump(tester);
    await tapAt(tester, left);
    await tapAt(tester, right);
    await tester.pump(const Duration(seconds: 1));
    expect(seeks, isEmpty);
    expect(taps, 1);
  });

  testWidgets('taps are immediate when seeking is disabled', (tester) async {
    await pump(tester, seekEnabled: false);
    await tester.tapAt(left);
    expect(taps, 1);
  });

  testWidgets('pinch still zooms', (tester) async {
    await pump(tester);
    final a = await tester.startGesture(const Offset(350, 300));
    final b = await tester.startGesture(const Offset(450, 300));
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(-20, 0));
      await b.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1.2));
    expect(taps, 0);
    expect(seeks, isEmpty);
  });
}
