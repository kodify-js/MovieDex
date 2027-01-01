import 'package:flutter/material.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/widgets/poster_grid_page.dart';

class WatchHistoryPage extends StatelessWidget {
  const WatchHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PosterGridPage(
      title: 'Watch History',
      heroScope: 'history',
      emptyIcon: Icons.history_rounded,
      emptyText: 'Nothing watched yet',
      // Copy before sorting so the service's list isn't mutated.
      loadItems: () => [...WatchHistoryService.instance.getWatchHistory()]
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt)),
    );
  }
}
