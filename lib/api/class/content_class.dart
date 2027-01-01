import 'package:hive/hive.dart';
import 'package:moviedex/utils/utils.dart';

part 'content_class.g.dart';

@HiveType(typeId: 2)
class Contentclass {
  @HiveField(0)
  final int id;

  @HiveField(1)
  final String backdrop;

  @HiveField(2)
  final String title;

  @HiveField(3)
  final String language;

  @HiveField(4)
  final List<dynamic> genres;

  @HiveField(5)
  final String type;

  @HiveField(6)
  final String description;

  @HiveField(7)
  final String poster;

  @HiveField(8)
  String? logoPath;

  @HiveField(9)
  double? rating;

  @HiveField(10)
  List<Season>? seasons;

  @HiveField(11)
  String? releaseDate;

  Contentclass({
    required this.id,
    required this.backdrop,
    required this.title,
    required this.language,
    required this.genres,
    required this.type,
    required this.description,
    required this.poster,
    this.logoPath,
    this.rating,
    this.seasons,
    this.releaseDate,
  });

  /// TMDB has no anime type: anime is Animation made in Japanese.
  bool get isAnime => genres.contains('Animation') && language == animeLanguage;

  /// Release year of the movie, or of [season] for a show.
  int? releaseYear({int? season}) {
    var date = season == null || season == 1 ? releaseDate : null;
    for (final item in seasons ?? const <Season>[]) {
      if (item.season == season) date = item.airDate ?? date;
    }
    return DateTime.tryParse(date ?? '')?.year;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'backdrop': backdrop,
      'title': title,
      'language': language,
      'genres': genres,
      'type': type,
      'description': description,
      'poster': poster,
      'logoPath': logoPath,
      'rating': rating,
      'seasons': seasons?.map((s) => s.toJson()).toList(),
      'releaseDate': releaseDate,
    };
  }

  /// Rebuilds content stored by [toJson] in the Hive cache, where nested maps
  /// lose their key types.
  factory Contentclass.fromCache(Map<dynamic, dynamic> data) {
    final seasons = data['seasons'] as List?;
    return Contentclass(
      id: data['id'],
      backdrop: data['backdrop'],
      title: data['title'],
      language: data['language'],
      genres: List<String>.from(data['genres'] ?? []),
      type: data['type'],
      description: data['description'],
      poster: data['poster'],
      logoPath: data['logoPath'],
      rating: (data['rating'] as num?)?.toDouble(),
      releaseDate: data['releaseDate'],
      seasons: seasons == null
          ? null
          : [
              for (final s in seasons)
                Season(
                    id: s['id'], season: s['season'], airDate: s['airDate']),
            ],
    );
  }

  factory Contentclass.fromJson(Map<String, dynamic> json) {
    return Contentclass(
      id: json['id'] as int,
      title: json['title'] as String,
      poster: json['poster'] as String,
      type: json['type'] as String,
      description: json['description'] as String,
      language: json['language'] as String,
      genres: List<dynamic>.from(json['genres']),
      rating: json['rating'] as double?,
      backdrop: json['backdrop'] as String,
      logoPath: json['logoPath'] as String?,
      seasons: (json['seasons'] as List<dynamic>?)
          ?.map((e) => Season.fromJson(e as Map<String, dynamic>))
          .toList(),
      releaseDate: json['releaseDate'] as String?,
    );
  }
}

@HiveType(typeId: 3)
class Season {
  @HiveField(0)
  final int id;

  @HiveField(1)
  final int season;

  @HiveField(2)
  final String? airDate;

  Season({
    required this.id,
    required this.season,
    this.airDate,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'season': season,
      'airDate': airDate,
    };
  }

  factory Season.fromJson(Map<String, dynamic> json) {
    return Season(
      id: json['id'] as int,
      season: json['season'] as int,
      airDate: json['airDate'] as String?,
    );
  }
}
