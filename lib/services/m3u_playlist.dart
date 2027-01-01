// MovieDex - M3U playlist links (channel lists).
//
// The same .m3u/.m3u8 extensions are used for two different things: a single
// HLS stream, which the player opens directly, and a list of separate videos
// or channels, which becomes the player's queue.
//
// Part of MovieDex - MIT Licensed

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:moviedex/services/media_library.dart';

class M3uPlaylist {
  M3uPlaylist._();

  static final _extension = RegExp(r'\.m3u8?$', caseSensitive: false);
  static final _hlsTag = RegExp(
      r'^\s*#EXT-X-(STREAM-INF|TARGETDURATION|MEDIA-SEQUENCE)\b',
      multiLine: true);

  /// Whether the path of [uri] ends in .m3u or .m3u8.
  static bool hasExtension(Uri uri) => _extension.hasMatch(uri.path);

  /// Whether [uri] may be a channel list. Also matches the common
  /// `get.php?type=m3u_plus` form, which has no extension.
  static bool mayBePlaylist(Uri uri) =>
      hasExtension(uri) ||
      uri.queryParametersAll.values
          .expand((v) => v)
          .any((v) => v.toLowerCase().startsWith('m3u'));

  /// Downloads [item] and returns its entries; null if it is an HLS stream,
  /// not a playlist, or could not be read.
  static Future<List<MediaItem>?> load(MediaItem item) async {
    try {
      final uri = Uri.parse(item.uri);
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final base = switch (response) {
        http.BaseResponseWithUrl(:final url) => url,
        _ => uri,
      };
      final items =
          parse(utf8.decode(response.bodyBytes, allowMalformed: true), base);
      return items.isEmpty ? null : items;
    } catch (e) {
      debugPrint('Playlist not loaded: ${e.runtimeType}');
      return null;
    }
  }

  /// The http(s) entries of [text]; empty if it is an HLS stream.
  static List<MediaItem> parse(String text, Uri base) {
    if (_hlsTag.hasMatch(text)) return const [];
    final lines = const LineSplitter().convert(text.replaceFirst('\uFEFF', ''));
    // Without the header this could be any text, such as an error page, so
    // only full addresses count.
    final hasHeader = lines.any((l) => l.trim().startsWith('#EXTM3U'));
    final items = <MediaItem>[];
    String? title, poster;
    for (final raw in lines) {
      final line = raw.trim();
      if (line.startsWith('#EXTINF:')) {
        (title, poster) = _readInfo(line);
      }
      if (line.isEmpty || line.startsWith('#')) continue;
      final Uri? uri;
      if (hasHeader) {
        uri = _resolve(base, line);
      } else {
        uri = Uri.tryParse(line);
      }
      final item = uri == null ? null : MediaItem.fromLink(uri.toString());
      if (item != null) {
        items.add(MediaItem(
            uri: item.uri, title: title ?? item.title, poster: poster));
      }
      title = poster = null;
    }
    return items;
  }

  static Uri? _resolve(Uri base, String ref) {
    try {
      return base.resolve(ref);
    } on FormatException {
      return null;
    }
  }

  /// Title and logo from `#EXTINF:-1 tvg-logo="…",Title`.
  static (String?, String?) _readInfo(String line) {
    // The title follows the first comma outside quotes.
    var quoted = false;
    var comma = -1;
    for (var i = 0; i < line.length; i++) {
      if (line[i] == '"') quoted = !quoted;
      if (line[i] == ',' && !quoted) {
        comma = i;
        break;
      }
    }
    if (comma < 0) comma = line.lastIndexOf(',');
    String? attribute(String name) {
      final value =
          RegExp('$name="([^"]*)"').firstMatch(line)?.group(1)?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    final title = comma < 0 ? '' : line.substring(comma + 1).trim();
    final logo = attribute('tvg-logo');
    return (
      title.isEmpty ? attribute('tvg-name') : title,
      logo != null && MediaItem.fromLink(logo) != null ? logo : null,
    );
  }
}
