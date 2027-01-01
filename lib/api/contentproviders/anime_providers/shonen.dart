import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/class/source_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/class/subtitle_class.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/services/anilist_service.dart';
import 'package:moviedex/services/hls_parser.dart';
import 'package:video_player/video_player.dart';

class Shonen implements Provider {
  static const _host = 'shonen.to';
  static final _site = Uri.https(_host, '/');
  static const _timeout = Duration(seconds: 5);

  final String title;
  final String type;
  final int? episodeNumber;
  final int? seasonNumber;

  /// Release year of the movie or season, to tell remakes apart.
  final int? year;

  /// First release of the movie or show, used to find it on AniList.
  final String? releaseDate;

  /// The show's TMDB episodes up to this season, in order.
  final Future<List<Episode>> Function()? loadEpisodeOrder;

  static const serverName = 'Shonen';

  @override
  String get name => serverName;

  Shonen({
    required this.title,
    required this.type,
    this.episodeNumber,
    this.seasonNumber,
    this.year,
    this.releaseDate,
    this.loadEpisodeOrder,
  });

  @override
  Future<List<StreamClass>> getStream() async {
    final episode = episodeNumber ?? (type == 'movie' ? 1 : null);
    final baseTitle = title.trim();
    if (episode == null || episode < 1 || baseTitle.isEmpty) return [];

    final season = seasonNumber ?? 1;
    final located = await _locateOnAniList(baseTitle, season, episode);
    if (located != null) return _readEpisode(located.id, located.episode);

    // Without AniList, search the catalog for the season by name.
    final target = season > 1 ? '$baseTitle Season $season' : baseTitle;
    var id = await _findId(target, [target]);
    if (id == null && season > 1) {
      const roman = {2: 'II', 3: 'III', 4: 'IV', 5: 'V', 6: 'VI'};
      id = await _findId(baseTitle, [
        target,
        '$baseTitle $season',
        if (roman[season] case final numeral?) '$baseTitle $numeral',
      ]);
    }
    if (id == null) {
      debugPrint('[Shonen] No matching catalog title for "$target"');
      return [];
    }
    return _readEpisode(id, episode);
  }

  Future<List<StreamClass>> _readEpisode(int id, int episode) async {
    final tracks = await Future.wait([
      _readTrack(id, episode, 'sub', 'Sub'),
      _readTrack(id, episode, 'dub', 'Dub'),
    ]);
    return tracks.expand((track) => track).toList();
  }

  /// The catalog uses AniList IDs, so the right season can be asked for even
  /// when TMDB numbers the episodes differently.
  Future<({int id, int episode})?> _locateOnAniList(
      String title, int season, int episode) async {
    final released = DateTime.tryParse(releaseDate ?? '');
    final loadOrder = loadEpisodeOrder;
    if (released == null || (type != 'movie' && loadOrder == null)) return null;
    try {
      final first = AniListService.find(
          title: title, type: type, released: released);
      if (type == 'movie') {
        final movie = await first;
        return movie == null ? null : (id: movie.id, episode: episode);
      }
      final (series, order) = await (
        first.then((entry) async => entry == null
            ? const <AniListEntry>[]
            : await AniListService.series(entry)),
        loadOrder!(),
      ).wait;
      return AniListService.locate(
          series: series, order: order, season: season, episode: episode);
    } catch (e) {
      debugPrint('[Shonen] AniList lookup failed: $e');
      return null;
    }
  }

  Future<int?> _findId(String keyword, List<String> targets) async {
    final results =
        await _getJson(Uri.https(_host, '/suggest', {'q': keyword}));
    if (results is! List) return null;

    final titles = targets.map(AniListService.normalizeTitle).toSet();
    int? bestId;
    int? bestGap;
    for (final item in results.whereType<Map>()) {
      final name = item['title'];
      final id = item['id'];
      if (name is! String || id is! int) continue;

      // "TV / 2011", "Movie / 2016"; either part can be missing.
      final meta = item['meta'] is String ? item['meta'] as String : '';
      final isMovie = meta.startsWith('Movie');
      if ((type == 'movie' && meta.startsWith('TV')) ||
          (type != 'movie' && isMovie)) {
        continue;
      }

      final itemYear =
          int.tryParse(RegExp(r'\b\d{4}$').stringMatch(meta.trim()) ?? '');
      final wantedYear = year;
      final yearKnown = wantedYear != null && itemYear != null;
      // Remakes are listed as "Title (2011)".
      final plainName = yearKnown
          ? name.replaceFirst(RegExp('\\s*\\($itemYear\\)\\s*\$'), '')
          : name;
      if (!titles.contains(AniListService.normalizeTitle(name)) &&
          !titles.contains(AniListService.normalizeTitle(plainName))) {
        continue;
      }

      // Release dates can differ by a year between regions.
      final gap = yearKnown ? (wantedYear - itemYear).abs() : 2;
      if (yearKnown && gap > 1) continue;
      if (bestGap == null || gap < bestGap) {
        bestId = id;
        bestGap = gap;
      }
    }
    return bestId;
  }

  Future<List<StreamClass>> _readTrack(
      int id, int episode, String language, String label) async {
    final response = await _getJson(Uri.https(_host, '/sources/shonen', {
      'id': '$id',
      'episode': '$episode',
      'language': language,
    }));
    final data = response is Map ? response['data'] : null;
    if (data is! Map) return [];

    final sources = data['sources'];
    final files = sources is List ? sources.whereType<Map>() : const <Map>[];
    final subtitles = _readCaptions(data['tracks']);
    final playlists = <Uri, List<SubtitleClass>>{};
    for (final file in files) {
      if (file['type'] != 'hls') continue;
      final uri = _resolve(file['file']);
      if (uri != null) {
        playlists[uri] = {
          for (final subtitle in [
            ...subtitles,
            ..._readCaptions(file['tracks'])
          ])
            subtitle.url: subtitle,
        }.values.toList();
      }
    }
    if (playlists.isEmpty) {
      final uri = _resolve(data['source']);
      if (uri != null) playlists[uri] = subtitles;
    }

    final streams = <StreamClass>[];
    for (final entry in playlists.entries) {
      final response = await _get(entry.key, label: '$label playlist');
      if (response == null || !response.body.trimLeft().startsWith('#EXTM3U')) {
        continue;
      }
      final variants =
          HlsParser.parseVariants(response.body, entry.key.toString());
      final heights = <int>{};
      streams.add(StreamClass(
        language: streams.isEmpty ? label : '$label (${streams.length + 1})',
        url: entry.key.toString(),
        sources: [
          for (final variant in variants)
            if (variant.height > 0 && heights.add(variant.height))
              SourceClass(quality: '${variant.height}', url: variant.url),
        ],
        subtitles: entry.value,
        formatHint: VideoFormat.hls,
      ));
    }
    return streams;
  }

  List<SubtitleClass> _readCaptions(Object? tracks) {
    if (tracks is! List) return [];
    final subtitles = <SubtitleClass>[];
    for (final track in tracks.whereType<Map>()) {
      final uri = _resolve(track['file'] ?? track['url']);
      final label = track['label'];
      final kind = track['kind'];
      if (uri != null &&
          label is String &&
          (kind == null || kind == 'captions' || kind == 'subtitles')) {
        subtitles
            .add(SubtitleClass(language: label, label: label, url: '$uri'));
      }
    }
    return subtitles;
  }

  Uri? _resolve(Object? value) {
    final reference =
        value is String && value.isNotEmpty ? Uri.tryParse(value) : null;
    if (reference == null) return null;
    final uri = _site.resolveUri(reference);
    return uri.scheme == 'https' && uri.host.isNotEmpty ? uri : null;
  }

  Future<Object?> _getJson(Uri uri) async {
    final response =
        await _get(uri, label: uri.path, accept: 'application/json');
    if (response == null) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      debugPrint('[Shonen] Invalid JSON at ${uri.path}');
      return null;
    }
  }

  Future<http.Response?> _get(Uri uri,
      {required String label, String? accept}) async {
    try {
      final response = await http.get(uri,
          headers: {if (accept != null) 'Accept': accept}).timeout(_timeout);
      debugPrint('[Shonen] $label HTTP ${response.statusCode}');
      return response.statusCode == 200 ? response : null;
    } on http.ClientException {
      debugPrint('[Shonen] $label request failed');
      return null;
    } on TimeoutException {
      debugPrint('[Shonen] $label request timed out');
      return null;
    }
  }
}
