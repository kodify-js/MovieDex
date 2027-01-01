import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/poster_card.dart';
import 'package:moviedex/widgets/skeletons.dart';

/// Kept for backwards compatibility; prefer [DragScrollBehavior].
class HorizontalScrollBehavior extends DragScrollBehavior {
  const HorizontalScrollBehavior();
}

/// A titled horizontal row of posters loaded from [fetchMovies].
///
/// * poster size follows [Responsive.posterWidth]
/// * shimmer skeleton while loading, retry on error
/// * mouse drag + hover arrow buttons on wide/pointer screens
/// * staggered entrance, hover/press scale, Hero to the info page
class HorizontalScrollList extends StatefulWidget {
  final String title;
  final Future<dynamic> Function() fetchMovies;
  final bool showNumber;

  /// Overrides the responsive poster width.
  final double? itemWidth;

  const HorizontalScrollList({
    super.key,
    required this.title,
    required this.fetchMovies,
    this.showNumber = false,
    this.itemWidth,
  });

  @override
  State<HorizontalScrollList> createState() => _HorizontalScrollListState();
}

class _HorizontalScrollListState extends State<HorizontalScrollList>
    with AutomaticKeepAliveClientMixin {
  late Future<dynamic> _future;
  final ScrollController _controller = ScrollController();
  bool _hovering = false;
  bool _canLeft = false;
  bool _canRight = false;

  // Unique per row instance, so the same title in two rows (or two routes)
  // never produces duplicate Hero tags.
  late final String _heroScope = '${widget.title}-${identityHashCode(this)}';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _future = widget.fetchMovies();
    _controller.addListener(_updateArrows);
  }

  @override
  void dispose() {
    _controller.removeListener(_updateArrows);
    _controller.dispose();
    super.dispose();
  }

  void _retry() {
    setState(() => _future = widget.fetchMovies());
  }

  void _updateArrows() {
    if (!_controller.hasClients || !mounted) return;
    final pos = _controller.position;
    final left = pos.pixels > pos.minScrollExtent + 4;
    final right = pos.pixels < pos.maxScrollExtent - 4;
    if (left != _canLeft || right != _canRight) {
      setState(() {
        _canLeft = left;
        _canRight = right;
      });
    }
  }

  void _scrollBy(double direction) {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final target = (pos.pixels + direction * pos.viewportDimension * 0.8)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (Motion.reduced(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(target,
          duration: const Duration(milliseconds: 450),
          curve: Motion.emphasized);
    }
  }

  void _openInfo(Contentclass item, String heroTag) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Infopage(
          id: item.id,
          title: item.title,
          type: item.type,
          posterUrl: item.poster,
          heroTag: heroTag,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final pad = Responsive.pagePadding(context);
    final itemWidth = widget.itemWidth ?? Responsive.posterWidth(context);
    final itemHeight = itemWidth * 1.5;
    final spacing = Responsive.value(context, compact: 10.0, medium: 12.0);

    return FutureBuilder<dynamic>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const PosterRowSkeleton();
        }

        final List<Contentclass> data = snapshot.data is List
            ? List<Contentclass>.from(
                (snapshot.data as List).whereType<Contentclass>())
            : const [];

        // Hide rows that came back empty instead of showing a dead header.
        if (!snapshot.hasError && data.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 16, pad, 6),
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Responsive.sectionTitleSize(context),
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            if (snapshot.hasError)
              _buildError(pad, itemHeight)
            else
              _buildRow(data, pad, itemWidth, itemHeight, spacing),
          ],
        );
      },
    );
  }

  Widget _buildError(double pad, double height) {
    return SizedBox(
      height: height * 0.5,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded, color: Colors.white54),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                "Couldn't load this row",
                style: TextStyle(color: Colors.white70),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(List<Contentclass> data, double pad, double itemWidth,
      double itemHeight, double spacing) {
    // Vertical padding leaves room for the hover scale and shadow.
    const vPad = 10.0;
    final showArrows = Responsive.isTabletOrLarger(context) &&
        (Responsive.hasPointer || Responsive.isDesktop(context));

    final list = ScrollConfiguration(
      behavior: const DragScrollBehavior(),
      child: AnimationLimiter(
        child: ListView.separated(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: vPad),
          itemCount: data.length,
          separatorBuilder: (_, __) => SizedBox(width: spacing),
          itemBuilder: (context, index) {
            final item = data[index];
            final heroTag = 'poster-$_heroScope-${item.id}-$index';
            return StaggeredEntrance(
              index: index,
              horizontal: true,
              child: SizedBox(
                width: itemWidth,
                height: itemHeight,
                child: PosterCard(
                  imageUrl: item.poster,
                  width: itemWidth,
                  heroTag: heroTag,
                  semanticLabel: item.title,
                  badge: widget.showNumber ? RankBadge(rank: index + 1) : null,
                  onTap: () => _openInfo(item, heroTag),
                ),
              ),
            );
          },
        ),
      ),
    );

    return SizedBox(
      height: itemHeight + vPad * 2,
      child: ClipRect(
        // Clip only horizontally-overflowing hover scale at the edges.
        clipBehavior: Clip.hardEdge,
        child: !showArrows
            ? list
            : MouseRegion(
                onEnter: (_) {
                  _updateArrows();
                  setState(() => _hovering = true);
                },
                onExit: (_) => setState(() => _hovering = false),
                child: Stack(
                  children: [
                    Positioned.fill(child: list),
                    _arrow(left: true, visible: _hovering && _canLeft),
                    _arrow(left: false, visible: _hovering && _canRight),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _arrow({required bool left, required bool visible}) {
    return Positioned(
      top: 0,
      bottom: 0,
      left: left ? 0 : null,
      right: left ? null : 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: Motion.of(context, Motion.short),
          child: Container(
            width: 56,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: left ? Alignment.centerLeft : Alignment.centerRight,
                end: left ? Alignment.centerRight : Alignment.centerLeft,
                colors: [
                  Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
                  Colors.transparent,
                ],
              ),
            ),
            alignment: Alignment.center,
            child: IconButton.filledTonal(
              tooltip: left ? 'Scroll left' : 'Scroll right',
              onPressed: () => _scrollBy(left ? -1 : 1),
              icon: Icon(left
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded),
            ),
          ),
        ),
      ),
    );
  }
}
