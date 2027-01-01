import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_debouncer/flutter_debouncer.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/utils/ui_constants.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/poster_card.dart';
import 'package:moviedex/widgets/skeletons.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final Api api = Api();
  bool isSearching = false;
  bool isSearched = false;
  String searchQuery = '';
  final TextEditingController textEditingController = TextEditingController();
  final Debouncer _debouncer = Debouncer();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  /// Cached futures so rebuilds (focus changes, typing, resizes) don't
  /// refetch.
  late Future<List<Contentclass>> _popularFuture;
  Future<List<Contentclass>>? _searchFuture;
  String _searchFutureQuery = '';

  static const _background = Color(0xFF141414);

  void _handleTextFieldChange(String value) {
    _debouncer.debounce(
      duration: const Duration(milliseconds: 500),
      onDebounce: () {
        if (!mounted) return;
        setState(() {
          searchQuery = value;
          isSearched = true;
        });
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _popularFuture = _fetchPopular();

    _focusNode.addListener(() {
      if (mounted) setState(() => isSearching = _focusNode.hasFocus);
    });

    textEditingController.addListener(() {
      final text = textEditingController.text;
      if (text.isNotEmpty) {
        if (text != searchQuery) _handleTextFieldChange(text);
      } else if (mounted) {
        setState(() {
          isSearched = false;
          searchQuery = '';
        });
      }
    });
  }

  @override
  void dispose() {
    _debouncer.cancel();
    textEditingController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<List<Contentclass>> _fetchPopular() => api.getPopular(
        type: 'movie',
        imageSize: ImageSize.w342,
        language: 'en',
      );

  Future<List<Contentclass>> _searchFor(String query) {
    if (_searchFuture == null || _searchFutureQuery != query) {
      _searchFutureQuery = query;
      _searchFuture = api
          .search(query: query)
          .then((value) => List<Contentclass>.from(value as List));
    }
    return _searchFuture!;
  }

  void _retry() {
    setState(() {
      if (isSearched && searchQuery.isNotEmpty) {
        _searchFuture = null;
      } else {
        _popularFuture = _fetchPopular();
      }
    });
  }

  bool get _showingResults => isSearched && searchQuery.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(scaffoldBackgroundColor: _background),
      child: Scaffold(
        body: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: CustomScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics()),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  _buildHeaderSection(),
                  _buildContent(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    final pad = Responsive.pagePadding(context);
    final padding = MediaQuery.paddingOf(context);
    return Container(
      color: _background,
      padding: EdgeInsets.only(
        top: padding.top + 8,
        left: (pad - 8).clamp(4.0, 64.0) + padding.left,
        right: pad + padding.right,
        bottom: 12,
      ),
      child: MaxWidthBox(
        maxWidth: Responsive.maxContentWidth,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            Expanded(child: _buildSearchField()),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final duration = Motion.of(context, Motion.medium);
    return AnimatedContainer(
      duration: duration,
      curve: Motion.emphasized,
      height: UIConstants.searchBarHeight,
      decoration: BoxDecoration(
        color: isSearching ? Colors.grey[800] : Colors.grey[900],
        borderRadius: BorderRadius.circular(isSearching ? 16 : 24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: isSearching ? 12 : 5,
            offset: const Offset(0, 3),
          )
        ],
      ),
      child: TextField(
        controller: textEditingController,
        focusNode: _focusNode,
        autofocus: Responsive.hasPointer,
        textInputAction: TextInputAction.search,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        decoration: InputDecoration(
          hintText: 'Search movies and shows...',
          hintStyle: TextStyle(color: Colors.grey[400]),
          prefixIcon: AnimatedContainer(
            duration: duration,
            padding: EdgeInsets.only(
              left: isSearching ? 12 : 16,
              right: isSearching ? 8 : 12,
            ),
            child: Icon(
              Icons.search,
              color: isSearching
                  ? Theme.of(context).colorScheme.primary
                  : Colors.grey,
            ),
          ),
          suffixIcon: textEditingController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, color: Colors.grey),
                  tooltip: 'Clear',
                  onPressed: () {
                    textEditingController.clear();
                    setState(() {
                      isSearched = false;
                      searchQuery = '';
                    });
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
        ),
        // Rebuild so the clear button appears immediately.
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildHeaderSection() {
    return SliverMaxWidth(
      maxWidth: Responsive.maxPageWidth,
      top: 16,
      bottom: 16,
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.medium),
              switchInCurve: Motion.enter,
              switchOutCurve: Motion.exit,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, if (current != null) current],
              ),
              child: Text(
                _showingResults
                    ? 'Results for "$searchQuery"'
                    : 'Trending Movies',
                key: ValueKey(searchQuery),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: Responsive.sectionTitleSize(context),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (!_showingResults)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Discover popular movies from around the world',
                  style: TextStyle(color: Colors.grey[400], fontSize: 14),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final future = _showingResults ? _searchFor(searchQuery) : _popularFuture;
    return FutureBuilder<List<Contentclass>>(
      key: ValueKey(_showingResults ? 'search:$searchQuery' : 'popular'),
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverMaxWidth(
            bottom: 24,
            sliver: SliverPosterGridSkeleton(),
          );
        }
        if (snapshot.hasError) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: _buildErrorWidget(snapshot.error.toString()),
          );
        }
        final data = snapshot.data ?? const <Contentclass>[];
        if (data.isEmpty && _showingResults) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: _buildEmpty(),
          );
        }
        return SliverMaxWidth(
          bottom: 24,
          sliver: _buildContentGrid(data),
        );
      },
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: FadeInUp(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                'No results found for "$searchQuery"',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, color: Colors.white70),
              ),
              const SizedBox(height: 8),
              const Text(
                'Try different keywords or check spelling',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorWidget(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.redAccent),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, color: Colors.white70),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentGrid(List<Contentclass> data) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final extent = Responsive.gridMaxExtent(context);
        final columns =
            (constraints.crossAxisExtent / extent).ceil().clamp(1, 12);
        return AnimationLimiter(
          key: ValueKey('grid:$_searchFutureQuery:$_showingResults'),
          child: SliverGrid(
            gridDelegate: Responsive.posterGridDelegate(context),
            delegate: SliverChildBuilderDelegate(
              (context, index) => StaggeredEntrance(
                index: index,
                columnCount: columns,
                child: _buildContentItem(data[index], index),
              ),
              childCount: data.length,
            ),
          ),
        );
      },
    );
  }

  Widget _buildContentItem(Contentclass content, int index) {
    // Movies and shows can share TMDB ids: include type + index.
    final heroTag = 'search-${content.type}-${content.id}-$index';
    final rating = content.rating;
    return PosterCard(
      imageUrl: content.poster,
      heroTag: heroTag,
      radius: 16,
      width: Responsive.gridMaxExtent(context),
      title: content.title,
      subtitle: rating != null && rating > 0
          ? '★ ${rating.toStringAsFixed(1)}'
          : null,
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
