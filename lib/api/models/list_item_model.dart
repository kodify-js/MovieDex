import 'package:hive/hive.dart';

part 'list_item_model.g.dart';

@HiveType(typeId: 5)
class ListItem extends HiveObject {
  @HiveField(0)
  final int contentId;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final String poster;

  @HiveField(3)
  final String type;

  @HiveField(4)
  final DateTime addedAt;

  @HiveField(5)
  final int? season;

  @HiveField(6)
  final int? episode;

  @HiveField(7)
  final int? positionMs;

  @HiveField(8)
  final int? durationMs;

  ListItem({
    required this.contentId,
    required this.title,
    required this.poster,
    required this.type,
    required this.addedAt,
    this.season,
    this.episode,
    this.positionMs,
    this.durationMs,
  });

  double? get watchedFraction {
    final position = positionMs;
    final duration = durationMs;
    if (position == null || duration == null || duration <= 0) return null;
    return (position / duration).clamp(0.0, 1.0);
  }

  bool get isFinished => (watchedFraction ?? 0) >= 0.95;

  Map<String, dynamic> toJson() {
    return {
      'content_id': contentId,
      'title': title,
      'poster': poster,
      'type': type,
      'added_at': addedAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toProgressJson() => {
        ...toJson(),
        'added_at': addedAt.toUtc().toIso8601String(),
        if (season != null) 'season': season,
        if (episode != null) 'episode': episode,
        'position_ms': positionMs,
        'duration_ms': durationMs,
      };

  factory ListItem.fromJson(Map<String, dynamic> json) {
    return ListItem(
      contentId: json['content_id'],
      title: json['title'],
      poster: json['poster'],
      type: json['type'],
      addedAt: DateTime.parse(json['added_at']),
      season: json['season'] as int?,
      episode: json['episode'] as int?,
      positionMs: json['position_ms'] as int?,
      durationMs: json['duration_ms'] as int?,
    );
  }
}
