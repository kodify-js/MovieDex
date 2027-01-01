import 'package:flutter/material.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/browse_view.dart';

/// TV Shows tab.
class Tvshows extends StatefulWidget {
  /// Shows only anime.
  final bool anime;
  const Tvshows({super.key, this.anime = false});
  @override
  State<Tvshows> createState() => _TvshowsState();
}

class _TvshowsState extends State<Tvshows> {
  final Api api = Api();

  late final List<BrowseRow> _rows = [
    BrowseRow(
      'Trending TV Shows',
      () => api.getTrending(type: ContentType.tv.value, language: 'en'),
      ranked: true,
    ),
    BrowseRow(
      'Popular',
      () => api.getPopular(type: ContentType.tv.value, language: 'en'),
    ),
    for (final genre in tvGenres)
      BrowseRow(
        genre['name'] as String,
        () => api.getGenresContent(type: ContentType.tv.value, id: genre['id']),
      ),
  ];

  late final List<BrowseRow> _animeRows = [
    BrowseRow(
      'Airing now',
      () => api.getAnime(
          type: ContentType.tv.value, chart: AnimeChart.airing),
      ranked: true,
    ),
    BrowseRow(
      'Top rated',
      () => api.getAnime(
          type: ContentType.tv.value, chart: AnimeChart.topRated),
    ),
    for (final genre in animeTvGenres)
      BrowseRow(
        genre.name,
        () => api.getAnime(type: ContentType.tv.value, genre: genre.id),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    if (widget.anime) {
      return BrowseView(
        key: const ValueKey('anime'),
        fetchFeatured: () => api.getAnime(type: ContentType.tv.value),
        rows: _animeRows,
      );
    }
    return BrowseView(
      key: const ValueKey('all'),
      fetchFeatured: () =>
          api.getPopular(type: ContentType.tv.value, language: 'en'),
      rows: _rows,
    );
  }
}
