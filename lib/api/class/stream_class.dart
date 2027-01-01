import 'package:moviedex/api/class/source_class.dart';
import 'package:moviedex/api/class/subtitle_class.dart';
import 'package:video_player/video_player.dart';

class StreamClass {
  String language;
  final List<SourceClass> sources;
  final String url;
  final bool isError;
  final List<SubtitleClass>? subtitles;
  final List? animeEpisodes;
  final String? baseUrl;
  final VideoFormat? formatHint;
  final Map<String, String>? requestHeaders;
  StreamClass(
      {required this.language,
      required this.url,
      this.isError = false,
      required this.sources,
      this.subtitles,
      this.animeEpisodes,
      this.baseUrl,
      this.formatHint,
      this.requestHeaders});

  Map<String, String> headersFor(String playbackUrl) {
    if (playbackUrl != url) {
      for (final source in sources) {
        if (source.url == playbackUrl && source.requestHeaders != null) {
          return source.requestHeaders!;
        }
      }
    }
    final base = baseUrl;
    return requestHeaders ??
        {
          if (base != null && base.isNotEmpty) ...{
            'origin':
                base.endsWith('/') ? base.substring(0, base.length - 1) : base,
            'referer': base.endsWith('/') ? base : '$base/',
          },
        };
  }
}
