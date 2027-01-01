import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/poster_card.dart';

/// Full-page responsive poster grid used by "My List" and "Watch History".
/// Reloads [loadItems] when coming back from the info page.
class PosterGridPage extends StatefulWidget {
  final String title;
  final List<ListItem> Function() loadItems;
  final IconData emptyIcon;
  final String emptyText;
  final String heroScope;

  const PosterGridPage({
    super.key,
    required this.title,
    required this.loadItems,
    required this.emptyIcon,
    required this.emptyText,
    required this.heroScope,
  });

  @override
  State<PosterGridPage> createState() => _PosterGridPageState();
}

class _PosterGridPageState extends State<PosterGridPage> {
  late List<ListItem> _items = _load();

  List<ListItem> _load() {
    try {
      return widget.loadItems();
    } catch (e) {
      debugPrint('PosterGridPage: failed to load items: $e');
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
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _items.isEmpty ? _buildEmpty() : _buildGrid(),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: FadeInUp(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.emptyIcon,
                  size: 64, color: Colors.white.withValues(alpha: 0.5)),
              const SizedBox(height: 16),
              Text(
                widget.emptyText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGrid() {
    final extent = Responsive.gridMaxExtent(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverMaxWidth(
            top: 16,
            bottom: 24,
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
