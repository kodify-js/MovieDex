import 'package:flutter/material.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/motion.dart';

class EpisodeListForPlayer extends StatelessWidget {
  final int season;
  final int? currentEpisode;
  final List<Episode> episodes;
  final bool autoplay;
  final ValueChanged<bool> onAutoplayChanged;
  final ValueChanged<Episode> onEpisodeSelected;
  final VoidCallback onClose;

  const EpisodeListForPlayer({
    super.key,
    required this.season,
    this.currentEpisode,
    required this.episodes,
    required this.autoplay,
    required this.onAutoplayChanged,
    required this.onEpisodeSelected,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final width = (MediaQuery.sizeOf(context).width * 0.85).clamp(0.0, 360.0);
    final thumbnailWidth = width * 0.38;

    return Align(
      alignment: Alignment.centerRight,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: Motion.of(context, Motion.medium),
        curve: Motion.enter,
        builder: (_, offset, child) => FractionalTranslation(
          translation: Offset(offset, 0),
          child: child,
        ),
        child: SizedBox(
          width: width,
          height: double.infinity,
          child: Material(
            color: scheme.surfaceContainerHigh,
            borderRadius:
                const BorderRadius.horizontal(left: Radius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              left: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Season $season episodes',
                            style: theme.textTheme.titleLarge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close episodes',
                          onPressed: onClose,
                          icon: const Icon(AppIcons.close),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Autoplay next episode'),
                    value: autoplay,
                    onChanged: onAutoplayChanged,
                  ),
                  Expanded(
                    child: episodes.isEmpty
                        ? const Center(child: Text('Episode list unavailable'))
                        // The rows paint their color on the nearest Material, so
                        // it has to scroll and clip with the list.
                        : Material(
                            type: MaterialType.transparency,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                              itemCount: episodes.length,
                              itemBuilder: (context, index) => _episodeRow(
                                context,
                                episodes[index],
                                thumbnailWidth,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _episodeRow(BuildContext context, Episode episode, double width) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = currentEpisode == episode.episode;
    final radius = BorderRadius.circular(10);
    return Semantics(
      selected: current,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Ink(
          decoration: BoxDecoration(
            color: current ? scheme.primary.withValues(alpha: 0.16) : null,
            borderRadius: radius,
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: () => onEpisodeSelected(episode),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      CachedPoster(
                        imageUrl: episode.image,
                        width: width,
                        height: width * 9 / 16,
                        borderRadius: BorderRadius.circular(8),
                        showPlaceholder: false,
                      ),
                      if (current)
                        const Icon(AppIcons.playCircleFill,
                            color: Colors.white),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          current
                              ? 'Episode ${episode.episode} · Playing'
                              : 'Episode ${episode.episode}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: current
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          episode.name,
                          style: theme.textTheme.bodyMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
