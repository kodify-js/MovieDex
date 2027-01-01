import 'package:flutter/material.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/services/m3u8_downloader_service.dart';
import 'package:moviedex/utils/format_utils.dart';
import 'package:moviedex/utils/utils.dart';

/// Large download button used on the desktop/tablet info page layout.
class DownloadButtonWidget extends StatelessWidget {
  final Contentclass data;
  final Future<void> Function() onDownloadStarted;
  final bool isLoadingStream;

  const DownloadButtonWidget({
    super.key,
    required this.data,
    required this.onDownloadStarted,
    required this.isLoadingStream,
  });

  bool get _isTv => data.type == ContentType.tv.value;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [DownloadsProvider.instance, DownloadsManager.instance]),
      builder: (context, _) {
        final progress = DownloadsProvider.instance.getDownloadProgress(data.id);
        final Widget child;
        if (progress != null) {
          child = _ProgressButton(progress: progress);
        } else if (!_isTv && DownloadsManager.instance.hasDownload(data.id)) {
          child = _filled(
            context,
            key: const ValueKey('downloaded'),
            icon: Icons.play_circle_outline,
            label: 'Play download',
            color: Theme.of(context).colorScheme.primary,
            onPressed: () {
              final item = DownloadsManager.instance.getDownload(data.id);
              if (item != null) {
                openDownloadedFile(context,
                    path: item.filePath, title: data.title);
              }
            },
          );
        } else {
          child = _filled(
            context,
            key: const ValueKey('initial'),
            icon: Icons.download,
            label: _isTv ? 'Download episodes' : 'Download',
            loading: isLoadingStream,
            onPressed: isLoadingStream ? null : () => onDownloadStarted(),
          );
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: child,
        );
      },
    );
  }

  Widget _filled(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    VoidCallback? onPressed,
    Color? color,
    bool loading = false,
  }) {
    return SizedBox(
      key: key,
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: color ?? Colors.grey[800],
          disabledBackgroundColor: Colors.grey[850],
          padding: const EdgeInsets.symmetric(vertical: 12),
          minimumSize: const Size(0, 48),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            else
              Icon(icon, color: Colors.white),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressButton extends StatelessWidget {
  final DownloadProgress progress;
  const _ProgressButton({required this.progress});

  @override
  Widget build(BuildContext context) {
    final downloader = M3U8DownloaderService();
    final paused = progress.isPaused || progress.isFailed;
    final title = progress.isFailed
        ? 'Download failed'
        : progress.isQueued
            ? 'Queued'
            : paused
                ? 'Paused ${FormatUtils.formatProgress(progress.progress)}'
                : progress.status == DownloadStatus.merging
                    ? 'Finishing…'
                    : 'Downloading ${FormatUtils.formatProgress(progress.progress)}';

    return Container(
      key: const ValueKey('progress'),
      height: 64,
      decoration: BoxDecoration(
        color: Colors.grey[800],
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress.progress),
              duration: const Duration(milliseconds: 400),
              builder: (_, value, __) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value.clamp(0.0, 1.0),
                child: ColoredBox(
                  color: (progress.isFailed
                          ? Colors.redAccent
                          : Theme.of(context).colorScheme.primary)
                      .withValues(alpha: 0.3),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        progress.isEpisode
                            ? '$title • ${progress.displayTitle.replaceFirst(progress.title, '').trim()}'
                            : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold),
                      ),
                      if (progress.isActive &&
                          progress.status == DownloadStatus.downloading)
                        Text(
                          '${FormatUtils.formatDownloadSpeed(progress.speed)} • '
                          '${FormatUtils.formatTimeLeft(progress.timeRemaining)}',
                          style:
                              TextStyle(color: Colors.grey[300], fontSize: 12),
                        )
                      else if (progress.isFailed && progress.error != null)
                        Text(
                          progress.error!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: Colors.grey[300], fontSize: 12),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: paused ? 'Resume' : 'Pause',
                  icon: Icon(paused ? Icons.play_arrow : Icons.pause,
                      color: Colors.white),
                  onPressed: () => paused
                      ? downloader.resumeDownload(progress.key)
                      : downloader.pauseDownload(progress.key),
                ),
                IconButton(
                  tooltip: 'Cancel',
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => _confirmCancel(context, progress.key),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _confirmCancel(BuildContext context, String key) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Cancel download?'),
      content: const Text('The partially downloaded data will be deleted.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Yes', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
  if (ok == true) await M3U8DownloaderService().cancelDownload(key);
}

/// Exposed for [DownloadIconWidget].
Future<void> confirmCancelDownload(BuildContext context, String key) =>
    _confirmCancel(context, key);
