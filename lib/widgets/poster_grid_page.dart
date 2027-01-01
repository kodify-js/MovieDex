import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/page_header.dart';
import 'package:moviedex/widgets/poster_card.dart';
import 'package:moviedex/widgets/saved_title_options.dart';

/// Full page around a [PosterGridView].
class PosterGridPage extends StatelessWidget {
  final String title;
  final Widget child;
  const PosterGridPage({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return AmbientScaffold(
      body: Column(
        children: [
          PageHeader(title: title, back: true),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Responsive poster grid used by "My List" and "Watch History". Reloads
/// [loadItems] when [listenable] fires and when coming back from a title.
class PosterGridView extends StatefulWidget {
  final Listenable? listenable;
  final List<ListItem> Function() loadItems;
  final IconData emptyIcon;
  final String emptyText;
  final String heroScope;

  /// The list the titles can be removed from.
  final SavedTitles list;

  const PosterGridView({
    super.key,
    this.listenable,
    required this.loadItems,
    required this.emptyIcon,
    required this.emptyText,
    required this.heroScope,
    required this.list,
  });

  @override
  State<PosterGridView> createState() => _PosterGridViewState();
}

class _PosterGridViewState extends State<PosterGridView> {
  late List<ListItem> _items = _load();

  @override
  void initState() {
    super.initState();
    widget.listenable?.addListener(_reload);
  }

  @override
  void dispose() {
    widget.listenable?.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (mounted) setState(() => _items = _load());
  }

  List<ListItem> _load() {
    try {
      return widget.loadItems();
    } catch (e) {
      debugPrint('PosterGridView: failed to load items: $e');
      return const [];
    }
  }

  Future<void> _open(ListItem item, String heroTag) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Infopage(
          id: item.contentId,
          type: item.type,
          title: item.title,
          posterUrl: item.poster,
          heroTag: heroTag,
        ),
      ),
    );
    if (mounted) setState(() => _items = _load());
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      return StatusView(icon: widget.emptyIcon, title: widget.emptyText);
    }
    return _buildGrid();
  }

  Widget _buildGrid() {
    final extent = Responsive.gridMaxExtent(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverMaxWidth(
            top: 4,
            bottom: MediaQuery.paddingOf(context).bottom + 24,
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final columns =
                    (constraints.crossAxisExtent / extent).ceil().clamp(1, 12);
                return AnimationLimiter(
                  child: SliverGrid(
                    gridDelegate: Responsive.posterGridDelegate(context),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = _items[index];
                        final tag =
                            '${widget.heroScope}-${item.type}-${item.contentId}-$index';
                        return StaggeredEntrance(
                          index: index,
                          columnCount: columns,
                          child: PosterCard(
                            imageUrl: item.poster,
                            heroTag: tag,
                            width: extent,
                            title: item.title,
                            onTap: () => _open(item, tag),
                            onMore: () => showSavedTitleOptions(
                                this.context, widget.list, item),
                          ),
                        );
                      },
                      childCount: _items.length,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
