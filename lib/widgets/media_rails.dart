import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:moviedex/services/media_platform.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/media_actions.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/poster_card.dart';
import 'package:moviedex/widgets/saved_title_options.dart';

/// Section title with optional trailing actions.
class RailTitle extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  const RailTitle(this.title, {super.key, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final pad = Responsive.pagePadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          pad, actions.isEmpty ? 22 : 12, actions.isEmpty ? pad : pad - 12, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: Responsive.sectionTitleSize(context),
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Horizontal rail of saved titles (history, My List). Hidden when empty.
class SavedRail extends StatelessWidget {
  final String title;
  final List<ListItem> items;
  final String heroScope;

  /// Small text under each poster, e.g. the episode to continue with.
  final String Function(ListItem item)? caption;
  final ValueChanged<ListItem>? onOpen;

  /// The list the titles can be removed from.
  final SavedTitles? list;

  const SavedRail({
    super.key,
    this.caption,
    this.onOpen,
    this.list,
    required this.title,
    required this.items,
    required this.heroScope,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final list = this.list;
    final pageContext = context;
    final width = Responsive.posterWidth(context);
    final pad = Responsive.pagePadding(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RailTitle(title),
        SizedBox(
          height: width * 1.5 +
              20 +
              (caption == null
                  ? 0
                  : 8 + MediaQuery.textScalerOf(context).scale(38)),
          child: ScrollConfiguration(
            behavior: const DragScrollBehavior(),
            child: AnimationLimiter(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad, vertical: 10),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final tag =
                      '$heroScope-${item.type}-${item.contentId}-$index';
                  final poster = AspectRatio(
                    aspectRatio: 2 / 3,
                    child: PosterCard(
                      imageUrl: item.poster,
                      width: width,
                      heroTag: tag,
                      semanticLabel: item.title,
                      watchProgress: item.watchedFraction,
                      onMore: list == null
                          ? null
                          : () =>
                              showSavedTitleOptions(pageContext, list, item),
                      onTap: () {
                        final open = onOpen;
                        if (open != null) {
                          open(item);
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Infopage(
                              id: item.contentId,
                              type: item.type,
                              title: item.title,
                              posterUrl: item.poster,
                              heroTag: tag,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                  return StaggeredEntrance(
                    index: index,
                    horizontal: true,
                    child: SizedBox(
                      width: width,
                      child: caption == null
                          ? poster
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                poster,
                                const SizedBox(height: 8),
                                CardCaption(
                                    title: item.title, detail: caption!(item)),
                              ],
                            ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Title and one line of detail under a card.
class CardCaption extends StatelessWidget {
  final String title;
  final String detail;
  const CardCaption({super.key, required this.title, required this.detail});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w500),
        ),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
              height: 1.3),
        ),
      ],
    );
  }
}

/// Card for a local file or stream link: a frame of the video with its length
/// and how far you got.
class MediaCard extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  const MediaCard(
      {super.key, required this.item, required this.onTap, this.onRemove});

  static String _length(Duration d) {
    final m = d.inMinutes.remainder(60), s = d.inSeconds.remainder(60);
    final ss = s.toString().padLeft(2, '0');
    return d.inHours > 0
        ? '${d.inHours}:${m.toString().padLeft(2, '0')}:$ss'
        : '$m:$ss';
  }

  /// Height of a card of [width].
  static double heightFor(BuildContext context, double width) =>
      width * 9 / 16 + 8 + MediaQuery.textScalerOf(context).scale(38);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = MediaLibrary.progress(item);
    return Pressable(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Artwork(item: item),
                  if (item.duration case final duration?)
                    Positioned(
                      right: 6,
                      bottom: progress == null ? 6 : 9,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xB3000000),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2),
                          child: Text(
                            _length(duration),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                    ),
                  if (progress != null)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        backgroundColor: const Color(0x66FFFFFF),
                      ),
                    ),
                  Material(
                    type: MaterialType.transparency,
                    child: Semantics(
                      button: true,
                      label: 'Play ${item.title}',
                      child: InkWell(onTap: onTap),
                    ),
                  ),
                  if (onRemove != null)
                    Align(
                      alignment: Alignment.topRight,
                      child: IconButton(
                        tooltip: 'Remove from recent',
                        onPressed: onRemove,
                        icon: const DecoratedBox(
                          decoration: BoxDecoration(
                              color: Color(0x99000000), shape: BoxShape.circle),
                          child: Padding(
                            padding: EdgeInsets.all(5),
                            child: Icon(AppIcons.close,
                                size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          DefaultTextStyle.merge(
            style: TextStyle(color: scheme.onSurface),
            child: CardCaption(
              title: item.title,
              detail: item.isNetwork
                  ? Uri.tryParse(item.uri)?.host ?? 'Link'
                  : 'On this device',
            ),
          ),
        ],
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  final MediaItem item;
  const _Artwork({required this.item});

  @override
  Widget build(BuildContext context) {
    if (item.poster case final poster?) {
      return CachedPoster(imageUrl: poster, decodeWidth: 260);
    }
    final blank = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Icon(item.isNetwork ? AppIcons.link : AppIcons.film,
          size: 26, color: Colors.white38),
    );
    return FutureBuilder<File?>(
      future: MediaPlatform.thumbnail(item),
      builder: (context, snapshot) => snapshot.data == null
          ? blank
          : Image.file(
              snapshot.data!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => blank,
            ),
    );
  }
}

/// Your own videos: recent files and links, and ways to open more.
class YourVideosRail extends StatelessWidget {
  const YourVideosRail({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = Responsive.pagePadding(context);
    final width =
        Responsive.value(context, compact: 186.0, medium: 220.0, large: 250.0);
    return ListenableBuilder(
      listenable: MediaLibrary.instance,
      builder: (context, _) {
        final items = MediaLibrary.instance.recent;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RailTitle(
              'Your videos',
              actions: items.isEmpty
                  ? const []
                  : [
                      IconButton(
                        tooltip: 'Remove all',
                        onPressed: () => MediaActions.removeAll(context),
                        icon: const Icon(AppIcons.delete, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Open link',
                        onPressed: () => MediaActions.openLink(context),
                        icon: const Icon(AppIcons.link, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Open files',
                        onPressed: () => MediaActions.openFiles(context),
                        icon: const Icon(AppIcons.add, size: 22),
                      ),
                    ],
            ),
            if (items.isEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 4, pad, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Play a file from this device or a stream link.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    const MediaActions(),
                  ],
                ),
              )
            else
              SizedBox(
                height: MediaCard.heightFor(context, width) + 12,
                child: ScrollConfiguration(
                  behavior: const DragScrollBehavior(),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.fromLTRB(pad, 6, pad, 6),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, i) => SizedBox(
                      width: width,
                      child: MediaCard(
                        item: items[i],
                        onTap: () => openMedia(context, [items[i]]),
                        onRemove: () => MediaLibrary.instance.forget(items[i]),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
