// MovieDex - Local files and stream links opened by the user.
//
// Part of MovieDex - MIT Licensed

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/settings_service.dart';

/// Something the built-in player can open: a file path or an http(s) link.
@immutable
class MediaItem {
  final String uri;
  final String title;
  final String? poster;

  /// Length, known once the item has been opened.
  final Duration? duration;

  /// Subtitle file the user chose for this video.
  final String? subtitle;

  /// A link to a list of videos, not a video itself.
  final bool isPlaylist;

  const MediaItem({
    required this.uri,
    required this.title,
    this.poster,
    this.duration,
    this.subtitle,
    this.isPlaylist = false,
  });

  MediaItem asPlaylist() =>
      MediaItem(uri: uri, title: title, poster: poster, isPlaylist: true);

  MediaItem withDuration(Duration value) => MediaItem(
      uri: uri,
      title: title,
      poster: poster,
      duration: value,
      subtitle: subtitle);

  MediaItem withSubtitle(String? path) => MediaItem(
      uri: uri,
      title: title,
      poster: poster,
      duration: duration,
      subtitle: path);

  bool get isNetwork => uri.startsWith('http://') || uri.startsWith('https://');

  Map<String, dynamic> toMap() =>
      {
        'uri': uri,
        'title': title,
        if (poster != null) 'poster': poster,
        if (duration != null) 'duration': duration!.inMilliseconds,
        if (subtitle != null) 'subtitle': subtitle,
        if (isPlaylist) 'playlist': true,
      };

  static MediaItem? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final uri = raw['uri'], title = raw['title'], poster = raw['poster'];
    if (uri is! String || uri.isEmpty || title is! String) return null;
    final duration = raw['duration'], subtitle = raw['subtitle'];
    return MediaItem(
      uri: uri,
      title: title,
      poster: poster is String ? poster : null,
      duration: duration is int ? Duration(milliseconds: duration) : null,
      subtitle: subtitle is String ? subtitle : null,
      isPlaylist: raw['playlist'] == true,
    );
  }

  static MediaItem fromPath(String path) =>
      MediaItem(uri: path, title: _baseName(path.split(RegExp(r'[/\\]')).last));

  /// Parses a pasted link; null unless it is a full http(s) address.
  static MediaItem? fromLink(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    final name = uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    return MediaItem(
        uri: uri.toString(), title: name == null ? uri.host : _baseName(name));
  }

  static String _baseName(String file) {
    final dot = file.lastIndexOf('.');
    return dot > 0 ? file.substring(0, dot) : file;
  }

  @override
  bool operator ==(Object other) => other is MediaItem && other.uri == uri;

  @override
  int get hashCode => uri.hashCode;
}

/// Remembers recently opened files and links (newest first).
class MediaLibrary extends ChangeNotifier {
  MediaLibrary._();
  static final MediaLibrary instance = MediaLibrary._();

  static const _key = 'recentMedia';
  static const _limit = 40;

  List<MediaItem> get recent {
    final raw = HiveHelper.settings?.get(_key);
    if (raw is! List) return const [];
    return raw.map(MediaItem.tryParse).nonNulls.toList();
  }

  Future<void> remember(MediaItem item) async {
    if (SettingsService.instance.isIncognito) return;
    await _save([item, ...recent.where((m) => m != item)]);
  }

  Future<void> forget(MediaItem item) =>
      _save(recent.where((m) => m != item).toList());

  /// Forgets recent items and their saved playback positions.
  Future<void> clear() async {
    final progress = HiveHelper.boxIfOpen('content_progress');
    await progress?.deleteAll([
      for (final key in progress.keys)
        if (key is String && key.startsWith(positionPrefix)) key,
    ]);
    await _save(const []);
  }

  static const positionPrefix = 'local_position:';

  /// Storage key for the playback position of [uri]. Hive only accepts
  /// ASCII keys of up to 255 characters, so other addresses are hashed.
  static String positionKey(String uri) {
    final plain = '$positionPrefix$uri';
    if (plain.length <= 255 && plain.codeUnits.every((c) => c < 128)) {
      return plain;
    }
    return '$positionPrefix#${hash(uri)}';
  }

  /// How much of [item] has been watched (0-1); null if not started.
  static double? progress(MediaItem item) {
    final total = item.duration?.inMilliseconds ?? 0;
    final at =
        HiveHelper.boxIfOpen('content_progress')?.get(positionKey(item.uri));
    if (total <= 0 || at is! int || at <= 0) return null;
    return (at / total).clamp(0.0, 1.0);
  }

  /// 64-bit FNV-1a.
  static String hash(String uri) {
    var hash = BigInt.parse('cbf29ce484222325', radix: 16);
    final prime = BigInt.from(0x100000001b3);
    for (final byte in utf8.encode(uri)) {
      hash = ((hash ^ BigInt.from(byte)) * prime).toUnsigned(64);
    }
    return hash.toRadixString(16);
  }

  Future<void> _save(List<MediaItem> items) async {
    await HiveHelper.settings
        ?.put(_key, [for (final m in items.take(_limit)) m.toMap()]);
    notifyListeners();
  }

  /// Lets the user pick one or more videos. Empty when cancelled.
  Future<List<MediaItem>> pickFiles() async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.video, allowMultiple: true);
    return [
      for (final path in result?.paths ?? const <String?>[])
        if (path != null) MediaItem.fromPath(path),
    ];
  }
}
