import 'package:flutter/material.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/services/playback_launcher.dart';

class EpisodesList extends StatefulWidget {
  final Episode episode;
  final Contentclass data;
  final String? airDate;
  const EpisodesList(
      {super.key, required this.episode, required this.data, this.airDate});

  @override
  State<EpisodesList> createState() => _EpisodesListState();
}

class _EpisodesListState extends State<EpisodesList> {
  ContentStore? storage;

  @override
  void initState() {
    super.initState();
    ContentStore.open(
            id: widget.data.id,
            type: widget.data.type,
            legacyTitle: widget.data.title)
        .then((value) {
      if (mounted) storage = value;
    });
  }

  void _play() {
    final episode = widget.episode;
    hivePut(storage: storage, key: "episode", value: 'E${episode.episode}');
    hivePut(storage: storage, key: "season", value: 'S${episode.season}');
    PlaybackLauncher.play(
      context,
      data: widget.data,
      season: episode.season,
      episode: episode.episode,
      airDate: widget.airDate,
      title: episode.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final episode = widget.episode;
    return Pressable(
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _play,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final thumbWidth =
                    (constraints.maxWidth * 0.36).clamp(112.0, 210.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SizedBox(
                            width: thumbWidth,
                            height: thumbWidth * 9 / 16,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedPoster(
                                    imageUrl: episode.image,
                                    decodeWidth: thumbWidth),
                                const ColoredBox(color: Color(0x40000000)),
                                const Icon(AppIcons.playCircleFill,
                                    size: 36, color: Colors.white),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${episode.episode}. ${episode.name}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  'Season ${episode.season}',
                                  if (episode.airDate.isNotEmpty)
                                    episode.airDate,
                                ].join(', '),
                                style: TextStyle(
                                    fontSize: 13,
                                    color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (episode.description.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
                        child: Text(
                          episode.description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              height: 1.35,
                              color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
