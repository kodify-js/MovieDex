/// A YouTube trailer or teaser of a title.
class Trailer {
  final String key;
  final String name;

  /// "Trailer" or "Teaser".
  final String type;

  const Trailer({required this.key, required this.name, required this.type});

  String get watchUrl => 'https://www.youtube.com/watch?v=$key';
  String get thumbnail => 'https://i.ytimg.com/vi/$key/mqdefault.jpg';

  static final _validKey = RegExp(r'^[\w-]{11}$');

  /// The trailers among TMDB's `/videos` [results], best first: trailers
  /// before teasers, then English, official and newest ones.
  static List<Trailer> fromResults(List<dynamic> results) {
    final videos = [
      for (final video in results.cast<Map>())
        if (video['site'] == 'YouTube' &&
            (video['type'] == 'Trailer' || video['type'] == 'Teaser') &&
            _validKey.hasMatch('${video['key']}'))
          video,
    ];
    int rank(Map video) =>
        (video['type'] == 'Trailer' ? 0 : 4) +
        (video['iso_639_1'] == 'en' ? 0 : 2) +
        (video['official'] == true ? 0 : 1);
    videos.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return '${b['published_at'] ?? ''}'
          .compareTo('${a['published_at'] ?? ''}');
    });
    return [
      for (final video in videos)
        Trailer(
          key: video['key'],
          name: video['name'] ?? video['type'],
          type: video['type'],
        ),
    ];
  }
}
