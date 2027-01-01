import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/pages/home_tab.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/widgets/browse_view.dart';
import 'package:provider/provider.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('moviedex_home_test');
    Hive.init(dir.path);
    await HiveHelper.openBox('settings');
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('turning the phone keeps the loaded home page', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: SettingsService.instance,
      child: const MaterialApp(home: Scaffold(body: HomeTab())),
    ));
    await tester.pump(const Duration(seconds: 1));
    final before = tester.state(find.byType(BrowseView));

    for (final size in const [Size(844, 390), Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pump();
      expect(tester.state(find.byType(BrowseView)), same(before));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
