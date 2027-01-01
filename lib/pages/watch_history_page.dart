import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/poster_grid_page.dart';

class WatchHistoryPage extends StatelessWidget {
  const WatchHistoryPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const PosterGridPage(title: 'Watch history', child: WatchHistoryView());
}

class WatchHistoryView extends StatelessWidget {
  const WatchHistoryView({super.key});

  @override
  Widget build(BuildContext context) {
    return PosterGridView(
      heroScope: 'history',
      list: SavedTitles.history,
      emptyIcon: AppIcons.history,
      emptyText: 'Nothing watched yet',
      listenable: HiveHelper.boxIfOpen<ListItem>('watch_history')?.listenable(),
      loadItems: () => WatchHistoryService.instance.getWatchHistory(),
    );
  }
}
