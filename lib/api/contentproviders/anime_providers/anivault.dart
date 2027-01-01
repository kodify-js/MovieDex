import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:moviedex/api/class/source_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/class/subtitle_class.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/services/hls_parser.dart';
import 'package:video_player/video_player.dart';

class AniVault implements Provider {
  static const _host = 'anivault.tv';
  static const _origin = 'https://$_host';
  static const _mediaHeaders = {'Origin': _origin, 'Referer': '$_origin/'};
  static const _timeout = Duration(seconds: 5);

  final String title;
  final String type;
  final int? episodeNumber;
  final int? seasonNumber;
  final String? airDate;
  final String name = 'AniVault';

  AniVault({
    required this.title,
    required this.type,
    this.episodeNumber,
    this.seasonNumber,
    this.airDate,
  });

  @override
  Future<List<StreamClass>> getStream() async {
    final episode = episodeNumber ?? (type == 'movie' ? 1 : null);
    final baseTitle = title.trim();
    if (episode == null || episode < 1 || baseTitle.isEmpty) {
      _log('Lookup skipped because the title or episode is missing or invalid');
      return [];
    }

    try {
      final season = seasonNumber ?? 1;
      _log('Looking up "$baseTitle" season=$season episode=$episode');
      final searchTitle = season > 1 ? '$baseTitle Season $season' : baseTitle;
      var titleId = await _findTitle(searchTitle, searchTitle);
      if (titleId == null && season > 1) {
        // A broader search can return season titles with different word order.
        titleId = await _findTitle(baseTitle, searchTitle);
      }
      if (titleId == null) {
        _log('No matching title for "$searchTitle"');
        return [];
      }

      _log('Requesting episode $episode for title ID $titleId');
      final response = await _requestJson(
        Uri(
          scheme: 'https',
          host: _host,
          pathSegments: ['api', 'titles', titleId, 'episodes', '$episode'],
        ),
        post: true,
      );
      if (response is! Map || response['tracks'] is! List) {
        _log('Episode response has no track list');
        return [];
      }

      final tracks = response['tracks'] as List;
      final streams = await Future.wait(_readTracks(tracks));
      _log('Episode returned ${tracks.length} tracks and '
          '${streams.length} stream options');
      return streams;
    } on http.ClientException {
      _log('API network request failed');
      return [];
    } on TimeoutException {
      _log('API request timed out after ${_timeout.inSeconds}s');
      return [];
    } on FormatException {
      _log('API response contained invalid JSON or URL data');
      return [];
    }
  }

  Future<Object?> _requestJson(Uri uri, {bool post = false}) async {
    const headers = {'Accept': 'application/json'};
    final response = await (post
            ? http.post(uri, headers: headers)
            : http.get(uri, headers: headers))
        .timeout(_timeout);
    _log(
        'API ${post ? 'POST' : 'GET'} ${uri.path} HTTP ${response.statusCode}');
    return response.statusCode == 200
        ? jsonDecode(utf8.decode(response.bodyBytes))
        : null;
  }

  Future<String?> _findTitle(String keyword, String target) async {
    _log('Searching for "$keyword"');
    final results = await _requestJson(Uri.https(_host, '/api/search', {
      'keyword': keyword,
    }));
    if (results is! List) {
      _log('Search response has no result list');
      return null;
    }

    final normalizedTarget = _normalizeTitle(target);
    final year = DateTime.tryParse(airDate ?? '')?.year;
    String? bestId;
    var bestScore = -1;
    for (final result in results.whereType<Map>()) {
      final id = result['id'];
      if (id is! String || id.isEmpty) continue;
      final names =
          [result['name'], result['romanizedName']].whereType<String>();
      if (!names.any((name) => _normalizeTitle(name) == normalizedTarget)) {
        continue;
      }

      final format = result['format'];
      final matchesFormat = type == 'movie'
          ? format == 'Movie' || format == 'Film'
          : format == 'Series' || format == 'Web series';
      final matchesYear = year != null && result['year'] == year;
      final score = (matchesFormat ? 2 : 0) + (matchesYear ? 1 : 0);
      if (score > bestScore) {
        bestId = id;
        bestScore = score;
      }
    }
    if (bestId == null) {
      final candidates = results
          .whereType<Map>()
          .take(5)
          .map((result) => result['name'])
          .whereType<String>()
          .join(' | ');
      _log('${results.length} search results with no matching title. '
          'First results: $candidates');
    } else {
      _log('Matched title ID $bestId from ${results.length} search results');
    }
    return bestId;
  }

  String _normalizeTitle(String value) {
    return value
        .toLowerCase()
        .replaceAllMapped(RegExp(r'\b(\d+)(?:st|nd|rd|th)\s+season\b'),
            (match) => 'season ${match[1]}')
        .replaceAll(RegExp(r'[\p{P}\p{Z}\s]+', unicode: true), ' ')
        .trim();
  }

  Iterable<Future<StreamClass>> _readTracks(List tracks) sync* {
    final now = DateTime.now();
    for (final track in tracks.whereType<Map>()) {
      final label = switch (track['track']) {
        'ssub' => 'Sub',
        'hsub' => 'Hard Sub',
        'dub' => 'Dub',
        final String value => value,
        _ => '',
      };
      final streams = track['streams'];
      if (label.isEmpty || streams is! List) continue;

      var mirror = 0;
      for (final stream in streams.whereType<Map>()) {
        mirror++;
        final streamLabel = mirror == 1 ? label : '$label ($mirror)';
        final url = _mediaUri(stream['url']);
        final expires = stream['expires_at'];
        final expiry = expires is String ? DateTime.tryParse(expires) : null;
        if (url == null) {
          _log('$streamLabel skipped because its URL is invalid');
          continue;
        }
        if (expiry != null && !expiry.isAfter(now)) {
          _log('$streamLabel skipped because it expired at ${expiry.toUtc()} '
              '(device time ${now.toUtc()})');
          continue;
        }

        yield _readStream(streamLabel, url, stream);
      }
    }
  }

  Future<StreamClass> _readStream(String label, Uri url, Map stream) async {
    final isHls = url.path.toLowerCase().endsWith('.m3u8');
    final subtitles = _readCaptions(stream['captions']);
    _log('$label host=${url.host} hls=$isHls captions=${subtitles.length}');
    return StreamClass(
      language: label,
      url: url.toString(),
      sources: isHls ? await _readQualities(label, url) : [],
      subtitles: subtitles,
      baseUrl: _origin,
      formatHint: isHls ? VideoFormat.hls : null,
    );
  }

  Future<List<SourceClass>> _readQualities(String label, Uri url) async {
    try {
      final response =
          await http.get(url, headers: _mediaHeaders).timeout(_timeout);
      _log('$label playlist host=${url.host} HTTP ${response.statusCode}');
      if (response.statusCode != 200) return [];
      final variants = HlsParser.parseVariants(
          response.body, (response.request?.url ?? url).toString());
      final heights = <int>{};
      final sources = [
        for (final variant in variants)
          if (variant.height > 0 && heights.add(variant.height))
            SourceClass(quality: '${variant.height}', url: variant.url),
      ];
      _log(
          '$label playlist validHls=${response.body.trimLeft().startsWith('#EXTM3U')} '
          'qualities=${sources.map((source) => source.quality).join(',')}');
      return sources;
    } on http.ClientException {
      _log('$label playlist host=${url.host} network request failed');
      return [];
    } on TimeoutException {
      _log('$label playlist host=${url.host} timed out');
      return [];
    } on FormatException {
      _log('$label playlist host=${url.host} could not be parsed');
      return [];
    }
  }

  List<SubtitleClass> _readCaptions(Object? captions) {
    if (captions is! List) return [];
    final defaults = <SubtitleClass>[];
    final others = <SubtitleClass>[];
    for (final caption in captions.whereType<Map>()) {
      final url = _mediaUri(caption['src']);
      final language = caption['language'];
      if (url == null || language is! String || language.isEmpty) continue;

      final label = caption['label'];
      final subtitle = SubtitleClass(
        language: language,
        label: label is String ? label : null,
        url: url.toString(),
      );
      (caption['default'] == true ? defaults : others).add(subtitle);
    }
    return [...defaults, ...others];
  }

  Uri? _mediaUri(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null || !uri.hasAuthority) return null;
    return uri.scheme == 'https' || uri.scheme == 'http' ? uri : null;
  }

  void _log(String message) => debugPrint('[AniVault] $message');
}
