// MovieDex - Settings › Privacy › My List, Continue watching, Watch history
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/page_header.dart';

/// The saved lists that can be edited from Settings.
enum SavedTitles {
  myList('My List', AppIcons.bookmark, 'No items in your list yet'),
  continueWatching(
      'Continue watching', AppIcons.playCircle, 'Nothing to continue'),
  history('Watch history', AppIcons.history, 'Nothing watched yet');

  final String title;
  final IconData icon;
  final String emptyText;
  const SavedTitles(this.title, this.icon, this.emptyText);

  List<ListItem> load() => switch (this) {
        myList => ListService.instance.getList(),
        continueWatching => WatchHistoryService.instance.getContinueWatching(),
        history => WatchHistoryService.instance.getWatchHistory(),
      };

  Future<void> remove(ListItem item) => switch (this) {
        myList => ListService.instance.removeFromList(item.contentId),
        continueWatching =>
          WatchHistoryService.instance.removeFromContinueWatching([item]),
        history =>
          WatchHistoryService.instance.removeFromHistory(item.contentId),
      };

  Future<void> clear() => switch (this) {
        myList => ListService.instance.clearList(),
        continueWatching => WatchHistoryService.instance
            .removeFromContinueWatching(
                WatchHistoryService.instance.getContinueWatching()),
        history => WatchHistoryService.instance.clearAllHistory(),
      };

  Listenable get changes => Listenable.merge([
        if (this == myList)
          HiveHelper.boxIfOpen<ListItem>(ListService.boxName)?.listenable()
        else
          HiveHelper.boxIfOpen<ListItem>('watch_history')?.listenable(),
        if (this == continueWatching) ...[
          HiveHelper.boxIfOpen<ListItem>(WatchHistoryService.continueBoxName)
              ?.listenable(),
          HiveHelper.settings
              ?.listenable(keys: [WatchHistoryService.removedKey]),
        ],
      ]);
}

/// Removes single titles from one of the saved lists, or all of them.
class ManageTitlesPage extends StatefulWidget {
  final SavedTitles list;
  const ManageTitlesPage({super.key, required this.list});

  @override
  State<ManageTitlesPage> createState() => _ManageTitlesPageState();
}

class _ManageTitlesPageState extends State<ManageTitlesPage> {
  late final Listenable _changes = widget.list.changes;

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      // The title disappears at once; only the cloud copy may take longer.
      final pending = action();
      showSettingsSnack(context, done);
      await pending;
    } catch (e) {
      if (mounted) {
        showSettingsSnack(context, 'Could not remove: $e', error: true);
      }
    }
  }

  Future<void> _clear() async {
    final name = widget.list.title;
    final confirmed = await showSettingsConfirmDialog(
      context,
      title: 'Clear $name?',
      message: 'This removes every title from $name. '
          'This action cannot be undone.',
      confirmLabel: 'Clear all',
      destructive: true,
    );
    if (confirmed && mounted) await _run(widget.list.clear, '$name cleared');
  }

  static String _detail(ListItem item) {
    if (item.type != 'tv') return 'Movie';
    return item.season == null || item.episode == null
        ? 'TV show'
        : 'TV show · S${item.season} E${item.episode}';
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    return AmbientScaffold(
      body: ListenableBuilder(
        listenable: _changes,
        builder: (context, _) {
          final items = list.load();
          return Column(
            children: [
              PageHeader(
                title: list.title,
                back: true,
                actions: [
                  if (items.isNotEmpty)
                    TextButton(
                      onPressed: _clear,
                      child: const Text('Clear all'),
                    ),
                ],
              ),
              Expanded(
                child: items.isEmpty
                    ? StatusView(icon: list.icon, title: list.emptyText)
                    : MaxWidthBox(
                        child: ListView.builder(
                          padding: EdgeInsets.only(
                              bottom:
                                  MediaQuery.paddingOf(context).bottom + 24),
                          itemCount: items.length,
                          itemBuilder: (context, index) =>
                              _buildItem(items[index]),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildItem(ListItem item) {
    return ListTile(
      key: ValueKey('${item.type}-${item.contentId}'),
      contentPadding: EdgeInsets.symmetric(
          horizontal: Responsive.pagePadding(context), vertical: 4),
      leading: CachedPoster(
        imageUrl: item.poster,
        width: 40,
        height: 60,
        decodeWidth: 40,
        borderRadius: BorderRadius.circular(6),
      ),
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(_detail(item)),
      trailing: IconButton(
        tooltip: 'Remove ${item.title}',
        icon: const Icon(AppIcons.delete, size: 20),
        onPressed: () =>
            _run(() => widget.list.remove(item), 'Removed ${item.title}'),
      ),
    );
  }
}
