import 'package:flutter/material.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/browse_view.dart';

/// Movies tab.
class Movie extends StatefulWidget {
  /// Shows only anime.
  final bool anime;
  const Movie({super.key, this.anime = false});
  @override
  State<Movie> createState() => _MovieState();
}

class _MovieState extends State<Movie> {
  final Api api = Api();

  late final List<BrowseRow> _rows = [
    BrowseRow(
      'Trending Movies',
      () => api.getTrending(type: ContentType.movie.value, language: 'en'),
      ranked: true,
    ),
    BrowseRow(
      'Popular',
      () => api.getPopular(type: ContentType.movie.value, language: 'en'),
    ),
    for (final genre in movieGenres)
      BrowseRow(
        genre['name'] as String,
        () => api.getGenresContent(
            type: ContentType.movie.value, id: genre['id']),
      ),
  ];

  late final List<BrowseRow> _animeRows = [
    BrowseRow(
      'New anime movies',
      () => api.getAnime(
          type: ContentType.movie.value, chart: AnimeChart.airing),
      ranked: true,
    ),
    BrowseRow(
      'Top rated',
      () => api.getAnime(
          type: ContentType.movie.value, chart: AnimeChart.topRated),
    ),
    for (final genre in animeMovieGenres)
      BrowseRow(
        genre.name,
        () => api.getAnime(type: ContentType.movie.value, genre: genre.id),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    if (widget.anime) {
      return BrowseView(
        key: const ValueKey('anime'),
        fetchFeatured: () => api.getAnime(type: ContentType.movie.value),
        rows: _animeRows,
      );
    }
    return BrowseView(
      key: const ValueKey('all'),
      fetchFeatured: () =>
          api.getPopular(type: ContentType.movie.value, language: 'en'),
      rows: _rows,
    );
  }
}
