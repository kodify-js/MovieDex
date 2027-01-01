import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/title_filters.dart';
import 'package:moviedex/api/title_feed.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/error_widget.dart';
import 'package:moviedex/widgets/filter_sheet.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/page_header.dart';
import 'package:moviedex/widgets/poster_card.dart';
import 'package:moviedex/widgets/skeletons.dart';

typedef FeedBuilder = TitleFeed Function(TitleFilters filters, String query);

/// Quick filters above an endless grid of the titles that match them, and
/// [query] when it is not empty. Used by Search and Explore.
class TitleBrowser extends StatefulWidget {
  final String query;
  final TitleFilters filters;
  final ValueChanged<TitleFilters> onFiltersChanged;

  /// Offers "Anime only" in the filter sheet.
  final bool canChangeAnime;
  final String heroScope;

  /// Replaces the TMDB client in tests.
  final FeedBuilder? feedBuilder;

  const TitleBrowser({
    super.key,
    this.query = '',
    required this.filters,
    required this.onFiltersChanged,
    required this.heroScope,
    this.canChangeAnime = false,
    this.feedBuilder,
  });

  @override
  State<TitleBrowser> createState() => _TitleBrowserState();
}

class _TitleBrowserState extends State<TitleBrowser> {
  late final Api _api = Api();
  final _scrollController = ScrollController();

  late TitleFeed _feed;
  List<Contentclass> _items = [];
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(TitleBrowser old) {
    super.didUpdateWidget(old);
    if (old.query == widget.query && old.filters == widget.filters) return;
    _restart();
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _restart() {
    _feed = widget.feedBuilder?.call(widget.filters, widget.query) ??
        _api.browse(widget.filters, query: widget.query);
    _items = [];
    _loading = false;
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    final feed = _feed;
    List<Contentclass> found = const [];
    Object? error;
    try {
      found = await feed.next();
    } catch (e) {
      error = e;
    }
    // The filters may have changed while waiting.
    if (!mounted || feed != _feed) return;
    setState(() {
      _loading = false;
      _error = error;
      _items = [..._items, ...found];
    });
  }

  void _retry() => setState(() {
        _load();
      });

  /// Loads more near the end, or when the first titles don't fill the window.
  void _onMetrics(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical || metrics.extentAfter > 800) return;
    if (_loading || _error != null || _items.isEmpty || !_feed.hasMore) return;
    _load();
  }

  void _change(TitleFilters filters) => widget.onFiltersChanged(filters);

  Future<void> _openSheet() async {
    FocusScope.of(context).unfocus();
    final result = await showFilterSheet(context, widget.filters,
        canChangeAnime: widget.canChangeAnime);
    if (result != null && mounted) _change(result);
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        _onMetrics(n.metrics);
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          _onMetrics(n.metrics);
          return false;
        },
        child: CustomScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(child: _buildFilterRow()),
            SliverToBoxAdapter(child: _buildGenreRow()),
            _buildTitle(),
            ..._buildContent(),
            SliverToBoxAdapter(
              child:
                  SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(List<Widget> pills) => MaxWidthBox(
        maxWidth: Responsive.maxPageWidth,
        alignment: Alignment.topLeft,
        child: ScrollConfiguration(
          behavior: const DragScrollBehavior().copyWith(scrollbars: false),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(
                horizontal: Responsive.pagePadding(context), vertical: 4),
            child: Row(spacing: 8, children: pills),
          ),
        ),
      );

  /// Everything but the genres: the sheet, the type, and what is active.
  Widget _buildFilterRow() {
    final f = widget.filters;
    Widget active(String label, TitleFilters without) => FilterPill(
        label: label,
        selected: true,
        removable: true,
        onTap: () => _change(without));
    return _row([
      FilterPill(
        icon: AppIcons.tune,
        label: f.count == 0 ? 'Filters' : 'Filters (${f.count})',
        onTap: _openSheet,
      ),
      for (final type in ContentType.values)
        FilterPill(
          label: type == ContentType.movie ? 'Movies' : 'TV shows',
          selected: f.type == type,
          onTap: () =>
              _change(f.copyWith(type: () => f.type == type ? null : type)),
        ),
      if (f.genres.length > 1)
        FilterPill(
          icon: AppIcons.upDown,
          label: f.matchAny ? 'Match any' : 'Match all',
          onTap: () => _change(f.copyWith(matchAny: !f.matchAny)),
        ),
      if (f.sort != TitleSort.popular)
        active(f.sort.label, f.copyWith(sort: TitleSort.popular)),
      if (f.period case final period?)
        active(period.label, f.copyWith(period: () => null)),
      if (f.minRating case final rating?)
        active('★ $rating+', f.copyWith(minRating: () => null)),
      if (f.length case final length?)
        active(length.label, f.copyWith(length: () => null)),
      if (f.language case final code? when !f.anime)
        active(browseLanguages[code]!, f.copyWith(language: () => null)),
      if (f.anime && widget.canChangeAnime)
        active('Anime only', f.copyWith(anime: false)),
      if (f.count > 0)
        FilterPill(
          icon: AppIcons.reset,
          label: 'Reset',
          onTap: () => _change(f.cleared()),
        ),
    ]);
  }

  Widget _buildGenreRow() {
    final f = widget.filters;
    return _row([
      for (final genre in [...browseGenres, ...browseThemes])
        if (f.type == null || genre.of(f.type!) != null)
          FilterPill(
            label: genre.name,
            selected: f.genres.contains(genre),
            onTap: () => _change(f.toggleGenre(genre)),
          ),
    ]);
  }

  String get _title {
    final f = widget.filters;
    if (widget.query.isNotEmpty) return 'Results for "${widget.query}"';
    final kind = switch (f.type) {
      ContentType.movie => f.anime ? 'anime movies' : 'movies',
      ContentType.tv => f.anime ? 'anime series' : 'TV shows',
      null => f.anime ? 'anime' : 'movies and shows',
    };
    if (f.genres.isEmpty) return '${f.sort.label} $kind';
    return f.genres.map((g) => g.name).join(f.matchAny ? ' or ' : ' + ');
  }

  Widget _buildTitle() => SliverMaxWidth(
        top: 14,
        bottom: 14,
        sliver: SliverToBoxAdapter(
          child: Text(
            _title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: Responsive.sectionTitleSize(context),
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
        ),
      );

  List<Widget> _buildContent() {
    if (_items.isEmpty) {
      if (_loading) {
        return const [SliverMaxWidth(sliver: SliverPosterGridSkeleton())];
      }
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _error != null
              ? ContentErrorWidget(error: '$_error', onRetry: _retry)
              : _buildEmpty(),
        ),
      ];
    }
    return [
      SliverMaxWidth(sliver: _buildGrid()),
      if (_error != null)
        SliverToBoxAdapter(
          child: ContentErrorWidget(error: '$_error', onRetry: _retry),
        )
      else if (_feed.hasMore)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
    ];
  }

  Widget _buildEmpty() {
    final f = widget.filters;
    final searching = widget.query.isNotEmpty;
    final (
      String message,
      String label,
      TitleFilters next
    )? help = f.genres.length > 1 && !f.matchAny
        ? (
            'Few titles match every genre at once.',
            'Match any genre',
            f.copyWith(matchAny: true)
          )
        : f.count > 0
            ? ('Your filters may be too narrow.', 'Reset filters', f.cleared())
            : f.anime && widget.canChangeAnime
                ? (
                    'Anime mode is on, so only anime is searched.',
                    'Search everything',
                    f.copyWith(anime: false)
                  )
                : null;
    return StatusView(
      icon: AppIcons.search,
      title: searching
          ? 'No results for "${widget.query}"'
          : 'Nothing matches these filters',
      message: help?.$1 ?? 'Try different keywords or check the spelling.',
      action: help == null
          ? null
          : GlassButton(label: help.$2, onPressed: () => _change(help.$3)),
    );
  }

  Widget _buildGrid() {
    final extent = Responsive.gridMaxExtent(context);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns =
            (constraints.crossAxisExtent / extent).ceil().clamp(1, 12);
        return AnimationLimiter(
          // Animate again for new results, not for more of the same.
          key: ObjectKey(_feed),
          child: SliverGrid(
            gridDelegate: Responsive.posterGridDelegate(context),
            delegate: SliverChildBuilderDelegate(
              (context, index) => StaggeredEntrance(
                index: index,
                columnCount: columns,
                child: _buildCard(_items[index], extent),
              ),
              childCount: _items.length,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCard(Contentclass content, double width) {
    // Movies and shows can share TMDB ids.
    final heroTag = '${widget.heroScope}-${content.type}-${content.id}';
    final rating = content.rating ?? 0;
    final date = content.releaseDate ?? '';
    return PosterCard(
      imageUrl: content.poster,
      heroTag: heroTag,
      width: width,
      title: content.title,
      subtitle: [
        if (rating > 0) '★ ${rating.toStringAsFixed(1)}',
        if (date.length >= 4) date.substring(0, 4),
        // Short enough for the narrowest poster.
        if (widget.filters.type == null && content.type == ContentType.tv.value)
          'TV',
      ].join('  '),
      onTap: () {
        HapticFeedback.selectionClick();
        FocusScope.of(context).unfocus();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => Infopage(
              id: content.id,
              title: content.title,
              type: content.type,
              posterUrl: content.poster,
              heroTag: heroTag,
            ),
          ),
        );
      },
    );
  }
}
