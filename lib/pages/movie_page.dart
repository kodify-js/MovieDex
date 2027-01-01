import 'package:flutter/material.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/browse_view.dart';

/// Movies tab.
class Movie extends StatefulWidget {
  const Movie({super.key});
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
    for (final genre in movieGenres)
      BrowseRow(
        genre['name'] as String,
        () => api.getGenresContent(
            type: ContentType.movie.value, id: genre['id']),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    return BrowseView(
      fetchFeatured: () =>
          api.getPopular(type: ContentType.movie.value, language: 'en'),
      rows: _rows,
    );
  }
}
