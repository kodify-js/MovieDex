// MovieDex - Web/iframe embed servers
//
// Embed servers are third-party web players addressed by TMDB id. They are
// used by the web (embed) player as an alternative to native stream
// extraction. Hosts change often, so every entry is just a URL template and
// users can add their own template in Settings › Playback.
//
// Template placeholders:
//   {id}       TMDB id
//   {type}     "movie" or "tv"
//   {season}   season number (tv only, defaults to 1)
//   {episode}  episode number (tv only, defaults to 1)
//
// Part of MovieDex - MIT Licensed

import 'package:moviedex/services/settings_service.dart';

class EmbedServer {
  /// Stable id stored in settings.
  final String id;
  final String name;
  final String movieTemplate;
  final String tvTemplate;

  const EmbedServer({
    required this.id,
    required this.name,
    required this.movieTemplate,
    required this.tvTemplate,
  });

  /// Builds the embed URL for a movie or an episode.
  String buildUrl({
    required int tmdbId,
    required String type,
    int? season,
    int? episode,
  }) {
    final isTv = type == 'tv';
    final template = isTv ? tvTemplate : movieTemplate;
    return template
        .replaceAll('{id}', '$tmdbId')
        .replaceAll('{type}', isTv ? 'tv' : 'movie')
        .replaceAll('{season}', '${season ?? 1}')
        .replaceAll('{episode}', '${episode ?? 1}');
  }

  /// Host of this server (used to keep navigation inside the player).
  String get host {
    try {
      return Uri.parse(movieTemplate.replaceAll(RegExp(r'\{[a-z]+\}'), '0'))
          .host;
    } catch (_) {
      return '';
    }
  }
}

class EmbedServers {
  EmbedServers._();

  static const String customId = 'custom';
  static const String customTemplateKey = 'customEmbedTemplate';

  static const List<EmbedServer> builtIn = [
    EmbedServer(
      id: 'vidsrc_xyz',
      name: 'VidSrc',
      movieTemplate: 'https://vidsrc.xyz/embed/movie?tmdb={id}',
      tvTemplate:
          'https://vidsrc.xyz/embed/tv?tmdb={id}&season={season}&episode={episode}',
    ),
    EmbedServer(
      id: 'vidsrc_cc',
      name: 'VidSrc CC',
      movieTemplate: 'https://vidsrc.cc/v2/embed/movie/{id}',
      tvTemplate: 'https://vidsrc.cc/v2/embed/tv/{id}/{season}/{episode}',
    ),
    EmbedServer(
      id: 'vidlink',
      name: 'VidLink',
      movieTemplate: 'https://vidlink.pro/movie/{id}',
      tvTemplate: 'https://vidlink.pro/tv/{id}/{season}/{episode}',
    ),
    EmbedServer(
      id: 'autoembed',
      name: 'AutoEmbed',
      movieTemplate: 'https://player.autoembed.cc/embed/movie/{id}',
      tvTemplate:
          'https://player.autoembed.cc/embed/tv/{id}/{season}/{episode}',
    ),
    EmbedServer(
      id: 'embed_su',
      name: 'Embed.su',
      movieTemplate: 'https://embed.su/embed/movie/{id}',
      tvTemplate: 'https://embed.su/embed/tv/{id}/{season}/{episode}',
    ),
    EmbedServer(
      id: 'twoembed',
      name: '2Embed',
      movieTemplate: 'https://www.2embed.cc/embed/{id}',
      tvTemplate: 'https://www.2embed.cc/embedtv/{id}&s={season}&e={episode}',
    ),
    EmbedServer(
      id: 'multiembed',
      name: 'MultiEmbed',
      movieTemplate: 'https://multiembed.mov/?video_id={id}&tmdb=1',
      tvTemplate:
          'https://multiembed.mov/?video_id={id}&tmdb=1&s={season}&e={episode}',
    ),
  ];

  /// User defined template from settings, or null.
  static EmbedServer? get custom {
    final template = SettingsService.instance.customEmbedTemplate.trim();
    if (template.isEmpty || !template.startsWith('http')) return null;
    return EmbedServer(
      id: customId,
      name: 'Custom',
      movieTemplate: template,
      tvTemplate: template,
    );
  }

  /// All servers, custom first when configured.
  static List<EmbedServer> get all => [
        if (custom != null) custom!,
        ...builtIn,
      ];

  static EmbedServer byId(String? id) {
    final servers = all;
    return servers.firstWhere((s) => s.id == id,
        orElse: () => servers.first);
  }

  /// The server chosen in Settings › Playback (or the first one).
  static EmbedServer get preferred =>
      byId(SettingsService.instance.defaultEmbedServer);
}
