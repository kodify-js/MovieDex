import 'package:flutter/material.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/components/download_button_widget.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/services/m3u8_downloader_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/auth_layout.dart';
import 'package:moviedex/widgets/glass.dart';

/// Download action for the title details page, with an inline desktop layout.
class DownloadIconWidget extends StatelessWidget {
  final int contentId;
  final Contentclass data;
  final Future<void> Function(Contentclass) onDownload;
  final bool inline;
  final bool isLoadingStream;

  const DownloadIconWidget({
    super.key,
    required this.contentId,
    required this.data,
    required this.onDownload,
    this.inline = false,
    this.isLoadingStream = false,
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
        final VoidCallback? onPressed;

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
            width: inline ? 22 : 32,
            height: inline ? 22 : 32,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: progress.progress),
                    duration: const Duration(milliseconds: 400),
                    builder: (_, v, __) => CircularProgressIndicator(
                      value: progress.isActive && progress.progress == 0
                          ? null
                          : v,
                      strokeWidth: inline ? 2 : 2.5,
                      color:
                          progress.isFailed ? Colors.redAccent : Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
                Icon(
                  paused ? AppIcons.play : AppIcons.pause,
                  size: inline ? 12 : 18,
                  color: Colors.white,
                ),
              ],
            ),
          );
          onPressed = () => _showActions(context, progress);
        } else if (!_isTv && DownloadsManager.instance.hasDownload(contentId)) {
          label = inline ? 'Play download' : 'Downloaded';
          icon = Icon(
            inline ? AppIcons.playCircle : AppIcons.checkCircle,
            color: Theme.of(context).colorScheme.primary,
            size: inline ? 20 : 28,
          );
          onPressed = () {
            final item = DownloadsManager.instance.getDownload(contentId);
            if (item != null) {
              openDownloadedFile(context,
                  path: item.filePath, title: data.title);
            }
          };
        } else {
          label = inline && _isTv ? 'Download episodes' : 'Download';
          icon = isLoadingStream
              ? const ButtonSpinner(color: Colors.white)
              : Icon(AppIcons.download,
                  color: Colors.white, size: inline ? 20 : 28);
          onPressed = isLoadingStream ? null : () => onDownload(data);
        }

        if (inline) {
          return GlassButton(
            leading: icon,
            label: label,
            onPressed: onPressed,
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: IconButton(
                key: ValueKey(label),
                onPressed: onPressed,
                icon: icon,
                tooltip: label,
              ),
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
