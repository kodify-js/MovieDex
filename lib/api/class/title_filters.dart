import 'package:flutter/foundation.dart';
import 'package:moviedex/utils/utils.dart';

/// How one [Genre] is found among movies, or among shows.
class GenreQuery {
  /// TMDB genres a title must all have.
  final List<int> ids;

  /// A TMDB keyword it must have, for what TMDB has no genre for.
  final int? keyword;
  const GenreQuery(this.ids, {this.keyword});
}

/// Something to browse by. TMDB numbers movie and TV genres differently and
/// lacks some for TV (Romance, Horror...), so each type has its own query.
/// A null query means the type has no such titles.
class Genre {
  final String name;
  final GenreQuery? movie;
  final GenreQuery? tv;
  const Genre(this.name, {this.movie, this.tv});

  /// A topic tagged with the same [keyword] on movies and shows.
  Genre.theme(this.name, int keyword)
      : movie = GenreQuery(const [], keyword: keyword),
        tv = GenreQuery(const [], keyword: keyword);

  GenreQuery? of(ContentType type) => type == ContentType.movie ? movie : tv;
}

const List<Genre> browseGenres = [
  Genre('Action', movie: GenreQuery([28]), tv: GenreQuery([10759])),
  Genre('Comedy', movie: GenreQuery([35]), tv: GenreQuery([35])),
  Genre('Rom-com',
      movie: GenreQuery([35, 10749]), tv: GenreQuery([35], keyword: 9840)),
  Genre('Romance',
      movie: GenreQuery([10749]), tv: GenreQuery([], keyword: 9840)),
  Genre('Drama', movie: GenreQuery([18]), tv: GenreQuery([18])),
  Genre('Thriller',
      movie: GenreQuery([53]), tv: GenreQuery([], keyword: 316362)),
  Genre('Horror', movie: GenreQuery([27]), tv: GenreQuery([], keyword: 315058)),
  Genre('Sci-Fi', movie: GenreQuery([878]), tv: GenreQuery([10765])),
  Genre('Fantasy', movie: GenreQuery([14]), tv: GenreQuery([10765])),
  Genre('Adventure', movie: GenreQuery([12]), tv: GenreQuery([10759])),
  Genre('Crime', movie: GenreQuery([80]), tv: GenreQuery([80])),
  Genre('Mystery', movie: GenreQuery([9648]), tv: GenreQuery([9648])),
  Genre('Animation', movie: GenreQuery([16]), tv: GenreQuery([16])),
  Genre('Family', movie: GenreQuery([10751]), tv: GenreQuery([10751])),
  Genre('History', movie: GenreQuery([36]), tv: GenreQuery([], keyword: 15126)),
  Genre('War', movie: GenreQuery([10752]), tv: GenreQuery([10768])),
  Genre('Documentary', movie: GenreQuery([99]), tv: GenreQuery([99])),
  Genre('Western', movie: GenreQuery([37]), tv: GenreQuery([37])),
  Genre('Music', movie: GenreQuery([10402])),
  Genre('Kids', tv: GenreQuery([10762])),
  Genre('Reality', tv: GenreQuery([10764])),
  Genre('Talk show', tv: GenreQuery([10767])),
];

final List<Genre> browseThemes = [
  Genre.theme('Superhero', 9715),
  Genre.theme('Heist', 10051),
  Genre.theme('Time travel', 4379),
  Genre.theme('Spy', 470),
  Genre.theme('Zombies', 12377),
  Genre.theme('Vampires', 3133),
  Genre.theme('Space', 9882),
  Genre.theme('Dystopia', 4565),
  Genre.theme('Post-apocalyptic', 4458),
  Genre.theme('Martial arts', 779),
  Genre.theme('True story', 9672),
  Genre.theme('Coming of age', 10683),
  Genre.theme('High school', 6270),
  Genre.theme('Detective', 703),
  Genre.theme('Serial killer', 10714),
  Genre.theme('Survival', 10349),
  Genre.theme('Revenge', 9748),
  Genre.theme('Sports', 6075),
  Genre.theme('Magic', 2343),
  Genre.theme('Christmas', 207317),
];

enum ReleasePeriod {
  pastYear('Past year'),
  pastFiveYears('Past 5 years'),
  y2020('2020s', 2020, 2029),
  y2010('2010s', 2010, 2019),
  y2000('2000s', 2000, 2009),
  y1990('1990s', 1990, 1999),
  y1980('1980s', 1980, 1989),
  older('Before 1980', null, 1979);

  final String label;
  final int? _fromYear;
  final int? _toYear;
  const ReleasePeriod(this.label, [this._fromYear, this._toYear]);

  /// First and last day (yyyy-MM-dd), never later than [now].
  ({String? from, String to}) range(DateTime now) {
    final today = isoDay(now);
    final to = _toYear == null ? today : '$_toYear-12-31';
    return (
      from: switch (this) {
        pastYear => isoDay(DateTime(now.year - 1, now.month, now.day)),
        pastFiveYears => isoDay(DateTime(now.year - 5, now.month, now.day)),
        _ => _fromYear == null ? null : '$_fromYear-01-01',
      },
      to: to.compareTo(today) > 0 ? today : to,
    );
  }
}

/// Movie length. TMDB rarely knows the episode length of newer shows.
enum MovieLength {
  short('Under 90 min', 1, 89),
  medium('90–120 min', 90, 120),
  long('Over 2 hours', 121, null);

  final String label;
  final int min;
  final int? max;
  const MovieLength(this.label, this.min, this.max);

  bool contains(int minutes) =>
      minutes >= min && (max == null || minutes <= max!);
}

enum TitleSort {
  popular('Popular'),
  topRated('Top rated'),
  newest('Newest'),
  mostVoted('Most voted');

  final String label;
  const TitleSort(this.label);
}

const Map<String, String> browseLanguages = {
  'en': 'English',
  'hi': 'Hindi',
  'ko': 'Korean',
  'ja': 'Japanese',
  'es': 'Spanish',
  'fr': 'French',
  'ta': 'Tamil',
  'te': 'Telugu',
  'ml': 'Malayalam',
  'zh': 'Chinese',
  'de': 'German',
  'it': 'Italian',
  'pt': 'Portuguese',
  'tr': 'Turkish',
  'th': 'Thai',
};

const List<int> ratingSteps = [6, 7, 8];

String isoDay(DateTime d) => d.toIso8601String().substring(0, 10);

/// What to look for, with or without a search text. Immutable.
@immutable
class TitleFilters {
  /// Null for movies and shows.
  final ContentType? type;
  final Set<Genre> genres;

  /// Titles need only one of [genres] instead of all of them.
  final bool matchAny;
  final ReleasePeriod? period;
  final int? minRating;

  /// Only used when [type] is movie.
  final MovieLength? length;

  /// Ignored when [anime] is set.
  final String? language;
  final TitleSort sort;
  final bool anime;

  const TitleFilters({
    this.type,
    this.genres = const {},
    this.matchAny = false,
    this.period,
    this.minRating,
    this.length,
    this.language,
    this.sort = TitleSort.popular,
    this.anime = false,
  });

  /// Functions so that a value can also be set to null.
  TitleFilters copyWith({
    ContentType? Function()? type,
    Set<Genre>? genres,
    bool? matchAny,
    ReleasePeriod? Function()? period,
    int? Function()? minRating,
    MovieLength? Function()? length,
    String? Function()? language,
    TitleSort? sort,
    bool? anime,
  }) {
    final newType = type == null ? this.type : type();
    return TitleFilters(
      type: newType,
      // Drop what the new type does not have, so no hidden filter remains.
      genres: {
        for (final g in genres ?? this.genres)
          if (newType == null || g.of(newType) != null) g,
      },
      matchAny: matchAny ?? this.matchAny,
      period: period == null ? this.period : period(),
      minRating: minRating == null ? this.minRating : minRating(),
      length: newType != ContentType.movie
          ? null
          : length == null
              ? this.length
              : length(),
      language: language == null ? this.language : language(),
      sort: sort ?? this.sort,
      anime: anime ?? this.anime,
    );
  }

  TitleFilters toggleGenre(Genre genre) => copyWith(
      genres: genres.contains(genre)
          ? genres.difference({genre})
          : {...genres, genre});

  /// No filters, but still anime only if it was.
  TitleFilters cleared() => TitleFilters(anime: anime);

  String? get effectiveLanguage => anime ? animeLanguage : language;

  /// Filters in use, not counting [anime], which has its own switch.
  int get count =>
      genres.length +
      (type != null ? 1 : 0) +
      (period != null ? 1 : 0) +
      (minRating != null ? 1 : 0) +
      (length != null ? 1 : 0) +
      (language != null && !anime ? 1 : 0) +
      (sort != TitleSort.popular ? 1 : 0);

  List<ContentType> get types => type == null ? ContentType.values : [type!];

  /// The `/discover` queries that together find every match of one type;
  /// several when TMDB cannot express "any of" in one.
  List<Map<String, String>> discoverQueries(ContentType type, DateTime now) {
    final wanted = [
      for (final g in genres)
        if (g.of(type) case final query?) query,
    ];
    if (genres.isNotEmpty &&
        (wanted.isEmpty || (!matchAny && wanted.length < genres.length))) {
      return const [];
    }
    if (!matchAny || wanted.length < 2) {
      return [
        _query(type, now, genres: {
          for (final q in wanted) ...q.ids
        }, keywords: {
          for (final q in wanted)
            if (q.keyword case final k?) k
        }),
      ];
    }
    final plain = wanted.every((q) => q.ids.length == 1 && q.keyword == null);
    if (plain && !anime) {
      return [
        _query(type, now,
            genres: {for (final q in wanted) ...q.ids}, separator: '|'),
      ];
    }
    return [
      for (final q in wanted)
        _query(type, now,
            genres: q.ids.toSet(), keywords: {if (q.keyword case final k?) k}),
    ];
  }

  Map<String, String> _query(
    ContentType type,
    DateTime now, {
    required Set<int> genres,
    Set<int> keywords = const {},
    String separator = ',',
  }) {
    final tv = type == ContentType.tv;
    final released = tv ? 'first_air_date' : 'primary_release_date';
    final range = period?.range(now);
    final ids = {if (anime) animationGenreId, ...genres};
    // Raw TMDB charts are full of obscure titles with a handful of votes.
    final minVotes = sort == TitleSort.topRated
        ? 200
        : anime && this.genres.isEmpty && sort == TitleSort.popular
            ? 300
            : minRating != null
                ? 50
                : 10;
    final unwanted = [
      if (tv && this.genres.isEmpty)
        if (anime) ...[10762, 10751] else ...[10763, 10767],
    ];
    return {
      'language': 'en-US',
      'include_adult': 'false',
      'sort_by': switch (sort) {
        TitleSort.popular => 'popularity.desc',
        TitleSort.topRated => 'vote_average.desc',
        TitleSort.newest => '$released.desc',
        TitleSort.mostVoted => 'vote_count.desc',
      },
      '$released.lte': range?.to ?? isoDay(now),
      if (range?.from case final from?) '$released.gte': from,
      'vote_count.gte': '$minVotes',
      if (minRating != null) 'vote_average.gte': '$minRating',
      if (effectiveLanguage case final code?) 'with_original_language': code,
      if (ids.isNotEmpty) 'with_genres': ids.join(separator),
      if (keywords.isNotEmpty) 'with_keywords': keywords.join(','),
      if (unwanted.isNotEmpty) 'without_genres': unwanted.join('|'),
      if (!tv && length != null) ...{
        'with_runtime.gte': '${length!.min}',
        if (length!.max case final max?) 'with_runtime.lte': '$max',
      },
    };
  }

  /// Whether [matches] needs the title's keywords or runtime, which TMDB
  /// leaves out of search results.
  bool needsDetails(ContentType type) =>
      (type == ContentType.movie && length != null) ||
      genres.any((g) => g.of(type)?.keyword != null);

  /// Applies the filters to a TMDB search result. Without [details] the
  /// checks that need them are skipped.
  bool matches(
    Map<String, dynamic> item,
    ContentType type,
    DateTime now, {
    ({Set<int> keywords, int? runtime})? details,
  }) {
    if (this.type != null && this.type != type) return false;
    final date =
        item[type == ContentType.movie ? 'release_date' : 'first_air_date']
            as String?;
    if (date == null || date.isEmpty) return false;
    final range = period?.range(now);
    if (date.compareTo(range?.to ?? isoDay(now)) > 0) return false;
    if (range?.from != null && date.compareTo(range!.from!) < 0) return false;
    if (minRating != null &&
        ((item['vote_average'] as num?) ?? 0) < minRating!) {
      return false;
    }
    final wantedLanguage = effectiveLanguage;
    if (wantedLanguage != null && item['original_language'] != wantedLanguage) {
      return false;
    }
    final ids = {...(item['genre_ids'] as List? ?? const []).cast<int>()};
    if (anime && !ids.contains(animationGenreId)) return false;
    if (details != null && type == ContentType.movie && length != null) {
      if (!length!.contains(details.runtime ?? 0)) return false;
    }
    if (genres.isEmpty) return true;
    bool has(Genre g) {
      final query = g.of(type);
      return query != null &&
          ids.containsAll(query.ids) &&
          (query.keyword == null ||
              details == null ||
              details.keywords.contains(query.keyword));
    }

    return matchAny ? genres.any(has) : genres.every(has);
  }

  /// Orders TMDB results like `/discover` does for [sort].
  int compare(Map<String, dynamic> a, Map<String, dynamic> b) {
    if (sort == TitleSort.newest) {
      String date(Map<String, dynamic> i) =>
          (i['release_date'] ?? i['first_air_date'] ?? '') as String;
      return date(b).compareTo(date(a));
    }
    final field = switch (sort) {
      TitleSort.topRated => 'vote_average',
      TitleSort.mostVoted => 'vote_count',
      _ => 'popularity',
    };
    return ((b[field] as num?) ?? 0).compareTo((a[field] as num?) ?? 0);
  }

  @override
  bool operator ==(Object other) =>
      other is TitleFilters &&
      other.type == type &&
      setEquals(other.genres, genres) &&
      other.matchAny == matchAny &&
      other.period == period &&
      other.minRating == minRating &&
      other.length == length &&
      other.language == language &&
      other.sort == sort &&
      other.anime == anime;

  @override
  int get hashCode => Object.hash(type, Object.hashAllUnordered(genres),
      matchAny, period, minRating, length, language, sort, anime);
}
