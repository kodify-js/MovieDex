/**
 * Rive Stream Provider
 * 
 * Handles video stream extraction from Rive:
 * - Stream source detection
 * - Quality options parsing
 * - Direct link extraction
 * - Error handling
 * 
 * Part of MovieDex - MIT Licensed
 * Copyright (c) 2024 MovieDex Contributors
 */

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:moviedex/api/class/source_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/class/subtitle_class.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/services/hls_parser.dart';
import 'package:moviedex/services/proxy_service.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:video_player/video_player.dart';

/// Handles stream extraction from Rive provider
class Rive implements Provider {
  static const _apiHost = 'scrapper.rivestream.app';
  static const _fallbackProxy = 'https://proxy.cors.dev/';

  static Future<http.Response> requestApi(
    String path, {
    Map<String, String>? query,
    required Duration timeout,
  }) async {
    final target = Uri.https(_apiHost, path, query);
    final proxy = ProxyService.instance.proxyWithFallback(_fallbackProxy);
    if (proxy == null || proxy.isEmpty) {
      return http.get(target).timeout(timeout);
    }

    const directTimeout = Duration(seconds: 5);
    try {
      return await http.get(target).timeout(directTimeout);
    } on http.ClientException {
      print('[Rive] $path connection failed. Retrying through the relay.');
    } on TimeoutException {
      print('[Rive] $path timed out. Retrying through the relay.');
    }

    final relay = Uri.parse('$proxy${Uri.encodeComponent(target.toString())}');
    return http.get(relay).timeout(timeout);
  }

  final int id;
  final String type;
  final int? episodeNumber;
  final int? seasonNumber;
  final String? name;
  bool isError = false;

  Rive(
      {required this.id,
      required this.type,
      this.episodeNumber,
      this.seasonNumber,
      this.name = 'Rive'});

  /// Fetches available streams for content
  Future<List<StreamClass>> getStream() async {
    try {
      final response = await requestApi(
        '/api/provider',
        query: {
          'provider': '$name',
          'id': '$id',
          if (type != ContentType.movie.value) ...{
            'season': '$seasonNumber',
            'episode': '$episodeNumber',
          },
        },
        timeout: const Duration(seconds: 15),
      );
      isError = response.statusCode != 200;
      if (isError) return [];
      final body = response.body;
      final data = await _parseStreams(body);
      return data;
    } catch (e) {
      isError = true;
      return [];
    }
  }

  Future<List<StreamClass>> _parseStreams(String body) async {
    try {
      final List<StreamClass> streams = [];
      final List<SourceClass> sources = [];
      final List<SubtitleClass> subtitles = [];
      VideoFormat? defaultFormat;
      final document = jsonDecode(body)['data'];
      if (document == null) {
        throw Exception("No data found in Rive response");
      }
      for (final subtitle in document['captions'] ?? []) {
        subtitles.add(SubtitleClass(
          language: subtitle['label'],
          url: subtitle['file'],
          label: subtitle['label'],
        ));
      }
      for (final source in document['sources']) {
        final sourceUrl = source['url'];
        if (sourceUrl is! String) continue;
        final uri = Uri.tryParse(sourceUrl);
        if (uri == null) continue;
        final target = uri.host == 'cors.corsflix.net' && uri.path == '/m3u8'
            ? uri.queryParameters['url']
            : null;
        final url = target == null || target.isEmpty ? sourceUrl : target;
        final playbackUri = Uri.tryParse(url);
        if (playbackUri == null ||
            (playbackUri.scheme != 'http' && playbackUri.scheme != 'https') ||
            playbackUri.host.isEmpty) {
          continue;
        }
        int qualityValue;
        try {
          qualityValue =
              int.parse(source['quality'].toString().replaceAll('p', ''));
        } catch (e) {
          qualityValue = 0;
        }
        final headers = _requestHeaders(source['headers'], uri);
        final format = source['format'] == 'hls' ||
                playbackUri.path.toLowerCase().endsWith('.m3u8')
            ? VideoFormat.hls
            : VideoFormat.other;
        if (qualityValue == 0) {
          streams.add(StreamClass(
            language: source['quality'].toString(),
            url: url,
            sources: format == VideoFormat.hls
                ? await _getSources(url, headers)
                : [],
            baseUrl: headers['referer'],
            requestHeaders: headers,
            subtitles: subtitles,
            formatHint: format,
          ));
        } else {
          defaultFormat ??= format;
          sources.add(SourceClass(
            quality: source['quality'].toString(),
            url: url,
            requestHeaders: headers,
          ));
        }
      }
      if (sources.isNotEmpty) {
        streams.add(StreamClass(
          language: 'Original',
          url: sources.first.url,
          sources: sources,
          baseUrl: sources.first.requestHeaders?['referer'],
          requestHeaders: sources.first.requestHeaders,
          subtitles: subtitles,
          formatHint: defaultFormat,
        ));
      }

      return streams;
    } catch (e) {
      print("Error parsing Rive streams: $e");
      throw Exception("Failed to parse Rive streams: ${e.toString()}");
    }
  }

  Map<String, String> _requestHeaders(Object? sourceHeaders, Uri uri) {
    final headers = <String, String>{};
    for (final metadata in [uri.queryParameters['headers'], sourceHeaders]) {
      Object? values = metadata;
      if (metadata is String) {
        try {
          values = jsonDecode(metadata);
        } on FormatException {
          continue;
        }
      }
      if (values is! Map) continue;
      for (final entry in values.entries) {
        final name = entry.key.toString().toLowerCase();
        final value = entry.value;
        if (const {'referer', 'origin', 'user-agent'}.contains(name) &&
            value is String &&
            value.trim().isNotEmpty &&
            !value.contains(RegExp(r'[\r\n]'))) {
          headers[name] = value;
        }
      }
    }
    headers.putIfAbsent('referer', () => 'https://rivestream.app');
    final referer = Uri.tryParse(headers['referer']!);
    if (referer != null &&
        (referer.scheme == 'https' || referer.scheme == 'http') &&
        referer.host.isNotEmpty) {
      headers.putIfAbsent('origin', () => referer.origin);
    }
    return headers;
  }

  Future<List<SourceClass>> _getSources(
      String url, Map<String, String> headers) async {
    try {
      final response = await http.get(Uri.parse(url), headers: {
        'user-agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/58.0.3029.110 Safari/537.3',
        'Accept': '*/*',
        ...headers,
      }).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        return [];
      }
      final variants = HlsParser.parseVariants(response.body, url);
      if (variants.isNotEmpty) {
        return [
          for (final variant in variants)
            SourceClass(
              quality: variant.height > 0 ? '${variant.height}p' : 'Auto',
              url: variant.url,
            ),
        ];
      }
      if (response.body.contains('#EXTINF:')) {
        return [SourceClass(quality: 'auto', url: url)];
      }
      final qualities = _parseQualities(response.body, url);
      if (qualities.isEmpty) {
        return [];
      }
      return qualities;
    } catch (e) {
      return [];
    }
  }

  List<SourceClass> _parseQualities(String body, String url) {
    try {
      final data = body.split("./");
      List<SourceClass> result =
          data.where((url) => url.contains(".m3u8")).map((link) {
        return SourceClass(
            quality: link.split("/")[0],
            url: '${url.split('/index.m3u8')[0]}/${link.split('\n')[0]}');
      }).toList();
      print(result);
      print(result.isEmpty);
      if (result.isEmpty) {
        result = body
            .split("RESOLUTION=")
            .where((url) => url.contains("stream/"))
            .map((link) {
          final quality = link.split("\n")[0].split("x")[1];
          final streamUrl = link.split("\n")[1].trim();
          print("${url.split('/index.m3u8')[0]}$streamUrl");
          return SourceClass(
              quality: quality,
              url: '${url.split('/index.m3u8')[0]}$streamUrl');
        }).toList();
      }
      isError = false;
      return result;
    } catch (e) {
      isError = true;
      throw Exception("Failed to load video: ${e.toString()}");
    }
  }
}
