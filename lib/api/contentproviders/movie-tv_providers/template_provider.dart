/// Template for a movie/TV stream provider.
///
/// To add a provider:
/// 1. Copy this file and rename [TemplateProvider].
/// 2. Set [_host] and the default [name].
/// 3. Adapt [_buildUri] and [_parseStreams] to the provider's API.
/// 4. Add an instance to `ContentProvider.providers` in `contentprovider.dart`.
///
/// This template is not registered, so the app never calls it.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:moviedex/api/class/source_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/class/subtitle_class.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:video_player/video_player.dart';

class TemplateProvider implements Provider {
  // TODO: Set the provider's host.
  static const _host = 'provider.example';

  /// TMDB id of the movie or show.
  final int id;

  /// A [ContentType] value.
  final String type;

  /// Set for TV shows only.
  final int? seasonNumber;
  final int? episodeNumber;

  /// Server name shown to the user.
  @override
  final String? name;

  TemplateProvider({
    required this.id,
    required this.type,
    this.seasonNumber,
    this.episodeNumber,
    this.name = 'Template',
  });

  /// Returns the available streams, or an empty list if the provider fails.
  @override
  Future<List<StreamClass>> getStream() async {
    try {
      final response =
          await http.get(_buildUri()).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw StateError('HTTP ${response.statusCode}');
      }
      return _parseStreams(response.body);
    } catch (e) {
      print('[$name] Could not load streams: $e');
      return [];
    }
  }

  // TODO: Match the provider's URL format.
  Uri _buildUri() {
    final path = type == ContentType.movie.value
        ? '/movie/$id'
        : '/tv/$id/$seasonNumber/$episodeNumber';
    return Uri.https(_host, path);
  }

  // TODO: Match the provider's response. This example expects:
  // {
  //   "sources": [{"quality": "1080", "url": "https://.../index.m3u8"}],
  //   "subtitles": [{"label": "English", "url": "https://.../en.vtt"}]
  // }
  List<StreamClass> _parseStreams(String body) {
    final data = jsonDecode(body) as Map<String, dynamic>;
    final sources = [
      for (final source in data['sources'] as List? ?? [])
        SourceClass(
          quality: '${source['quality']}',
          url: source['url'] as String,
        ),
    ];
    if (sources.isEmpty) return [];

    return [
      StreamClass(
        language: 'original',
        url: sources.first.url,
        sources: sources,
        subtitles: [
          for (final subtitle in data['subtitles'] as List? ?? [])
            SubtitleClass(
              language: subtitle['label'] as String,
              label: subtitle['label'] as String,
              url: subtitle['url'] as String,
            ),
        ],
        // Sent as the origin and referer headers during playback.
        baseUrl: 'https://$_host',
        // TODO: Change this if the provider does not serve HLS.
        formatHint: VideoFormat.hls,
      ),
    ];
  }
}
