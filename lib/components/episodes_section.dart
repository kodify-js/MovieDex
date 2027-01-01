import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/components/episodes_list.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/skeletons.dart';

/// Season picker + episode list on the info page. Uses two columns when
/// there is enough room (>= 1100dp of available width).
class EpisodesSection extends StatefulWidget {
  final Contentclass data;
  final int initialSeason;
  const EpisodesSection(
      {super.key, required this.data, this.initialSeason = 1});

  @override
  State<EpisodesSection> createState() => _EpisodesSectionState();
}

class _EpisodesSectionState extends State<EpisodesSection> {
  final Api api = Api();
  late int selectedSeason;
  List<Episode>? episodes;
  bool isLoading = false;
  bool hasError = false;
  String? airDate;
  int _request = 0;

  int get _seasonCount {
    final count = widget.data.seasons?.length ?? 0;
    return count < 1 ? 1 : count;
  }

  @override
  void initState() {
    super.initState();
    selectedSeason = widget.initialSeason.clamp(1, _seasonCount);
    _loadEpisodes();
  }

  Future<void> _loadEpisodes() async {
    final request = ++_request;
    setState(() {
      isLoading = true;
      hasError = false;
    });
    try {
      final result = await api.getEpisodes(
        id: widget.data.id,
        season: selectedSeason,
      );
      final newEpisodes = List<Episode>.from(result as List);
      // Ignore stale responses (season changed meanwhile) and disposal.
      if (!mounted || request != _request) return;
      setState(() {
        airDate = newEpisodes.isNotEmpty ? newEpisodes.first.airDate : null;
        episodes = newEpisodes;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('EpisodesSection: failed to load episodes: $e');
      if (!mounted || request != _request) return;
      setState(() {
        isLoading = false;
        hasError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            Text(
              'Episodes',
              style: TextStyle(
                fontSize: Responsive.sectionTitleSize(context),
                fontWeight: FontWeight.bold,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButton<int>(
                value: selectedSeason,
                dropdownColor: theme.colorScheme.secondary,
                borderRadius: BorderRadius.circular(8),
                icon: Icon(Icons.arrow_drop_down,
                    color: theme.colorScheme.onSecondary),
                underline: const SizedBox(),
                style: TextStyle(
                    fontSize: 16,
                    color: theme.colorScheme.onSecondary,
                    fontWeight: FontWeight.bold),
                items: List.generate(
                  _seasonCount,
                  (index) => DropdownMenuItem(
                    value: index + 1,
                    child: Text('Season ${index + 1}'),
                  ),
                ),
                onChanged: (value) {
                  if (value != null && value != selectedSeason) {
                    setState(() => selectedSeason = value);
                    _loadEpisodes();
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.medium),
          switchInCurve: Motion.enter,
          switchOutCurve: Motion.exit,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, if (current != null) current],
          ),
          child: KeyedSubtree(
            key: ValueKey(isLoading
                ? 'loading'
                : hasError
                    ? 'error'
                    : 'season-$selectedSeason'),
            child: _buildBody(),
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (isLoading) return _buildSkeleton();
    if (hasError) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded, color: Colors.white54),
            const SizedBox(width: 12),
            const Expanded(
              child: Text("Couldn't load episodes",
                  style: TextStyle(color: Colors.white70)),
            ),
            TextButton.icon(
              onPressed: _loadEpisodes,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    final list = episodes ?? const <Episode>[];
    if (list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('No episodes available for this season',
            style: TextStyle(color: Colors.white70)),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1100 ? 2 : 1;
        const gap = 24.0;
        final itemWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        return AnimationLimiter(
          child: Wrap(
            spacing: gap,
            runSpacing: 8,
            children: [
              for (var i = 0; i < list.length; i++)
                SizedBox(
                  width: itemWidth,
                  child: StaggeredEntrance(
                    index: i,
                    columnCount: columns,
                    child: _fitToWidth(
                      itemWidth,
                      EpisodesList(
                        episode: list[i],
                        data: widget.data,
                        airDate: airDate,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// [EpisodesList] sizes itself from the screen width; give it the width it
  /// actually has so it never overflows next to a rail or in a column.
  Widget _fitToWidth(double width, Widget child) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(size: Size(width, media.size.height)),
      child: child,
    );
  }

  Widget _buildSkeleton() {
    return Skeleton(
      child: Column(
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SkeletonBox(width: 160, height: 96, radius: 8),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        SkeletonBox(height: 18, radius: 4),
                        SizedBox(height: 8),
                        SkeletonBox(width: 120, height: 14, radius: 4),
                        SizedBox(height: 8),
                        SkeletonBox(width: 80, height: 14, radius: 4),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
