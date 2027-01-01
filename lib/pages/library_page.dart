import 'package:flutter/material.dart';
import 'package:moviedex/pages/downloads_page.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/pages/my_list_page.dart';
import 'package:moviedex/pages/watch_history_page.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/media_actions.dart';
import 'package:moviedex/widgets/media_rails.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/page_header.dart';

/// Everything that is yours: opened files and links, downloads, My List and
/// watch history.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  int _section = 0;

  static const _views = [
    _FilesView(),
    DownloadsView(),
    MyListView(),
    WatchHistoryView(),
  ];

  @override
  Widget build(BuildContext context) {
    final pad = Responsive.pagePadding(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Library',
          actions: [
            if (_section == 0) ...[
              ListenableBuilder(
                listenable: MediaLibrary.instance,
                builder: (context, _) => MediaLibrary.instance.recent.isEmpty
                    ? const SizedBox.shrink()
                    : GlassIconButton(
                        icon: AppIcons.delete,
                        tooltip: 'Remove all',
                        onPressed: () => MediaActions.removeAll(context),
                      ),
              ),
              GlassIconButton(
                icon: AppIcons.link,
                tooltip: 'Open link',
                onPressed: () => MediaActions.openLink(context),
              ),
              GlassIconButton(
                icon: AppIcons.add,
                tooltip: 'Open files',
                onPressed: () => MediaActions.openFiles(context),
              ),
            ] else if (_section == 1)
              const DownloadsMenu(),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
          child: GlassSegments(
            labels: const ['Files', 'Downloads', 'My List', 'History'],
            index: _section,
            onChanged: (i) => setState(() => _section = i),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.medium),
              switchInCurve: Motion.enter,
              switchOutCurve: Motion.exit,
              child: KeyedSubtree(
                  key: ValueKey(_section), child: _views[_section]),
            ),
          ),
        ),
      ],
    );
  }
}

class _FilesView extends StatelessWidget {
  const _FilesView();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MediaLibrary.instance,
      builder: (context, _) {
        final items = MediaLibrary.instance.recent;
        if (items.isEmpty) {
          return const StatusView(
            icon: AppIcons.folderOpen,
            title: 'Play your own videos',
            message: 'Open files from this device or paste a stream link. '
                'They show up here for next time.',
            action: MediaActions(),
          );
        }
        final pad = Responsive.pagePadding(context);
        final width = MediaQuery.sizeOf(context).width - pad * 2;
        final columns = ((width + 14) / 254).ceil();
        final cardWidth = (width - 14 * (columns - 1)) / columns;
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(
              pad, 4, pad, MediaQuery.paddingOf(context).bottom + 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: MediaCard.heightFor(context, cardWidth) + 1,
            mainAxisSpacing: 18,
            crossAxisSpacing: 14,
          ),
          itemCount: items.length,
          itemBuilder: (context, i) => MediaCard(
            item: items[i],
            onTap: () => openMedia(context, items, index: i),
            onRemove: () => MediaLibrary.instance.forget(items[i]),
          ),
        );
      },
    );
  }
}
