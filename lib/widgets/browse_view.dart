import 'package:flutter/material.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/components/carousel.dart';
import 'package:moviedex/components/horizontal_scroll_list.dart';
import 'package:moviedex/pages/search_page.dart';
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

/// Shared layout of the Movies and TV Shows tabs: app bar, hero carousel and
/// lazily-built poster rows. Pull to refresh reloads everything.
class BrowseView extends StatefulWidget {
  final Future<List<Contentclass>> Function() fetchFeatured;
  final List<BrowseRow> rows;

  const BrowseView({
    super.key,
    required this.fetchFeatured,
    required this.rows,
  });

  @override
  State<BrowseView> createState() => _BrowseViewState();
}

class _BrowseViewState extends State<BrowseView> {
  late Future<List<Contentclass>> _featured;

  /// Bumped on refresh so rows re-create their state (and refetch).
  int _generation = 0;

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
    });
    try {
      await next;
    } catch (_) {
      // Error state is rendered by the FutureBuilder.
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = Responsive.pagePadding(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'MovieDex',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        titleSpacing: pad,
        toolbarHeight: Responsive.isShortHeight(context) ? 48 : kToolbarHeight,
        actions: [
          IconButton(
            tooltip: 'Search',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const SearchPage()),
              );
            },
            icon: const Icon(Icons.search),
          ),
          SizedBox(width: (pad - 12).clamp(4.0, 40.0)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<Contentclass>>(
          future: _featured,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState == ConnectionState.waiting;
            if (snapshot.hasError && !loading) {
              return LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight),
                    child: ContentErrorWidget(
                      error: snapshot.error.toString(),
                      onRetry: _refresh,
                    ),
                  ),
                ),
              );
            }

            final heroHeight = Responsive.heroHeight(context);
            return CustomScrollView(
              key: PageStorageKey('browse-$_generation'),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: AnimatedSwitcher(
                    duration: Motion.of(context, Motion.long),
                    switchInCurve: Motion.enter,
                    switchOutCurve: Motion.exit,
                    child: loading
                        ? HeroSkeleton(
                            key: const ValueKey('hero-skeleton'),
                            height: heroHeight,
                          )
                        : Carousel(
                            key: ValueKey('hero-$_generation'),
                            data: snapshot.data ?? const [],
                          ),
                  ),
                ),
                if (loading)
                  SliverList.builder(
                    itemCount: 3,
                    itemBuilder: (_, __) => const PosterRowSkeleton(),
                  )
                else
                  SliverMaxWidth(
                    padHorizontally: false,
                    bottom: 24,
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
              ],
            );
          },
        ),
      ),
    );
  }
}
