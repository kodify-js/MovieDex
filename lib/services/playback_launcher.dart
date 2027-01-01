// MovieDex - Playback launcher
//
// Single entry point for starting playback. Picks the native player or the
// web (embed) player according to Settings › Playback › Player.
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/pages/embed_player_page.dart';
import 'package:moviedex/pages/watch_page.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/widgets/player_route.dart';

class PlaybackLauncher {
  PlaybackLauncher._();

  /// Starts playback of [data] (and [season]/[episode] for TV). Completes when
  /// the player is closed.
  static Future<void> play(
    BuildContext context, {
    required Contentclass data,
    int? season,
    int? episode,
    String? airDate,
    ContentStore? storage,
    String? title,
    bool resumeFromProgress = false,
  }) async {
    var mode = resumeFromProgress
        ? PlayerMode.native
        : SettingsService.instance.playerMode;
    if (mode == PlayerMode.ask) {
      final chosen = await _askPlayer(context);
      if (chosen == null || !context.mounted) return;
      mode = chosen;
    }

    if (mode == PlayerMode.embed) {
      await openEmbed(context,
          data: data, season: season, episode: episode, airDate: airDate);
      return;
    }

    await Navigator.of(context).push(PlayerRoute(
      builder: (_) => WatchPage(
        data: data,
        episodeNumber: episode,
        seasonNumber: season,
        airDate: airDate,
        title: title ?? data.title,
        storage: storage,
        resumeFromProgress: resumeFromProgress,
      ),
    ));
  }

  /// Opens the web player in-app, or the external browser when the platform
  /// has no in-app WebView.
  static Future<void> openEmbed(
    BuildContext context, {
    required Contentclass data,
    int? season,
    int? episode,
    String? serverId,
    String? airDate,
  }) async {
    if (!EmbedPlayerPage.isSupported) {
      final url = EmbedPlayerPage.buildUrl(data,
          season: season,
          episode: episode,
          accent: Theme.of(context).colorScheme.primary);
      final ok = await EmbedPlayerPage.openExternally(url);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the web player')),
        );
      }
      return;
    }
    await Navigator.of(context).push(PlayerRoute(
      builder: (_) => EmbedPlayerPage(
        data: data,
        season: season,
        episode: episode,
        serverId: serverId,
        airDate: airDate,
      ),
    ));
  }

  static Future<PlayerMode?> _askPlayer(BuildContext context) {
    return showModalBottomSheet<PlayerMode>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        var remember = false;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> choose(PlayerMode mode) async {
              if (remember) {
                await SettingsService.instance.setPlayerMode(mode);
              }
              if (sheetContext.mounted) Navigator.of(sheetContext).pop(mode);
            }

            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text('Play with',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                  ListTile(
                    leading: const Icon(Icons.play_circle_outline),
                    title: const Text('Native player'),
                    subtitle: const Text(
                        'Best quality, subtitles and downloads. May not find a stream.'),
                    onTap: () => choose(PlayerMode.native),
                  ),
                  ListTile(
                    leading: const Icon(Icons.public),
                    title: const Text('Web player'),
                    subtitle: Text(EmbedPlayerPage.isSupported
                        ? 'Plays through an embed server. Works for more titles.'
                        : 'Opens in your browser on this platform.'),
                    onTap: () => choose(PlayerMode.embed),
                  ),
                  CheckboxListTile(
                    value: remember,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Remember my choice'),
                    subtitle: const Text('Change it later in Settings'),
                    onChanged: (v) =>
                        setSheetState(() => remember = v ?? false),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
