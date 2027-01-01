import 'package:flutter/material.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/downloads_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/format_utils.dart';

/// Compact downloads summary card (used on the profile page).
class DownloadsList extends StatelessWidget {
  const DownloadsList({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [DownloadsProvider.instance, DownloadsManager.instance]),
      builder: (context, _) {
        final completed = DownloadsManager.instance.getDownloads();
        final jobs = DownloadsProvider.instance.downloads;
        final active = jobs.where((j) => j.isActive || j.isQueued).length;
        final paused = jobs.length - active;
        final subtitle = [
          '${completed.length} downloaded',
          if (completed.isNotEmpty)
            FormatUtils.formatBytes(
                DownloadsManager.instance.totalDownloadedBytes),
          if (active > 0) '$active in progress',
          if (paused > 0) '$paused paused',
        ].join('  •  ');

        return Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            leading: CircleAvatar(
              backgroundColor:
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
              child: Icon(AppIcons.downloadFill,
                  color: Theme.of(context).colorScheme.primary),
            ),
            title: const Text('Downloads',
                style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(subtitle),
            trailing: const Icon(AppIcons.chevronRight, size: 18),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DownloadsPage()),
            ),
          ),
        );
      },
    );
  }
}
