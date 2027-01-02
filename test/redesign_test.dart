import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/components/download_icon_widget.dart';
import 'package:moviedex/components/responsive_navigation.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/auth/login_page.dart';
import 'package:moviedex/pages/auth/signup_page.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/pages/splash_screen.dart';
import 'package:moviedex/pages/watch_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/subtitle_service.dart';
import 'package:moviedex/services/update_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/format_utils.dart';
import 'package:moviedex/widgets/brand.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/media_rails.dart';
import 'package:moviedex/widgets/player_waiting.dart';
import 'package:moviedex/widgets/profile_card.dart';

const _sizes = {
  'small phone': Size(320, 568),
  'phone': Size(390, 844),
  'landscape phone': Size(844, 390),
  'tablet': Size(820, 1180),
  'desktop': Size(1440, 900),
};

Future<void> _pump(WidgetTester tester, Widget child,
    {Size size = const Size(390, 844),
    double textScale = 1,
    GlassStrength glass = GlassStrength.full}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Theme(
        data: ThemeProvider().getTheme(context, glass: glass),
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child,
        ),
      ),
    ),
  ));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('moviedex_test');
    Hive.init(dir.path);
    await HiveHelper.openBox('settings');
    await HiveHelper.openBox('content_progress');
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('desktop Download aligns with Play and opens download actions',
      (tester) async {
    final data = Contentclass(
      id: 42,
      backdrop: '',
      title: 'Example',
      language: 'en',
      genres: [],
      type: 'tv',
      description: '',
      poster: '',
    );
    final downloads = DownloadsProvider.instance;
    addTearDown(() => downloads.removeDownload(data.id));
    var requests = 0;
    await _pump(
      tester,
      Scaffold(
        body: Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            GlassButton(label: 'Play', primary: true, onPressed: () {}),
            DownloadIconWidget(
              contentId: data.id,
              data: data,
              inline: true,
              onDownload: (_) async {
                requests++;
              },
            ),
          ],
        ),
      ),
      size: _sizes['desktop']!,
    );

    final download = find.text('Download episodes');
    final play = find.widgetWithText(GlassButton, 'Play');
    final button = find.widgetWithText(GlassButton, 'Download episodes');
    expect(tester.getRect(button).height, tester.getRect(play).height);
    expect(tester.getCenter(button).dy, tester.getCenter(play).dy);
    await tester.tap(download);
    await tester.pump();
    expect(requests, 1);

    downloads.updateProgress(
      data.id,
      0.5,
      DownloadStatus.downloading,
      data.title,
      '',
      '720p',
      seasonNumber: 1,
      episodeNumber: 1,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Downloading'));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Download more episodes'), findsOneWidget);
  });

  group('media library', () {
    setUp(() => HiveHelper.settings!.clear());

    test('only accepts full http(s) links', () {
      expect(MediaItem.fromLink(' https://example.com/a/movie.m3u8 ')!.title,
          'movie');
      expect(MediaItem.fromLink('http://example.com')!.title, 'example.com');
      for (final bad in [
        '',
        'example.com/a.mp4',
        'file:///etc/x',
        'https://'
      ]) {
        expect(MediaItem.fromLink(bad), isNull, reason: bad);
      }
    });

    test('remembers newest first without duplicates', () async {
      const a = MediaItem(uri: '/a.mp4', title: 'a');
      const b = MediaItem(uri: '/b.mp4', title: 'b');
      for (final item in [a, b, a]) {
        await MediaLibrary.instance.remember(item);
      }
      expect(MediaLibrary.instance.recent, [a, b]);
      await MediaLibrary.instance.forget(a);
      expect(MediaLibrary.instance.recent, [b]);
    });

    test('records nothing in incognito mode', () async {
      await HiveHelper.settings!.put('incognitoMode', true);
      await MediaLibrary.instance
          .remember(const MediaItem(uri: '/a.mp4', title: 'a'));
      expect(MediaLibrary.instance.recent, isEmpty);
    });

    test('position keys always fit Hive, and clear removes them', () async {
      final uris = [
        '/videos/a.mp4',
        '/видео/फ़िल्म.mp4',
        'https://x/${'a' * 400}'
      ];
      final box = HiveHelper.boxIfOpen('content_progress')!;
      for (final uri in uris) {
        await box.put(MediaLibrary.positionKey(uri), 1);
      }
      expect(box.length, 3);
      await box.put('other', 1);
      await MediaLibrary.instance.clear();
      expect(box.keys, ['other']);
    });
  });

  test('start tab maps choices from the old layout', () async {
    final box = HiveHelper.settings!;
    await box.clear();
    await SettingsService.instance.init();
    expect(SettingsService.instance.startupTab, 0);
    for (final entry in {0: 0, 1: 2, 2: 1, 3: 3}.entries) {
      await box.put(SettingKeys.legacyStartupTab, entry.key);
      expect(SettingsService.instance.startupTab, entry.value);
    }
    await box.put(SettingKeys.startupTab, 1);
    expect(SettingsService.instance.startupTab, 1);
  });

  test('quality labels', () {
    expect(FormatUtils.formatQuality('1080'), '1080p');
    expect(FormatUtils.formatQuality('720p'), '720p');
    expect(FormatUtils.formatQuality('Auto'), 'Auto');
  });

  test('cached content keeps dates and ratings', () {
    final json = Contentclass(
      id: 1,
      backdrop: 'b',
      title: 't',
      language: 'en',
      genres: ['Drama'],
      type: 'tv',
      description: 'd',
      poster: 'p',
      rating: 8,
      releaseDate: '2026-12-25',
      seasons: [Season(id: 2, season: 1, airDate: '2026-12-25')],
    ).toJson();
    final copy = Contentclass.fromCache(Map<dynamic, dynamic>.from(json));
    expect(copy.releaseDate, '2026-12-25');
    expect(copy.seasons!.single.airDate, '2026-12-25');
    expect(copy.rating, 8.0);
  });

  test('update picks the apk asset', () {
    expect(
      UpdateService.apkUrl({
        'assets': [
          {'browser_download_url': 'https://x/app.exe'},
          {'browser_download_url': 'https://x/app.apk'},
        ]
      }),
      'https://x/app.apk',
    );
    expect(UpdateService.apkUrl({'assets': []}), isNull);
    expect(UpdateService.apkUrl({}), isNull);
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('navigation fits: $name, text x$scale', (tester) async {
        var index = 0;
        await _pump(
          tester,
          StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: Align(
                alignment: Alignment.bottomLeft,
                child: ResponsiveNavigation(
                  currentIndex: index,
                  onTap: (i) => setState(() => index = i),
                  style: ResponsiveNavigation.styleFor(context),
                  items: const [
                    NavItem(AppIcons.home, AppIcons.homeFill, 'Home'),
                    NavItem(AppIcons.library, AppIcons.libraryFill, 'Library',
                        badge: 2),
                    NavItem(
                        AppIcons.discover, AppIcons.discoverFill, 'Discover'),
                    NavItem(AppIcons.person, AppIcons.personFill, 'Profile'),
                  ],
                ),
              ),
            ),
          ),
          size: size,
          textScale: scale,
        );
        await tester.tap(find.text('Discover'));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();
        expect(index, 1);
      });

      testWidgets('profile card fits: $name, text x$scale', (tester) async {
        final taps = <String>[];
        Future<void> show(ProfileAccount? account, {bool loading = false}) =>
            _pump(
              tester,
              Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ProfileCard(
                    account: account,
                    loading: loading,
                    stats: [
                      for (final label in ['My List', 'Watched', 'Downloads'])
                        ProfileStat(
                            value: 1284,
                            label: label,
                            onTap: () => taps.add(label)),
                    ],
                    onLogin: () => taps.add('login'),
                    onSignup: () => taps.add('signup'),
                    onLogout: () => taps.add('logout'),
                  ),
                ),
              ),
              size: size,
              textScale: scale,
            );
        Future<void> tap(String label) async {
          await tester.ensureVisible(find.text(label));
          await tester.tap(find.text(label));
        }

        await show(null, loading: true);
        expect(find.text('Guest'), findsNothing);
        expect(find.text('Log in'), findsNothing);

        await show(null);
        await tester.pumpAndSettle();
        await tap('Log in');
        await tap('Sign up');
        await tap('Watched');

        await show(ProfileAccount(
          id: '1',
          name: 'Alexandria Featherstonehaugh-Montgomery',
          email: 'a.very.long.address.for.testing@example.com',
          memberSince: DateTime(2024, 5),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Member since 2024'), findsOneWidget);
        await tap('Log out');
        expect(taps, ['login', 'signup', 'Watched', 'logout']);
      });

      testWidgets('auth pages fit: $name, text x$scale', (tester) async {
        await _pump(tester, const LoginPage(), size: size, textScale: scale);
        await _pump(tester, const SignupPage(), size: size, textScale: scale);
      });

      testWidgets('player controls and queue fit: $name, text x$scale',
          (tester) async {
        final queue = [
          for (var i = 0; i < 5; i++)
            MediaItem(uri: '/$i.mp4', title: 'A fairly long episode title $i'),
        ];
        int? selected;
        await _pump(
          tester,
          Scaffold(
            body: Stack(children: [
              PlayerControls(
                title: queue[1].title,
                subtitle: '2 of 5',
                ready: true,
                playing: true,
                position: const Duration(hours: 1, minutes: 2),
                duration: const Duration(hours: 2, minutes: 40),
                speed: 1.25,
                seekSeconds: 15,
                onClose: () {},
                onPlayPause: () {},
                onSeekBy: (_) {},
                onDrag: (_) {},
                onDragEnd: (_) {},
                onSpeed: (_) {},
                onPrevious: () {},
                onNext: () {},
                queueOpen: true,
                onQueue: () {},
                onLock: () {},
                onSubtitles: () {},
                onOptions: () {},
                onFit: () {},
                onRotate: () {},
              ),
              UpNextPanel(
                queue: queue,
                index: 1,
                onSelect: (i) => selected = i,
                onRemove: (_) {},
                onReorder: (_, __) {},
                onClose: () {},
              ),
            ]),
          ),
          size: size,
          textScale: scale,
        );
        expect(find.byType(Glass), findsNothing);
        expect(find.byType(BackdropFilter), findsNothing);
        await tester.tap(find.text('A fairly long episode title 0'));
        expect(selected, 0);
        // The seek buttons show the configured step, not a fixed 10.
        expect(find.text('15'), findsNWidgets(2));
      });
    }
  }

  test('subtitles: formats, encodings, overlap and delay', () {
    final service = SubtitleService.instance;
    const srt = '\uFEFF1\r\n00:00:01,000 --> 00:00:03,000\r\n<i>Hi</i>\r\n'
        '\r\n2\r\n00:00:02,500 --> 00:00:04,000\r\nthere\r\n';
    final cues = service.parse(srt);
    String? at(int ms, [int delay = 0]) => SubtitleService.textAt(
        cues, Duration(milliseconds: ms), Duration(milliseconds: delay));
    expect(at(500), isNull);
    expect(at(1000), 'Hi');
    expect(at(2600), 'Hi\nthere');
    expect(at(3000), 'there');
    expect(at(1000, 500), isNull);
    expect(at(1500, 500), 'Hi');
    expect(at(4000), isNull);
    expect(service.parse('WEBVTT\n\n00:01.000 --> 00:02.000\nYo').single.text,
        'Yo');
    expect(SubtitleService.decode([0xFF, 0xFE, 0x48, 0, 0x69, 0]), 'Hi');
    expect(SubtitleService.decode([0x63, 0xE9]), 'cé');
    expect(SubtitleService.decode(utf8.encode('é')), 'é');
  });

  test('recent items keep length, subtitle and progress', () async {
    const item = MediaItem(uri: '/p.mp4', title: 'p');
    expect(MediaLibrary.progress(item), isNull);
    final full =
        item.withDuration(const Duration(seconds: 100)).withSubtitle('/p.srt');
    final copy = MediaItem.tryParse(full.toMap())!;
    expect(copy.duration, const Duration(seconds: 100));
    expect(copy.subtitle, '/p.srt');
    final box = HiveHelper.boxIfOpen('content_progress')!;
    await box.put(MediaLibrary.positionKey('/p.mp4'), 25000);
    expect(MediaLibrary.progress(copy), 0.25);
    await box.clear();
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('player waiting and locked views fit: $name, text x$scale',
          (tester) async {
        var retried = false, unlocked = false;
        await _pump(
            tester,
            Scaffold(
                body: PlayerWaitingView(
              backdrop: '',
              title: 'A fairly long film title that needs room',
              server: 'Example server',
              onBack: () {},
              actions: [
                OutlinedButton(
                    onPressed: () {},
                    child: const Text('Use web player in browser',
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            )),
            size: size,
            textScale: scale);
        expect(find.text('Use web player in browser').hitTestable(),
            findsOneWidget);
        expect(
            tester.getBottomLeft(find.text('Trying Example server')).dy,
            lessThan(
                tester.getTopLeft(find.byType(LinearProgressIndicator)).dy));
        await _pump(
          tester,
          Scaffold(
            body: PlayerWaitingView(
              backdrop: '',
              title: 'A fairly long movie title that needs shortening',
              subtitle: 'Season 1, episode 3',
              unavailable: true,
              onBack: () {},
              onRetry: () => retried = true,
              actions: [
                OutlinedButton(
                    onPressed: () {}, child: const Text('Use web player')),
              ],
            ),
          ),
          size: size,
          textScale: scale,
        );
        await tester.ensureVisible(find.text('Try again'));
        await tester.tap(find.text('Try again'));
        expect(retried, isTrue);
        await _pump(
            tester,
            Scaffold(
                body: Stack(children: [
              const SubtitleText('Hello\nthere'),
              LockedControls(onUnlock: () => unlocked = true),
            ])),
            size: size,
            textScale: scale);
        await tester.tap(find.text('Unlock controls'));
        expect(unlocked, isTrue);
      });

      testWidgets('your videos rail and cards fit: $name, text x$scale',
          (tester) async {
        await tester.runAsync(() async {
          await HiveHelper.settings!.clear();
          await MediaLibrary.instance.remember(const MediaItem(
              uri: '/a.mp4',
              title: 'A long file name for a holiday video',
              duration: Duration(hours: 1, minutes: 2)));
        });
        await _pump(
            tester,
            const Scaffold(
                body: SingleChildScrollView(child: YourVideosRail())),
            size: size,
            textScale: scale);
        expect(find.text('1:02:00'), findsOneWidget);
      });
    }
  }

  testWidgets('your videos can be removed one by one or all at once',
      (tester) async {
    Future<void> tap(Finder finder) async {
      await tester.runAsync(() async {
        await tester.tap(finder);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
    }

    await tester.runAsync(() async {
      await HiveHelper.settings!.clear();
      for (final n in ['a', 'b', 'c']) {
        await MediaLibrary.instance
            .remember(MediaItem(uri: '/$n.mp4', title: 'Video $n'));
      }
    });
    await _pump(tester,
        const Scaffold(body: SingleChildScrollView(child: YourVideosRail())));
    await tap(find.byTooltip('Remove from recent').first);
    expect(find.text('Video c'), findsNothing);
    expect(find.text('Video b'), findsOneWidget);

    await tap(find.byTooltip('Remove all'));
    await tap(find.text('Cancel'));
    expect(MediaLibrary.instance.recent, hasLength(2));

    await tap(find.byTooltip('Remove all'));
    await tap(find.widgetWithText(FilledButton, 'Remove all'));
    expect(MediaLibrary.instance.recent, isEmpty);
    expect(find.text('Open file'), findsOneWidget);
  });

  testWidgets('splash mark sits exactly where the native one is',
      (tester) async {
    await _pump(tester, const SplashScreen());
    expect(tester.getCenter(find.byType(BrandMark)), const Offset(195, 422));
    expect(tester.getCenter(find.text('MovieDex')).dx, 195);
    expect(tester.getTopLeft(find.text('MovieDex')).dy, greaterThan(470));
    // Let the splash's timers finish.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('movie player says when nothing can be played', (tester) async {
    // Every request fails in tests, so no stream is ever found.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
        (_) async => null);
    await _pump(
      tester,
      WatchPage(
        title: 'Some film',
        data: Contentclass(
          id: 1,
          backdrop: '',
          title: 'Some film',
          language: 'en',
          genres: [],
          type: 'movie',
          description: '',
          poster: '',
        ),
      ),
      size: const Size(844, 390),
    );
    expect(find.text('Some film'), findsOneWidget);
    // Offered while still looking, not only once that has failed.
    expect(find.text('Getting your video ready…'), findsOneWidget);
    final web = find.textContaining('Use web player');
    expect(web, findsOneWidget);
    expect(tester.getCenter(web).dx, greaterThan(844 * 0.6));
    expect(tester.getCenter(web).dy, lessThan(80));
    for (var i = 0;
        i < 40 && find.text('Not available right now').evaluate().isEmpty;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Not available right now'), findsOneWidget);
    expect(find.text('Some film is not available right now'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('sign-up rejects short passwords', (tester) async {
    await _pump(tester, const SignupPage());
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'name');
    await tester.enterText(fields.at(1), 'a@b.c');
    await tester.enterText(fields.at(2), '1234567');
    await tester.enterText(fields.at(3), '1234567');
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.ensureVisible(find.text('Sign up'));
    await tester.tap(find.text('Sign up'));
    await tester.pump();
    expect(find.text('Use at least 8 characters'), findsOneWidget);
  });

  testWidgets('solid glass does no live blur', (tester) async {
    const page = Scaffold(
      body: Glass(child: Text('Panel')),
    );
    await _pump(tester, page);
    expect(find.byType(BackdropFilter), findsWidgets);
    await _pump(tester, page, glass: GlassStrength.solid);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
