import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:moviedex/api/class/episode_class.dart';

/// One AniList title. Every anime season has its own.
class AniListEntry {
  final int id;
  final String? format;
  final int? episodes;
  final DateTime? start;
  const AniListEntry(
      {required this.id, this.format, this.episodes, this.start});
}

/// Finds the AniList entry behind a TMDB title. TMDB does not store AniList
/// IDs, and often joins or splits anime seasons, so titles are matched by name
/// and date, and episodes by when they aired.
class AniListService {
  static final _endpoint = Uri.https('graphql.anilist.co', '/');
  static const _timeout = Duration(seconds: 5);

  /// AniList returns two levels of relations at most, so follow longer
  /// series in a few rounds.
  static const _maxRounds = 5;

  static const _entryFields = 'id format episodes startDate{year month day}';
  static const _searchQuery =
      'query(\$search:String,\$formats:[MediaFormat],\$from:FuzzyDateInt,\$to:FuzzyDateInt){'
      'Page(perPage:10){media(search:\$search,type:ANIME,format_in:\$formats,'
      'startDate_greater:\$from,startDate_lesser:\$to,sort:SEARCH_MATCH){'
      '$_entryFields title{romaji english native} synonyms}}}';
  static const _sequelQuery = 'query(\$ids:[Int]){'
      'Page(perPage:50){media(id_in:\$ids,type:ANIME){$_entryFields '
      'relations{edges{relationType node{$_entryFields '
      'relations{edges{relationType node{$_entryFields}}}}}}}}}';

  static final _found = <(String, String, DateTime), AniListEntry>{};
  static final _series = <int, List<AniListEntry>>{};

  @visibleForTesting
  static void clearCache() {
    _found.clear();
    _series.clear();
  }

  /// The movie, or the first season of the show, released on [released].
  static Future<AniListEntry?> find({
    required String title,
    required String type,
    required DateTime released,
  }) async {
    final key = (title, type, released);
    if (_found[key] case final cached?) return cached;

    final data = await _query(_searchQuery, {
      'search': _plainLetters(title),
      'formats': type == 'movie'
          ? ['MOVIE', 'OVA', 'ONA', 'SPECIAL']
          : ['TV', 'TV_SHORT', 'ONA', 'OVA', 'SPECIAL'],
      // Release dates can differ by a year between regions.
      'from': (released.year - 1) * 10000,
      'to': (released.year + 2) * 10000,
    });
    final wanted = normalizeTitle(title);
    AniListEntry? best;
    var bestScore = 0;
    for (final media in _mediaOf(data)) {
      final entry = _parse(media);
      if (entry == null) continue;
      final titles = media['title'];
      final sameTitle = [
        if (titles is Map) ...titles.values,
        if (media['synonyms'] case final List synonyms) ...synonyms,
      ].whereType<String>().any((name) => normalizeTitle(name) == wanted);
      final start = entry.start;
      final sameDate =
          start != null && start.difference(released).inDays.abs() <= 3;
      // A different name is only trusted when it was released the same day.
      if (!sameTitle && !sameDate) continue;
      final mainFormat =
          entry.format == (type == 'movie' ? 'MOVIE' : 'TV');
      final score =
          (sameTitle ? 4 : 0) + (sameDate ? 2 : 0) + (mainFormat ? 1 : 0);
      if (score > bestScore) {
        best = entry;
        bestScore = score;
      }
    }
    if (best != null) _found[key] = best;
    return best;
  }

  /// [first] followed by all of its sequels.
  static Future<List<AniListEntry>> series(AniListEntry first) async {
    if (_series[first.id] case final cached?) return cached;
    final entries = {first.id: first};
    final expanded = <int>{};
    var pending = {first.id};

    void follow(Map media, int depth) {
      final entry = _parse(media);
      if (entry == null) return;
      entries[entry.id] = entry;
      if (depth == 2) return;
      final relations = media['relations'];
      final edges = relations is Map ? relations['edges'] : null;
      if (edges is! List) return;
      expanded.add(entry.id);
      for (final edge in edges.whereType<Map>()) {
        final node = edge['node'];
        if (edge['relationType'] == 'SEQUEL' && node is Map) {
          follow(node, depth + 1);
        }
      }
    }

    for (var round = 0; round < _maxRounds && pending.isNotEmpty; round++) {
      final data = await _query(_sequelQuery, {'ids': pending.toList()});
      expanded.addAll(pending);
      for (final media in _mediaOf(data)) {
        follow(media, 0);
      }
      pending = entries.keys.toSet().difference(expanded);
    }
    return _series[first.id] = entries.values.toList();
  }

  /// Translates a TMDB season and episode to an entry of [series] and the
  /// episode within it. [order] holds the show's TMDB episodes, from the first
  /// one on. Returns null rather than guessing when the two don't line up.
  static ({int id, int episode})? locate({
    required List<AniListEntry> series,
    required List<Episode> order,
    required int season,
    required int episode,
  }) {
    final target = order
        .indexWhere((item) => item.season == season && item.episode == episode);
    if (target < 0 || series.isEmpty) return null;
    final dates = [for (final item in order) DateTime.tryParse(item.airDate)];

    var match = series.first;
    var matchIndex = 0;
    for (final entry in series.skip(1)) {
      final start = entry.start;
      if (start == null ||
          !const {'TV', 'TV_SHORT', 'ONA'}.contains(entry.format)) {
        continue;
      }
      // Time zones and early releases move dates by a few days.
      final from = start.subtract(const Duration(days: 3));
      final index =
          dates.indexWhere((date) => date != null && !date.isBefore(from));
      if (index < 0 || index > target) continue;
      if (dates[index]!.difference(start).inDays > 10) continue;
      if (index > matchIndex ||
          (index == matchIndex &&
              index > 0 &&
              start.isAfter(match.start ?? start))) {
        match = entry;
        matchIndex = index;
      }
    }

    final number = target - matchIndex + 1;
    final count = match.episodes;
    if (count != null && number > count) return null;
    return (id: match.id, episode: number);
  }

  /// TMDB writes "Shippūden" where others write "Shippuden".
  static String _plainLetters(String value) {
    const plain = {
      'ā': 'a', 'ē': 'e', 'ī': 'i', 'ō': 'o', 'ū': 'u', 'é': 'e', //
    };
    return value
        .toLowerCase()
        .replaceAllMapped(RegExp('[āēīōūé]'), (match) => plain[match[0]]!);
  }

  static String normalizeTitle(String value) => _plainLetters(value)
      .replaceAllMapped(RegExp(r'\b(\d+)(?:st|nd|rd|th)\s+season\b'),
          (match) => 'season ${match[1]}')
      .replaceAll(RegExp(r'[\p{P}\p{Z}\s]+', unicode: true), ' ')
      .trim();

  static AniListEntry? _parse(Map media) {
    final id = media['id'];
    if (id is! int) return null;
    final date = media['startDate'];
    final year = date is Map ? date['year'] : null;
    final month = date is Map ? date['month'] : null;
    final day = date is Map ? date['day'] : null;
    return AniListEntry(
      id: id,
      format: media['format'] as String?,
      episodes: media['episodes'] as int?,
      start: year is int && month is int && day is int
          ? DateTime(year, month, day)
          : null,
    );
  }

  static Iterable<Map> _mediaOf(Object? data) {
    final page = data is Map ? data['Page'] : null;
    final media = page is Map ? page['media'] : null;
    return media is List ? media.whereType<Map>() : const [];
  }

  static Future<Object?> _query(
      String query, Map<String, Object?> variables) async {
    final response = await http
        .post(_endpoint,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'query': query, 'variables': variables}))
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw http.ClientException(
          'AniList returned HTTP ${response.statusCode}', _endpoint);
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return body is Map ? body['data'] : null;
  }
}
