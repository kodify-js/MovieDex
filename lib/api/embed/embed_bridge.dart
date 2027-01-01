// MovieDex - Bridge between the app and the embed players
//
// The players report playback with window.postMessage. They run as the top
// page of our WebView, so they post to themselves: a small script forwards
// those messages to Dart, and hands the player the resume point.
//
// Part of MovieDex - MIT Licensed

import 'dart:convert';

import 'package:moviedex/api/embed/embed_servers.dart';

enum EmbedEventKind {
  /// Position update.
  progress,
  paused,
  ended,

  /// The viewer (or auto next) moved to another episode inside the player.
  episode,

  /// The player has no working source for this title.
  failed,
}

/// One playback message from an embed player.
class EmbedEvent {
  final EmbedEventKind kind;

  /// Number of the page load that sent it, see [EmbedBridge.script].
  final int load;
  final int? tmdbId;
  final int? season;
  final int? episode;
  final Duration? position;
  final Duration? duration;

  /// Whether [season] and [episode] can be trusted to be what plays now.
  final bool tracksEpisode;

  const EmbedEvent({
    required this.kind,
    required this.load,
    this.tmdbId,
    this.season,
    this.episode,
    this.position,
    this.duration,
    this.tracksEpisode = false,
  });

  /// Reads a message sent by [EmbedBridge.script]; null for anything else.
  static EmbedEvent? parse(String raw) {
    try {
      final envelope = jsonDecode(raw);
      if (envelope is! Map) return null;
      final load = _int(envelope['load']);
      final message = envelope['message'];
      if (load == null || message is! Map) return null;
      final type = message['type'];
      if (type == 'PLAYER_EVENT') {
        final data = message['data'];
        return data is Map ? _playerEvent(load, data) : null;
      }
      return type is String ? _vidRift(load, type, message) : null;
    } catch (_) {
      return null;
    }
  }

  /// VidZee and Vidy.
  static EmbedEvent? _playerEvent(int load, Map data) {
    final name = data['event'];
    final kind = switch (name) {
      'play' || 'timeupdate' || 'seeked' => EmbedEventKind.progress,
      'pause' => EmbedEventKind.paused,
      'ended' => EmbedEventKind.ended,
      _ => null,
    };
    if (kind == null) return null;
    return EmbedEvent(
      kind: kind,
      load: load,
      tmdbId: _int(data['tmdbId'] ?? data['id']),
      season: _int(data['season']),
      episode: _int(data['episode']),
      position: _seconds(data['currentTime'] ?? data['timestamp']),
      duration: _seconds(data['duration']),
      tracksEpisode: name == 'play' || name == 'timeupdate',
    );
  }

  static EmbedEvent? _vidRift(int load, String type, Map data) {
    final kind = switch (type) {
      'vidrift:progress' => EmbedEventKind.progress,
      'vidrift:paused' => EmbedEventKind.paused,
      'vidrift:ended' => EmbedEventKind.ended,
      'vidrift:episode' => EmbedEventKind.episode,
      'vidrift:wont-play' => EmbedEventKind.failed,
      _ => null,
    };
    if (kind == null) return null;
    return EmbedEvent(
      kind: kind,
      load: load,
      tmdbId: _int(data['tmdbId']),
      season: _int(data['season']),
      episode: _int(data['episode']),
      position: _seconds(data['currentTime']),
      duration: _seconds(data['duration']),
      // The old episode still reports once after this message.
      tracksEpisode: kind == EmbedEventKind.episode,
    );
  }

  static int? _int(Object? value) => switch (value) {
        int() => value,
        double() when value.isFinite => value.toInt(),
        String() => int.tryParse(value),
        _ => null,
      };

  static Duration? _seconds(Object? value) =>
      value is num && value.isFinite && value >= 0
          ? Duration(milliseconds: (value * 1000).round())
          : null;
}

class EmbedBridge {
  EmbedBridge._();

  static const channel = 'MovieDexPlayer';

  /// Script to run once a page of [server] has loaded. [load] comes back in
  /// every event, so late messages from a page that was left can be dropped.
  static String script(
    EmbedServer server, {
    required int load,
    Duration? startAt,
    String? accent,
  }) {
    final seconds = startAt?.inSeconds ?? 0;
    final resume = seconds <= 0
        ? ''
        : switch (server.resume) {
            EmbedResume.url => '',
            EmbedResume.message =>
              "window.postMessage({type: 'vidrift:resume', currentTime: $seconds}, location.origin);",
            EmbedResume.video => _seekVideo(seconds),
          };
    final color = server.accentVariables.isEmpty || accent == null
        ? ''
        : [
            for (final name in server.accentVariables)
              "document.documentElement.style.setProperty('$name', '#$accent', 'important');",
          ].join('\n  ');
    return '''
(function () {
  if (window.__movieDexBridge) return;
  window.__movieDexBridge = true;
  var lastUpdate = 0;
  window.addEventListener('message', function (e) {
    // Ads run in frames; only the player itself posts from this window.
    if (e.source !== window) return;
    var m = e.data;
    if (typeof m === 'string') { try { m = JSON.parse(m); } catch (_) { return; } }
    if (!m || typeof m.type !== 'string') return;
    if (m.type !== 'PLAYER_EVENT' && m.type.indexOf('vidrift:') !== 0) return;
    if (m.data && m.data.event === 'timeupdate') {
      if (Date.now() - lastUpdate < 1000) return;
      lastUpdate = Date.now();
    }
    try { $channel.postMessage(JSON.stringify({load: $load, message: m})); } catch (_) {}
  });
  $color
  $resume
})();
''';
  }

  /// For players without a resume option: seeks the video itself. These
  /// players may switch to another source, which starts at zero again, so the
  /// position is restored for every source of the same title.
  static String _seekVideo(int seconds) => '''
var target = $seconds, page = location.pathname, pending = true, tries = 0;
  function restore(v) {
    if (!pending || location.pathname !== page || !(v.duration > target)) return;
    if (v.currentTime >= target - 2) { pending = false; return; }
    if (tries++ < 5) v.currentTime = target;
  }
  ['loadedmetadata', 'playing', 'timeupdate'].forEach(function (type) {
    // Media events don't bubble, but they can be captured.
    document.addEventListener(type, function (e) {
      var v = e.target;
      if (!v || v.tagName !== 'VIDEO') return;
      if (type === 'loadedmetadata') { pending = true; tries = 0; }
      restore(v);
      if (!pending && v.currentTime > 5) target = v.currentTime;
    }, true);
  });
  var current = document.querySelector('video');
  if (current && current.readyState > 0) restore(current);''';
}
