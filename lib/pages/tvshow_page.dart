import 'package:flutter/material.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/browse_view.dart';

/// TV Shows tab.
class Tvshows extends StatefulWidget {
  const Tvshows({super.key});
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
    for (final genre in tvGenres)
      BrowseRow(
        genre['name'] as String,
        () => api.getGenresContent(type: ContentType.tv.value, id: genre['id']),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    return BrowseView(
      fetchFeatured: () =>
          api.getPopular(type: ContentType.tv.value, language: 'en'),
      rows: _rows,
    );
  }
}
