import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/services/share_service.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

class _ShareRecorder extends SharePlatform {
  XFile? image;
  Rect? origin;
  String? caption;
  String? textOnly;
  bool rejectAttachment = false;

  @override
  Future<ShareResult> shareXFiles(List<XFile> files,
      {String? text, String? subject, Rect? sharePositionOrigin}) async {
    image = files.single;
    caption = text;
    origin = sharePositionOrigin;
    if (rejectAttachment) throw PlatformException(code: 'attachments');
    return const ShareResult('', ShareResultStatus.dismissed);
  }

  @override
  Future<void> share(String text,
      {String? subject, Rect? sharePositionOrigin}) async {
    textOnly = text;
  }
}

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.directory);

  final String directory;

  @override
  Future<String?> getTemporaryPath() async => directory;

  @override
  Future<String?> getApplicationSupportPath() async => directory;
}

Contentclass _title({String poster = ''}) => Contentclass(
      id: 42,
      title: 'Above / Below #2',
      type: 'movie',
      poster: poster,
      backdrop: '',
      description: '',
      language: 'en',
      genres: [],
    );

Future<void> _share(
    WidgetTester tester, Contentclass title, TargetPlatform platform) async {
  const buttonKey = ValueKey('share-button');
  await tester.pumpWidget(const Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: SizedBox(key: buttonKey, width: 48, height: 36)),
  ));
  final context = tester.element(find.byKey(buttonKey));
  debugDefaultTargetPlatformOverride = platform;
  try {
    await tester.runAsync(() => ShareService.shareContent(context, title));
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

Future<Size> _decodeAttachment(WidgetTester tester, XFile attachment) async {
  final result = await tester.runAsync(() async {
    final codec =
        await ui.instantiateImageCodec(await attachment.readAsBytes());
    try {
      final frame = await codec.getNextFrame();
      try {
        return Size(
            frame.image.width.toDouble(), frame.image.height.toDouble());
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  });
  return result!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const posterUrl = 'https://example.test/poster.png';
  late final Directory cacheDirectory;
  final originalPaths = PathProviderPlatform.instance;
  final originalShare = SharePlatform.instance;
  late _ShareRecorder recorder;

  setUpAll(() async {
    cacheDirectory = await Directory.systemTemp.createTemp('moviedex-share-');
    PathProviderPlatform.instance = _TestPaths(cacheDirectory.path);
    final poster = await rootBundle.load('assets/images/icon.png');
    await DefaultCacheManager().putFile(
      posterUrl,
      Uint8List.sublistView(poster),
      fileExtension: 'png',
    );
  });

  setUp(() {
    recorder = _ShareRecorder();
    SharePlatform.instance = recorder;
  });

  tearDown(() => SharePlatform.instance = originalShare);

  tearDownAll(() async {
    await DefaultCacheManager().dispose();
    PathProviderPlatform.instance = originalPaths;
    await cacheDirectory.delete(recursive: true);
  });

  testWidgets('shares a cached title poster with its link and popover anchor',
      (tester) async {
    await _share(tester, _title(poster: posterUrl), TargetPlatform.iOS);

    expect(recorder.caption, contains('movie/Above-%2F-Below-%232/42'));
    expect(recorder.origin?.size, const Size(48, 36));
    expect(recorder.image?.mimeType, 'image/png');
    expect(
        await _decodeAttachment(tester, recorder.image!), const Size(800, 800));
    expect(recorder.textOnly, isNull);
  });

  testWidgets('shares the feature image when the title has no poster',
      (tester) async {
    await _share(tester, _title(), TargetPlatform.android);

    expect(recorder.image?.mimeType, 'image/png');
    expect(
        await _decodeAttachment(tester, recorder.image!), const Size(800, 430));
    expect(recorder.caption, contains('/42'));
  });

  testWidgets('shares the link when an attachment fails or is unsupported',
      (tester) async {
    recorder.rejectAttachment = true;
    await _share(tester, _title(), TargetPlatform.macOS);
    expect(recorder.textOnly, recorder.caption);

    recorder = _ShareRecorder();
    SharePlatform.instance = recorder;
    await _share(tester, _title(poster: posterUrl), TargetPlatform.linux);
    expect(recorder.image, isNull);
    expect(recorder.textOnly, contains('/42'));
  });
}
