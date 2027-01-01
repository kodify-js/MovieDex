import 'package:cached_network_image/cached_network_image.dart'
    show CachedNetworkImage;
import 'package:flutter/material.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/services/m3u8_downloader_service.dart';
import 'package:moviedex/utils/format_utils.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/page_header.dart';

/// Downloads as a page of its own (opened from Profile, Details...).
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AmbientScaffold(
      body: Column(
        children: [
          PageHeader(
              title: 'Downloads', back: true, actions: [DownloadsMenu()]),
          Expanded(child: DownloadsView()),
        ],
      ),
    );
  }
}

/// Refresh / delete all menu.
class DownloadsMenu extends StatelessWidget {
  const DownloadsMenu({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: DownloadsManager.instance,
      builder: (context, _) {
        final hasItems = DownloadsManager.instance.getDownloads().isNotEmpty;
        return Glass(
          radius: 24,
          child: SizedBox.square(
            dimension: 48,
            child: PopupMenuButton<String>(
              tooltip: 'Download options',
              icon: const Icon(AppIcons.more, color: Colors.white),
              onSelected: (value) => _onMenu(context, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'refresh', child: Text('Refresh')),
                if (hasItems)
                  const PopupMenuItem(
                    value: 'delete_all',
                    child: Text('Delete all downloads'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _onMenu(BuildContext context, String value) async {
    switch (value) {
      case 'refresh':
        final removed = await DownloadsManager.instance.pruneMissingFiles();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(removed > 0
                  ? 'Removed $removed missing file(s) from the list'
                  : 'Downloads are up to date')));
        }
        break;
      case 'delete_all':
        final ok = await _confirm(context, 'Delete all downloads?',
            'All downloaded files will be permanently deleted.');
        if (ok) await DownloadsManager.instance.removeAllDownloads();
        break;
    }
  }
}

/// Lists running, paused and completed downloads.
class DownloadsView extends StatelessWidget {
  const DownloadsView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [DownloadsProvider.instance, DownloadsManager.instance]),
      builder: (context, _) {
        final jobs = DownloadsProvider.instance.downloads
          ..sort((a, b) => _rank(a).compareTo(_rank(b)));
        final grouped = DownloadsManager.instance.getGroupedDownloads();

        if (jobs.isEmpty && grouped.isEmpty) return const _EmptyState();

        final padding = Responsive.pagePadding(context);
        return RefreshIndicator(
          onRefresh: () => DownloadsManager.instance.pruneMissingFiles(),
          child: MaxWidthBox(
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (jobs.isNotEmpty) ...[
                  _header(context, 'In progress', padding),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: padding),
                    sliver: SliverList.separated(
                      itemCount: jobs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => _ActiveDownloadTile(
                        key: ValueKey(jobs[i].key),
                        progress: jobs[i],
                      ),
                    ),
                  ),
                ],
                if (grouped.isNotEmpty) ...[
                  _header(
                    context,
                    'Downloaded  •  ${FormatUtils.formatBytes(DownloadsManager.instance.totalDownloadedBytes)}',
                    padding,
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: padding),
                    sliver: SliverList.separated(
                      itemCount: grouped.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final items = grouped.values.elementAt(i);
                        return _CompletedGroupTile(
                          key: ValueKey(grouped.keys.elementAt(i)),
                          items: items,
                        );
                      },
                    ),
                  ),
                ],
                SliverToBoxAdapter(
                    child: SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 24)),
              ],
            ),
          ),
        );
      },
    );
  }

  static int _rank(DownloadProgress p) {
    if (p.isActive) return 0;
    if (p.isQueued) return 1;
    if (p.isPaused) return 2;
    return 3;
  }

  Widget _header(BuildContext context, String text, double padding) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.fromLTRB(padding, 16, padding, 8),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

Future<bool> _confirm(BuildContext context, String title, String body) async {
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const StatusView(
      icon: AppIcons.download,
      title: 'No downloads yet',
      message: 'Videos you download appear here and play without internet.',
    );
  }
}

class _Poster extends StatelessWidget {
  final String url;
  const _Poster(this.url);

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 56,
        height: 84,
        child: url.isEmpty
            ? Container(color: Colors.white10, child: const Icon(AppIcons.film))
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => Container(
                    color: Colors.white10, child: const Icon(AppIcons.film)),
                placeholder: (_, __) => Container(color: Colors.white10),
              ),
      ),
    );
  }
}

class _ActiveDownloadTile extends StatelessWidget {
  final DownloadProgress progress;
  const _ActiveDownloadTile({super.key, required this.progress});

  String get _statusText {
    switch (progress.status) {
      case DownloadStatus.queued:
        return 'Queued';
      case DownloadStatus.preparing:
        return 'Preparing…';
      case DownloadStatus.merging:
        return 'Finishing…';
      case DownloadStatus.paused:
        return 'Paused  •  ${FormatUtils.formatProgress(progress.progress)}';
      case DownloadStatus.error:
        return progress.error ?? 'Failed';
      default:
        return '${FormatUtils.formatProgress(progress.progress)}  •  '
            '${FormatUtils.formatDownloadSpeed(progress.speed)}  •  '
            '${FormatUtils.formatTimeLeft(progress.timeRemaining)}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloader = M3U8DownloaderService();
    final color = Theme.of(context).colorScheme.primary;
    final canResume = progress.isPaused || progress.isFailed;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _Poster(progress.poster),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(progress.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: progress.progress),
                    duration: const Duration(milliseconds: 400),
                    builder: (_, value, __) => ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress.status == DownloadStatus.preparing ||
                                progress.status == DownloadStatus.merging
                            ? null
                            : value,
                        minHeight: 6,
                        color: progress.isFailed ? Colors.redAccent : color,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _statusText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: progress.isFailed
                          ? Colors.redAccent
                          : Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (canResume)
              IconButton(
                tooltip: progress.isFailed ? 'Retry' : 'Resume',
                icon:
                    Icon(progress.isFailed ? AppIcons.refresh : AppIcons.play),
                onPressed: () => downloader.resumeDownload(progress.key),
              )
            else
              IconButton(
                tooltip: 'Pause',
                icon: const Icon(AppIcons.pause),
                onPressed: () => downloader.pauseDownload(progress.key),
              ),
            IconButton(
              tooltip: 'Cancel',
              icon: const Icon(AppIcons.close),
              onPressed: () async {
                final ok = await _confirm(context, 'Cancel download?',
                    'The partially downloaded data will be deleted.');
                if (ok) await downloader.cancelDownload(progress.key);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletedGroupTile extends StatelessWidget {
  final List<DownloadItem> items;
  const _CompletedGroupTile({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final first = items.first;
    final totalBytes = items.fold<int>(0, (sum, i) => sum + i.fileSize);

    if (!first.isEpisode && items.length == 1) {
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: _ItemRow(item: first, showPoster: true),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          leading: _Poster(first.poster),
          title: Text(first.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            '${items.length} episode${items.length == 1 ? '' : 's'}'
            '${totalBytes > 0 ? '  •  ${FormatUtils.formatBytes(totalBytes)}' : ''}',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
          ),
          children: items.map((i) => _ItemRow(item: i)).toList(),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final DownloadItem item;
  final bool showPoster;
  const _ItemRow({required this.item, this.showPoster = false});

  @override
  Widget build(BuildContext context) {
    final title =
        item.isEpisode ? '${item.title} ${item.episodeLabel}' : item.title;
    final details = [
      if (item.quality.isNotEmpty && item.quality != 'Auto')
        FormatUtils.formatQuality(item.quality),
      if (item.fileSize > 0) FormatUtils.formatBytes(item.fileSize),
    ].join('  •  ');

    return InkWell(
      onTap: () =>
          openDownloadedFile(context, path: item.filePath, title: title),
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: 12, vertical: showPoster ? 12 : 6),
        child: Row(
          children: [
            if (showPoster) ...[
              _Poster(item.poster),
              const SizedBox(width: 12),
            ] else
              const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.isEpisode ? item.episodeLabel : item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (details.isNotEmpty)
                    Text(details,
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.6))),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Play',
              icon: const Icon(AppIcons.playCircle),
              onPressed: () => openDownloadedFile(context,
                  path: item.filePath, title: title),
            ),
            PopupMenuButton<String>(
              tooltip: 'More options',
              icon: const Icon(AppIcons.more),
              onSelected: (value) async {
                if (value == 'open') {
                  await openWithSystemPlayer(context, item.filePath);
                } else if (value == 'delete') {
                  final ok = await _confirm(
                      context, 'Delete download?', '"$title" will be deleted.');
                  if (ok)
                    await DownloadsManager.instance.removeDownloadItem(item);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'open', child: Text('Open with…')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
