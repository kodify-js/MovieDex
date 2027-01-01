import 'package:flutter/material.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/components/carousel.dart';
import 'package:moviedex/components/horizontal_scroll_list.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/error_widget.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/skeletons.dart';

/// One horizontal row on a browse page.
class BrowseRow {
  final String title;
  final Future<List<Contentclass>> Function() fetch;
  final bool ranked;
  const BrowseRow(this.title, this.fetch, {this.ranked = false});
}

/// Hero carousel followed by lazily-built poster rows. Pull to refresh
/// reloads everything.
///
/// [header] scrolls with the content. [local] is shown between the hero and
/// the rows and stays available when the network request fails.
class BrowseView extends StatefulWidget {
  final Future<List<Contentclass>> Function() fetchFeatured;
  final List<BrowseRow> rows;
  final Widget? header;
  final Widget? local;

  /// Draws the hero edge to edge behind the status bar (Home on phones).
  final bool fullBleed;

  const BrowseView({
    super.key,
    required this.fetchFeatured,
    required this.rows,
    this.header,
    this.local,
    this.fullBleed = false,
  });

  @override
  State<BrowseView> createState() => _BrowseViewState();
}

class _BrowseViewState extends State<BrowseView> {
  late Future<List<Contentclass>> _featured;

  /// Bumped on refresh so rows re-create their state (and refetch).
  int _generation = 0;

  /// Own scroll memory: Home, Movies and TV shows share one route and would
  /// otherwise restore each other's positions.
  PageStorageBucket _bucket = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    _featured = widget.fetchFeatured();
  }

  Future<void> _refresh() async {
    final next = widget.fetchFeatured();
    setState(() {
      _featured = next;
      _generation++;
      _bucket = PageStorageBucket();
    });
    try {
      await next;
    } catch (_) {
      // Error state is rendered by the FutureBuilder.
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      edgeOffset: MediaQuery.paddingOf(context).top,
      child: FutureBuilder<List<Contentclass>>(
        future: _featured,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final failed = snapshot.hasError && !loading;
          final heroHeight = widget.fullBleed
              ? (MediaQuery.sizeOf(context).height * 0.66).clamp(380.0, 640.0)
              : Responsive.heroHeight(context);

          return PageStorage(
              bucket: _bucket,
              child: CustomScrollView(
                key: PageStorageKey('browse-$_generation'),
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (widget.header != null)
                    SliverToBoxAdapter(
                        key: const ValueKey('header'), child: widget.header),
                  if (failed)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                            0,
                            widget.fullBleed
                                ? MediaQuery.paddingOf(context).top + 64
                                : 32,
                            0,
                            32),
                        child: ContentErrorWidget(
                          error: snapshot.error.toString(),
                          onRetry: _refresh,
                        ),
                      ),
                    )
                  else
                    SliverToBoxAdapter(
                      key: const ValueKey('hero'),
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, Motion.long),
                        switchInCurve: Motion.enter,
                        switchOutCurve: Motion.exit,
                        child: loading
                            ? HeroSkeleton(
                                key: const ValueKey('hero-skeleton'),
                                height: heroHeight,
                                fullBleed: widget.fullBleed,
                              )
                            : Carousel(
                                key: ValueKey('hero-$_generation'),
                                data: (snapshot.data ?? const [])
                                    .take(8)
                                    .toList(),
                                height: heroHeight,
                                fullBleed: widget.fullBleed,
                              ),
                      ),
                    ),
                  if (widget.local != null)
                    SliverToBoxAdapter(
                        key: const ValueKey('local'), child: widget.local),
                  if (loading)
                    SliverList.builder(
                      itemCount: 2,
                      itemBuilder: (_, __) => const PosterRowSkeleton(),
                    )
                  else if (!failed)
                    SliverMaxWidth(
                      key: const ValueKey('rows'),
                      padHorizontally: false,
                      sliver: SliverList.builder(
                        itemCount: widget.rows.length,
                        itemBuilder: (context, index) {
                          final row = widget.rows[index];
                          return HorizontalScrollList(
                            key: ValueKey('${row.title}-$_generation'),
                            title: row.title,
                            fetchMovies: row.fetch,
                            showNumber: row.ranked,
                          );
                        },
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 24),
                  ),
                ],
              ));
        },
      ),
    );
  }
}
