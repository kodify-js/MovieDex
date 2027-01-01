import 'package:flutter/material.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/components/download_button_widget.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/services/m3u8_downloader_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/glass.dart';

/// Compact download action used on the phone info page layout.
class DownloadIconWidget extends StatelessWidget {
  final int contentId;
  final Contentclass data;
  final Future<void> Function(Contentclass) onDownload;

  const DownloadIconWidget({
    super.key,
    required this.contentId,
    required this.data,
    required this.onDownload,
  });

  bool get _isTv => data.type == ContentType.tv.value;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [DownloadsProvider.instance, DownloadsManager.instance]),
      builder: (context, _) {
        final progress =
            DownloadsProvider.instance.getDownloadProgress(contentId);
        final Widget icon;
        final String label;

        if (progress != null) {
          final paused = progress.isPaused || progress.isFailed;
          label = progress.isFailed
              ? 'Failed'
              : progress.isQueued
                  ? 'Queued'
                  : paused
                      ? 'Paused'
                      : 'Downloading';
          icon = SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: progress.progress),
                    duration: const Duration(milliseconds: 400),
                    builder: (_, v, __) => CircularProgressIndicator(
                      value: progress.isActive && progress.progress == 0
                          ? null
                          : v,
                      strokeWidth: 2.5,
                      color:
                          progress.isFailed ? Colors.redAccent : Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _showActions(context, progress),
                  icon: Icon(
                    paused ? AppIcons.play : AppIcons.pause,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          );
        } else if (!_isTv && DownloadsManager.instance.hasDownload(contentId)) {
          label = 'Downloaded';
          icon = IconButton(
            onPressed: () {
              final item = DownloadsManager.instance.getDownload(contentId);
              if (item != null) {
                openDownloadedFile(context,
                    path: item.filePath, title: data.title);
              }
            },
            icon: const Icon(AppIcons.checkCircle),
            color: Theme.of(context).colorScheme.primary,
            iconSize: 28,
          );
        } else {
          label = 'Download';
          icon = IconButton(
            onPressed: () => onDownload(data),
            icon: const Icon(AppIcons.download),
            color: Colors.white,
            iconSize: 28,
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: KeyedSubtree(key: ValueKey(label), child: icon),
            ),
            Text(label, style: const TextStyle(color: Colors.white)),
          ],
        );
      },
    );
  }

  void _showActions(BuildContext context, DownloadProgress progress) {
    final downloader = M3U8DownloaderService();
    final paused = progress.isPaused || progress.isFailed;
    showGlassSheet<void>(
      context,
      builder: (ctx) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(progress.displayTitle,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: progress.error != null ? Text(progress.error!) : null,
            ),
            ListTile(
              leading: Icon(paused ? AppIcons.play : AppIcons.pause),
              title: Text(
                  paused ? (progress.isFailed ? 'Retry' : 'Resume') : 'Pause'),
              onTap: () {
                Navigator.pop(ctx);
                paused
                    ? downloader.resumeDownload(progress.key)
                    : downloader.pauseDownload(progress.key);
              },
            ),
            ListTile(
              leading: const Icon(AppIcons.close, color: Colors.redAccent),
              title: const Text('Cancel download'),
              onTap: () {
                Navigator.pop(ctx);
                confirmCancelDownload(context, progress.key);
              },
            ),
            if (_isTv)
              ListTile(
                leading: const Icon(AppIcons.add),
                title: const Text('Download more episodes'),
                onTap: () {
                  Navigator.pop(ctx);
                  onDownload(data);
                },
              ),
          ],
        ),
      ),
    );
  }
}
