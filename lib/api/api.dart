/**
 * MovieDex API Client
 * Part of MovieDex - Open Source Movie Streaming App
 * 
 * Copyright (c) 2024 MovieDex Contributors
 * Licensed under MIT License
 * 
 * This module provides a client for interacting with movie APIs:
 * - Cached responses for better performance
 * - Proxy support for network requests
 * - Rate limiting and error handling
 * - Content filtering and validation
 */

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/class/title_filters.dart';
import 'package:moviedex/api/class/trailer.dart';
import 'package:moviedex/api/secrets.dart';
import 'package:moviedex/api/title_feed.dart';
import 'package:moviedex/services/cache_service.dart';
import 'package:moviedex/services/proxy_service.dart';
import 'package:moviedex/services/connectivity_service.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:flutter/foundation.dart';

/// Charts available in anime mode.
enum AnimeChart { popular, topRated, airing }

/// Main API client for MovieDex
class Api {
  final String? baseUrl;
  final CacheService _cacheService;

  /// Creates new API client instance with optional custom base URL
  Api({this.baseUrl = "https://api.tmdb.org"})
      : _cacheService = CacheService() {
    _initCache();
  }

  Future<void> _initCache() async {
    await _cacheService.init();
  }

  // Generate default headers
  Map<String, String> _getDefaultHeaders() {
    return {
      'Accept': 'application/json',
    };
  }

  /// Makes HTTP GET request with proxy support if configured
  Future<http.Response> _get(String url, {Map<String, String>? headers}) async {
    // Check connectivity before making request
    if (!await ConnectivityService.instance.checkConnection()) {
      throw 'No internet connection. Please check your network settings and try again.';
    }

    if (!hasApiKey) {
      throw 'No TMDB API key configured. Build the app with '
          '--dart-define=TMDB_API_KEY=<your key> (see README).';
    }

    // Ensure URL has API key
    final String urlWithApiKey =
        url.contains('?') ? '$url&api_key=$apiKey' : '$url?api_key=$apiKey';

    // Merge provided headers with default headers
    final mergedHeaders = {..._getDefaultHeaders(), ...(headers ?? {})};
    final proxy = ProxyService.instance.activeProxy;

    return proxy != null && proxy.isNotEmpty
        ? _makeProxiedRequest(urlWithApiKey, mergedHeaders)
        : _makeDirectRequest(urlWithApiKey, mergedHeaders);
  }

  /// Makes request through configured proxy
  Future<http.Response> _makeProxiedRequest(
      String url, Map<String, String> headers) async {
    final client = http.Client();
    try {
      return await client
          .get(
            Uri.parse(url),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw _handleRequestError(e);
    } finally {
      client.close();
    }
  }

  /// Makes direct request without proxy
  Future<http.Response> _makeDirectRequest(
      String url, Map<String, String> headers) async {
    try {
      return await http
          .get(
            Uri.parse(url),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw _handleRequestError(e);
    }
  }

  /// Provides a user-friendly error message for network issues
  String _handleRequestError(dynamic error) {
    debugPrint('API Error: $error');

    if (error.toString().contains('SocketException')) {
      return 'Unable to connect to the server. Please check your internet connection.';
    } else if (error.toString().contains('timeout')) {
      return 'The connection timed out. Please try again later.';
    } else {
      return 'Something went wrong. Please try again.';
    }
  }

  Future<T> _fetchWithCache<T>(
      String endpoint, Future<T> Function() fetchData) async {
    final cacheKey = endpoint;

    final cachedData = await _cacheService.get(cacheKey);
    if (cachedData != null) {
      if (T == List<Contentclass>) {
        return [for (final item in cachedData as List) Contentclass.fromCache(item)]
            as T;
      } else if (T == Contentclass) {
        return Contentclass.fromCache(cachedData) as T;
      }
      return cachedData as T;
    }

    try {
      final freshData = await fetchData();
      await _cacheService.set(
          cacheKey,
          freshData is List<Contentclass>
              ? (freshData as List<Contentclass>)
                  .map((c) => c.toJson())
                  .toList()
              : freshData is Contentclass
                  ? (freshData as Contentclass).toJson()
                  : freshData);
      return freshData;
    } catch (e) {
      rethrow;
    }
  }

  bool _isReleased(Map<String, dynamic> content, String type) {
    final today = DateTime.now();
    final dateString = type == ContentType.movie.value
        ? content['release_date']
        : content['first_air_date'];

    if (dateString == null || dateString.isEmpty) return false;

    final releaseDate = DateTime.parse(dateString);
    return releaseDate.isBefore(today) || releaseDate.isAtSameMomentAs(today);
  }

  Future<List<Contentclass>> getPopular(
      {required type, ImageSize? imageSize, language}) async {
    final endpoint = '/popular/$type/${language ?? "en"}';

    return _fetchWithCache<List<Contentclass>>(endpoint, () async {
      try {
        final data = await _get(
            '$baseUrl/3/discover/${type}?include_video=true&language=en-US&page=1&sort_by=popularity.desc&with_original_language=${language ?? "en"}');
        final response = jsonDecode(data.body);
        if (response['success'] != null) throw "An unexpected error occurred";

        final List<Contentclass> result = (response['results'] as List)
            .where(
                (movie) => _isReleased(movie, type)) // Add release date filter
            .map((movie) {
          return Contentclass(
              id: movie['id'],
              backdrop:
                  'https://wsrv.nl/?url=https://image.tmdb.org/t/p/${(imageSize ?? ImageSize.w1280).value}${movie['backdrop_path']}',
              title: movie['title'] ?? movie['name'],
              language: movie['original_language'] ?? "en",
              genres: [],
              type: type,
              description: movie['overview'] ?? "",
              releaseDate: movie['release_date'] ?? movie['first_air_date'],
              rating: (movie['vote_average'] as num?)?.toDouble(),
              poster:
                  'https://wsrv.nl/?url=https://image.tmdb.org/t/p/w342${movie["poster_path"]}&output=webp');
        }).toList();

        // Fetch logos for first 5 items
        for (int i = 0; i < 5 && i < result.length; i++) {
          result[i].logoPath = await getLogo(result[i].id, type);
        }
        return result;
      } catch (e) {
        throw e.toString();
      }
    });
  }

  Future<List<Contentclass>> getTrending(
      {required type, required language}) async {
    final endpoint = '/trending/$type/$language';

    return _fetchWithCache<List<Contentclass>>(endpoint, () async {
      try {
        final data = await _get('$baseUrl/3/trending/$type/day?language=en-US');
        final response = jsonDecode(data.body);
        if (response['success'] != null) throw "An unexpected error occured";
        final List<Contentclass> result = (response['results'] as List)
            .where(
                (movie) => _isReleased(movie, type)) // Add release date filter
            .map((movie) {
          Contentclass data = Contentclass(
              id: movie['id'],
              backdrop: imagePath(
                  size: ImageSize.w1280, path: movie['backdrop_path']),
              title: movie['title'] ?? movie['name'],
              language: movie['original_language'],
              genres: [],
              type: type,
              description: movie['overview'] ?? '',
              releaseDate: movie['release_date'] ?? movie['first_air_date'],
              rating: (movie['vote_average'] as num?)?.toDouble(),
              poster:
                  'https://wsrv.nl/?url=https://image.tmdb.org/t/p/w342${movie["poster_path"]}&output=webp');
          return data;
        }).toList();
        return result;
      } catch (e) {
        throw e.toString();
      }
    });
  }

  Future<List<Contentclass>> getGenresContent(
      {required String type, required int id}) async {
    final endpoint = '/genres/$type/$id';

    return _fetchWithCache<List<Contentclass>>(endpoint, () async {
      try {
        final data = await _get(
            '$baseUrl/3/discover/$type?with_genres=$id&language=en-US&page=1&sort_by=popularity.desc');
        final response = jsonDecode(data.body);
        if (response['success'] != null)
          throw "Something went wrong while fetching content";

        // Filter out items without required images
        final List<Contentclass> result = (response['results'] as List)
            .where((movie) =>
                movie['backdrop_path'] != null &&
                movie['poster_path'] != null &&
                _isReleased(movie, type)) // Add release date filter
            .map((movie) => Contentclass(
                id: movie['id'],
                backdrop: imagePath(
                    size: ImageSize.w1280, path: movie['backdrop_path']),
                title: movie['title'] ?? movie['name'] ?? 'Unknown',
                language: movie['original_language'],
                genres: [],
                type: type,
                description: movie['overview'] ?? '',
                releaseDate: movie['release_date'] ?? movie['first_air_date'],
                rating: (movie['vote_average'] as num?)?.toDouble(),
                poster:
                    'https://wsrv.nl/?url=https://image.tmdb.org/t/p/w342${movie["poster_path"]}&output=webp'))
            .toList();

        if (result.isEmpty) {
          throw "No content available for this genre";
        }

        // Only fetch logos if we have results
        for (int i = 0; i < 5 && i < result.length; i++) {
          result[i].logoPath = await getLogo(result[i].id, type);
        }

        return result;
      } catch (e) {
        if (e is String) {
          throw e;
        } else {
          throw "Failed to load content. Please try again.";
        }
      }
    });
  }

  /// The `/discover` query for an anime chart, optionally in one genre.
  static String animeQuery({
    required String type,
    AnimeChart chart = AnimeChart.popular,
    int? genre,
    required DateTime now,
  }) {
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    final isTv = type == ContentType.tv.value;
    final released = isTv ? 'first_air_date' : 'primary_release_date';
    // Raw popularity favours decades-old children's serials and obscure
    // shorts. New titles get a lower bar: they have had little time for votes.
    final minVotes = switch (chart) {
      AnimeChart.popular => genre == null ? 300 : 50,
      AnimeChart.topRated => 300,
      AnimeChart.airing => isTv ? 5 : 20,
    };
    return Uri(queryParameters: {
      'language': 'en-US',
      'page': '1',
      'include_adult': 'false',
      'with_original_language': animeLanguage,
      'with_genres': [animationGenreId, if (genre != null) genre].join(','),
      '$released.lte': day(now),
      'vote_count.gte': '$minVotes',
      if (isTv && genre == null) 'without_genres': '10762|10751',
      ...switch (chart) {
        AnimeChart.popular => {'sort_by': 'popularity.desc'},
        AnimeChart.topRated => {'sort_by': 'vote_average.desc'},
        // Series with an episode in the past week; movies of the past year.
        AnimeChart.airing => {
            'sort_by': 'popularity.desc',
            if (isTv) ...{
              'air_date.gte': day(now.subtract(const Duration(days: 7))),
              'air_date.lte': day(now),
            } else
              'primary_release_date.gte':
                  day(now.subtract(const Duration(days: 365))),
          },
      },
    }).query;
  }

  /// Anime movies or series. Returns an empty list when nothing matches, so
  /// that the row is hidden.
  Future<List<Contentclass>> getAnime({
    required String type,
    AnimeChart chart = AnimeChart.popular,
    int? genre,
  }) {
    final endpoint = '/anime/$type/${chart.name}/${genre ?? 'all'}';

    return _fetchWithCache<List<Contentclass>>(endpoint, () async {
      try {
        final query = animeQuery(
            type: type, chart: chart, genre: genre, now: DateTime.now());
        final data = await _get('$baseUrl/3/discover/$type?$query');
        final response = jsonDecode(data.body);
        if (response['results'] is! List) {
          throw 'Something went wrong while fetching anime';
        }
        final List<Contentclass> result = (response['results'] as List)
            .where((item) =>
                item['backdrop_path'] != null &&
                item['poster_path'] != null &&
                _isReleased(item, type))
            .map((item) => Contentclass(
                id: item['id'],
                backdrop: imagePath(
                    size: ImageSize.w1280, path: item['backdrop_path']),
                title: item['title'] ?? item['name'] ?? 'Unknown',
                language: item['original_language'],
                genres: [],
                type: type,
                description: item['overview'] ?? '',
                releaseDate: item['release_date'] ?? item['first_air_date'],
                rating: (item['vote_average'] as num?)?.toDouble(),
                poster:
                    imagePath(size: ImageSize.w342, path: item['poster_path'])))
            .toList();

        // Only the popular chart feeds the hero, which shows title logos.
        if (chart == AnimeChart.popular && genre == null) {
          await Future.wait([
            for (final item in result.take(8))
              getLogo(item.id, type).then((logo) => item.logoPath = logo),
          ]);
        }
        return result;
      } catch (e) {
        if (e is String) rethrow;
        throw 'Failed to load anime. Please try again.';
      }
    });
  }

  Future<Contentclass> getDetails(
      {required int id, required String type}) async {
    final endpoint = '/details/$type/$id';

    return _fetchWithCache<Contentclass>(endpoint, () async {
      try {
        final data = await _get('$baseUrl/3/$type/$id?language=en-US');
        final response = jsonDecode(data.body);
        if (response['status_code'] != null)
          throw "Unable to fetch content details";

        final Contentclass content = Contentclass(
            id: response['id'],
            backdrop: imagePath(
                size: ImageSize.w1280, path: response['backdrop_path']),
            title: response['title'] ?? response['name'] ?? 'Unknown',
            language: response['original_language'],
            genres: response['genres'].map((genre) => genre['name']).toList(),
            type: response['media_type'] ?? type,
            description: response['overview'] ?? '',
            releaseDate:
                response['release_date'] ?? response['first_air_date'] ?? '',
            poster: imagePath(
                size: ImageSize.w780, path: response['poster_path']),
            rating: (response['vote_average'] as num?)?.toDouble(),
            seasons: []);
        if (type == ContentType.tv.value) {
          for (var data in (response['seasons'] as List)) {
            // Season 0 holds specials; pages number seasons from 1.
            if (data['season_number'] == 0) continue;
            Season season = Season(
                id: data['id'],
                season: data['season_number'],
                airDate: data['air_date']);
            content.seasons?.add(season);
          }
        }
        content.logoPath = await getLogo(id, type);
        return content;
      } catch (e) {
        throw "Failed to load details. Please try again.";
      }
    });
  }

  Future getLogo(id, type) async {
    try {
      final data = await _get('$baseUrl/3/$type/$id/images');
      final response = jsonDecode(data.body);
      var index = 0;
      for (int i = 0; i < response["logos"].length; i++) {
        if (response["logos"][i]["iso_639_1"] == "en") {
          index = i;
          i = response["logos"].length;
        }
      }
      final result = imagePath(
          size: ImageSize.w342, path: response["logos"][index]["file_path"]);
      return result;
    } catch (error) {
      return null;
    }
  }

  Future<List<Episode>> getEpisodes({
    required int id,
    required int season,
    bool includeWithoutStill = false,
  }) async {
    try {
      final data = await _get('$baseUrl/3/tv/$id/season/$season');
      final response = jsonDecode(data.body);
      if (response['status_code'] != null)
        throw Exception("Failed to fetch data");
      final List<Episode> episodes = (response['episodes'] as List)
          .where((episode) => includeWithoutStill || episode['still_path'] != null)
          .map((episode) => Episode(
              id: episode['id'],
              name: episode['name'] ?? 'Unknown',
              episode: episode['episode_number'],
              season: episode['season_number'] ?? 1,
              description: episode['overview'] ?? '',
              airDate: episode['air_date'] ?? "",
              image: episode['still_path'] == null
                  ? ''
                  : 'https://wsrv.nl/?url=https://image.tmdb.org/t/p/${ImageSize.w342.value}${episode['still_path']}&output=webp'))
          .toList();
      return episodes;
    } catch (e) {
      throw Exception("Failed to load episodes: ${e.toString()}");
    }
  }

  /// Every regular episode of a show up to [throughSeason], in order. Only
  /// numbers, names and air dates are filled in.
  Future<List<Episode>> getEpisodeOrder(
      {required int id, required int throughSeason}) async {
    // TMDB appends at most 20 seasons to one request.
    const pageSize = 20;
    final pages = await Future.wait([
      for (var first = 1; first <= throughSeason; first += pageSize)
        _get('$baseUrl/3/tv/$id?append_to_response=${[
          for (var season = first;
              season < first + pageSize && season <= throughSeason;
              season++)
            'season/$season',
        ].join(',')}'),
    ]);
    final responses = [for (final page in pages) jsonDecode(page.body) as Map];
    return [
      for (var season = 1; season <= throughSeason; season++)
        for (final item in responses[(season - 1) ~/ pageSize]
                ['season/$season']?['episodes'] as List? ??
            const [])
          Episode(
            id: item['id'],
            name: item['name'] ?? '',
            episode: item['episode_number'],
            season: season,
            description: '',
            airDate: item['air_date'] ?? '',
            image: '',
          ),
    ];
  }

  Future<List<Contentclass>> getRecommendations(
      {required int id, required String type}) async {
    final endpoint = '/recommendations/$type/$id';

    return _fetchWithCache<List<Contentclass>>(endpoint, () async {
      try {
        final data = await _get(
            '$baseUrl/3/$type/$id/recommendations?language=en-US&page=1');
        final response = jsonDecode(data.body);
        if (response['status_code'] != null)
          throw Exception("Failed to fetch data");

        final List<Contentclass> recommendations = (response['results'] as List)
            .where((movie) =>
                movie['backdrop_path'] != null &&
                movie['poster_path'] != null &&
                _isReleased(movie, type))
            .map((movie) => Contentclass(
                id: movie['id'],
                backdrop: imagePath(
                    size: ImageSize.w1280, path: movie['backdrop_path']),
                title: movie['title'] ?? movie['name'] ?? 'Unknown',
                language: movie['original_language'],
                genres: [],
                type: type,
                description: movie['overview'] ?? '',
                releaseDate: movie['release_date'] ?? movie['first_air_date'],
                rating: (movie['vote_average'] as num?)?.toDouble(),
                poster: imagePath(
                    size: ImageSize.w342, path: movie['poster_path'])))
            .toList();
        return recommendations;
      } catch (e) {
        throw Exception("Failed to load recommendations: ${e.toString()}");
      }
    });
  }

  Future<Map<String, dynamic>> _getJson(
      String path, Map<String, String> query) async {
    final uri = Uri.parse('$baseUrl/3/$path').replace(queryParameters: query);
    final response = jsonDecode((await _get(uri.toString())).body);
    if (response is! Map<String, dynamic> || response['success'] == false) {
      throw 'Failed to load titles. Please try again.';
    }
    return response;
  }

  /// Trailers in English and the title's original [language], best first.
  Future<List<Trailer>> getTrailers({
    required int id,
    required String type,
    required String language,
  }) async {
    final results = await _fetchWithCache<List<dynamic>>(
        '/videos/$type/$id',
        () async => (await _getJson('$type/$id/videos', {
              'include_video_language': {'en', language, 'null'}.join(','),
            }))['results'] as List);
    return Trailer.fromResults(results);
  }

  /// Titles matching [filters], and [query] unless it is empty.
  TitleFeed browse(TitleFilters filters, {String query = ''}) {
    final text = query.trim();
    return TitleFeed(
      sources:
          text.isEmpty ? _discover(filters) : [_searchPages(text, filters)],
      compare: filters.compare,
      convert: _toContent,
    );
  }

  List<TmdbPageFetcher> _discover(TitleFilters filters) => [
        for (final type in filters.types)
          for (final query in filters.discoverQueries(type, DateTime.now()))
            (page) async {
              final response = await _getJson(
                  'discover/${type.value}', {...query, 'page': '$page'});
              return (
                items: [
                  for (final item in response['results'] as List)
                    if (_hasImages(item as TmdbItem))
                      {...item, 'media_type': type.value},
                ],
                totalPages: response['total_pages'] as int,
              );
            },
      ];

  /// How deep to search when the results have to be collected for sorting.
  static const _sortedSearchPages = 5;

  /// TMDB cannot filter or sort a search, so that happens here.
  TmdbPageFetcher _searchPages(String text, TitleFilters filters) {
    Future<TmdbPage> search(String kind, int page) async {
      final response = await _getJson('search/$kind', {
        'language': 'en-US',
        'query': text,
        'include_adult': 'false',
        'page': '$page',
      });
      return (
        items: await _filterResults([
          for (final item in response['results'] as List)
            {...item as TmdbItem, 'media_type': item['media_type'] ?? kind},
        ], filters),
        totalPages: response['total_pages'] as int,
      );
    }

    // Anime is often buried below other matches: search each type deeply.
    final collect = filters.anime || filters.sort != TitleSort.popular;
    if (!collect) {
      final kind = filters.type?.value ?? 'multi';
      return (page) => search(kind, page);
    }
    return (_) async {
      final items = <TmdbItem>[];
      await Future.wait([
        for (final type in filters.types)
          () async {
            final first = await search(type.value, 1);
            final last = first.totalPages.clamp(1, _sortedSearchPages);
            final rest = await Future.wait(
                [for (var i = 2; i <= last; i++) search(type.value, i)]);
            items.addAll([first, ...rest].expand((page) => page.items));
          }(),
      ]);
      return (items: items..sort(filters.compare), totalPages: 1);
    };
  }

  Future<List<TmdbItem>> _filterResults(
      List<TmdbItem> items, TitleFilters filters) async {
    final now = DateTime.now();
    Future<bool> keep(TmdbItem item) async {
      final type = ContentType.values
          .where((t) => t.value == item['media_type'])
          .firstOrNull;
      // "multi" also finds people.
      if (type == null || !_hasImages(item)) return false;
      if (!filters.matches(item, type, now)) return false;
      if (!filters.needsDetails(type)) return true;
      // A title TMDB no longer has answers without these fields: no match.
      final details = jsonDecode((await _get(
              '$baseUrl/3/${type.value}/${item['id']}?append_to_response=keywords'))
          .body) as Map<String, dynamic>;
      final keywords = details['keywords'] as Map?;
      return filters.matches(item, type, now, details: (
        keywords: {
          for (final k in (keywords?['keywords'] ?? keywords?['results'] ?? [])
              as List)
            k['id'] as int,
        },
        runtime: details['runtime'] as int?,
      ));
    }

    final kept = await Future.wait(items.map(keep));
    return [
      for (final (i, item) in items.indexed)
        if (kept[i]) item,
    ];
  }

  static bool _hasImages(Map<String, dynamic> item) =>
      item['backdrop_path'] != null && item['poster_path'] != null;

  static Contentclass _toContent(TmdbItem item) => Contentclass(
      id: item['id'],
      backdrop: imagePath(size: ImageSize.w1280, path: item['backdrop_path']),
      title: item['title'] ?? item['name'] ?? 'Unknown',
      language: item['original_language'] ?? 'en',
      genres: [],
      type: item['media_type'],
      description: item['overview'] ?? '',
      releaseDate: item['release_date'] ?? item['first_air_date'],
      rating: (item['vote_average'] as num?)?.toDouble(),
      poster: imagePath(size: ImageSize.w342, path: item['poster_path']));

  Future<String> getExternalIds({required int id, required String type}) async {
    try {
      final data =
          await _get('$baseUrl/3/$type/$id?append_to_response=external_ids');
      final response = jsonDecode(data.body);
      if (response['status_code'] != null) {
        throw Exception("Failed to fetch external IDs");
      }
      return response['external_ids']['imdb_id'] ?? '';
    } catch (e) {
      throw Exception("Failed to load external IDs: ${e.toString()}");
    }
  }
}
