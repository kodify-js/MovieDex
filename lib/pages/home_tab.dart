import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/search_page.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/services/playback_launcher.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/format_utils.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/anime_toggle.dart';
import 'package:moviedex/widgets/brand.dart';
import 'package:moviedex/widgets/browse_view.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/media_rails.dart';
import 'package:moviedex/widgets/page_header.dart';

/// Home: a featured title, what you were watching, your own videos, your
/// list, then charts. Your own content also works offline.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final Api _api = Api();

  /// 0 over the artwork, 1 once the page has scrolled past its top.
  final ValueNotifier<double> _headerOpacity = ValueNotifier(0);

  Future<List<Contentclass>> _popular(ContentType type) =>
      _api.getPopular(type: type.value, language: 'en');

  Future<List<Contentclass>> _trending(ContentType type) =>
      _api.getTrending(type: type.value, language: 'en');

  late final List<BrowseRow> _rows = [
    BrowseRow('Top movies today', () => _trending(ContentType.movie),
        ranked: true),
    BrowseRow('Top shows today', () => _trending(ContentType.tv), ranked: true),
    BrowseRow('Popular movies', () => _popular(ContentType.movie)),
    BrowseRow('Popular shows', () => _popular(ContentType.tv)),
  ];

  late final List<BrowseRow> _animeRows = [
    BrowseRow('Airing now', () => _anime(ContentType.tv, AnimeChart.airing),
        ranked: true),
    BrowseRow('Popular anime movies', () => _anime(ContentType.movie)),
    BrowseRow(
        'Top rated series', () => _anime(ContentType.tv, AnimeChart.topRated)),
    BrowseRow('Top rated anime movies',
        () => _anime(ContentType.movie, AnimeChart.topRated)),
  ];

  Future<List<Contentclass>> _anime(ContentType type,
          [AnimeChart chart = AnimeChart.popular]) =>
      _api.getAnime(type: type.value, chart: chart);

  late bool _animeMode = SettingsService.instance.animeMode;

  @override
  void initState() {
    super.initState();
    SettingsService.instance.addListener(_onSettings);
  }

  void _onSettings() {
    final anime = SettingsService.instance.animeMode;
    if (anime == _animeMode || !mounted) return;
    // The page starts again from the top.
    _headerOpacity.value = 0;
    setState(() => _animeMode = anime);
  }

  @override
  void dispose() {
    SettingsService.instance.removeListener(_onSettings);
    _headerOpacity.dispose();
    super.dispose();
  }

  void _openSearch() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const SearchPage()));

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.depth == 0) {
      _headerOpacity.value = (n.metrics.pixels / 160).clamp(0.0, 1.0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final compact = Responsive.isCompact(context);
    final view = BrowseView(
      key: ValueKey(_animeMode),
      fullBleed: compact,
      header: compact
          ? null
          : PageHeader(
              title: 'Home',
              actions: [
                const AnimeToggle(),
                GlassIconButton(
                  icon: AppIcons.search,
                  tooltip: 'Search',
                  onPressed: _openSearch,
                ),
              ],
            ),
      fetchFeatured: () =>
          _animeMode ? _anime(ContentType.tv) : _popular(ContentType.movie),
      local: const _YourContent(),
      rows: _animeMode ? _animeRows : _rows,
    );
    // The same tree at every width: turning the phone must not throw away the
    // loaded page and its scroll position.
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
            onNotification: _onScroll, child: view),
        if (compact)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _HomeBar(opacity: _headerOpacity, onSearch: _openSearch),
          ),
      ],
    );
  }
}

/// Logo and search over the featured artwork; gains a solid background as the
/// page scrolls so the status bar stays readable.
class _HomeBar extends StatelessWidget {
  final ValueNotifier<double> opacity;
  final VoidCallback onSearch;
  const _HomeBar({required this.opacity, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).colorScheme.surface;
    return ValueListenableBuilder<double>(
      valueListenable: opacity,
      builder: (context, t, child) =>
          ColoredBox(color: page.withValues(alpha: t * 0.96), child: child),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          child: Row(
            children: [
              const Expanded(
                child: Align(
                    alignment: Alignment.centerLeft, child: BrandLockup()),
              ),
              const AnimeToggle(),
              IconButton(
                tooltip: 'Search',
                onPressed: onSearch,
                icon: const Icon(AppIcons.search, size: 24),
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Continue watching, your videos and My List, rebuilt whenever their boxes
/// change.
class _YourContent extends StatefulWidget {
  const _YourContent();

  @override
  State<_YourContent> createState() => _YourContentState();
}

class _YourContentState extends State<_YourContent> {
  bool _opening = false;

  static List<ListItem> _safe(List<ListItem> Function() load) {
    try {
      return load();
    } catch (e) {
      debugPrint('HomeTab: failed to load saved titles: $e');
      return const [];
    }
  }

  static ({int? season, int? episode}) _episode(ListItem item) {
    if (item.type != ContentType.tv.value) return (season: null, episode: null);
    final box = HiveHelper.boxIfOpen(ContentStore.boxName);
    int? savedNumber(String key, String prefix) => int.tryParse(
        '${box?.get('tv:${item.contentId}:$key')}'.replaceFirst(prefix, ''));
    return (
      season: item.season ?? savedNumber('season', 'S') ?? 1,
      episode: item.episode ?? savedNumber('episode', 'E') ?? 1,
    );
  }

  static String _caption(ListItem item) {
    final episode = _episode(item);
    final label = episode.season == null
        ? 'Movie'
        : 'S${episode.season} E${episode.episode}';
    final position = item.positionMs;
    final duration = item.durationMs;
    if (position == null || duration == null || item.watchedFraction == null) {
      return label;
    }
    final left =
        FormatUtils.formatTimeLeft(Duration(milliseconds: duration - position));
    return episode.season == null ? left : '$label · $left';
  }

  Future<void> _open(ListItem item) async {
    if (_opening) return;
    _opening = true;
    try {
      final episode = _episode(item);
      final data = await Api().getDetails(id: item.contentId, type: item.type);
      if (!mounted) return;
      String? airDate;
      for (final season in data.seasons ?? const <Season>[]) {
        if (season.season == episode.season) airDate = season.airDate;
      }
      await PlaybackLauncher.play(
        context,
        data: data,
        season: episode.season,
        episode: episode.episode,
        airDate: airDate,
        resumeFromProgress: (item.positionMs ?? 0) > 0,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open ${item.title}. Try again.')),
        );
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final boxes = [
      HiveHelper.boxIfOpen<ListItem>('watch_history')?.listenable(),
      HiveHelper.boxIfOpen<ListItem>(WatchHistoryService.continueBoxName)
          ?.listenable(),
      HiveHelper.boxIfOpen(ContentStore.boxName)?.listenable(),
      HiveHelper.boxIfOpen<ListItem>(ListService.boxName)?.listenable(),
      HiveHelper.settings?.listenable(keys: [
        'incognitoMode',
        WatchHistoryService.progressAccountKey,
        WatchHistoryService.removedKey,
      ]),
    ];
    return ListenableBuilder(
      listenable: Listenable.merge(boxes),
      builder: (context, _) {
        final history =
            _safe(() => WatchHistoryService.instance.getContinueWatching());
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SavedRail(
              title: 'Continue watching',
              heroScope: 'home-history',
              list: SavedTitles.continueWatching,
              items: history.take(20).toList(),
              caption: _caption,
              onOpen: _open,
            ),
            const YourVideosRail(),
            SavedRail(
              title: 'My List',
              heroScope: 'home-list',
              list: SavedTitles.myList,
              items: _safe(ListService.instance.getList),
            ),
          ],
        );
      },
    );
  }
}
