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

/// How a player is told where to start.
enum EmbedResume {
  /// With [EmbedServer.startParam] in the URL.
  url,

  /// With a `vidrift:resume` message.
  message,

  /// It has no option for it, so its video is moved.
  video,
}

class EmbedServer {
  /// Stable id stored in settings.
  final String id;
  final String name;
  final String movieTemplate;
  final String tvTemplate;

  /// Shown below the name in Settings.
  final String? description;

  /// Query parameters that fit the player into the app.
  final Map<String, String> params;

  /// Extra parameters for episodes, by whether the next one should autoplay.
  final Map<String, String> autoNextParams;
  final Map<String, String> noAutoNextParams;

  /// Query parameter for the accent color, as RRGGBB.
  final String? accentParam;

  /// CSS variables holding the accent, for players without [accentParam].
  final List<String> accentVariables;

  final EmbedResume resume;

  /// Query parameter for the start position in seconds ([EmbedResume.url]).
  final String? startParam;

  /// Whether the player moves on to the next episode by itself.
  final bool playsNextEpisode;

  const EmbedServer({
    required this.id,
    required this.name,
    required this.movieTemplate,
    required this.tvTemplate,
    this.description,
    this.params = const {},
    this.autoNextParams = const {},
    this.noAutoNextParams = const {},
    this.accentParam,
    this.accentVariables = const [],
    this.resume = EmbedResume.video,
    this.startParam,
    this.playsNextEpisode = false,
  });

  /// Builds the embed URL for a movie or an episode.
  String buildUrl({
    required int tmdbId,
    required String type,
    int? season,
    int? episode,
    String? accent,
    Duration? startAt,
    bool autoNext = true,
  }) {
    final isTv = type == 'tv';
    final template = isTv ? tvTemplate : movieTemplate;
    final url = template
        .replaceAll('{id}', '$tmdbId')
        .replaceAll('{type}', isTv ? 'tv' : 'movie')
        .replaceAll('{season}', '${season ?? 1}')
        .replaceAll('{episode}', '${episode ?? 1}');

    final seconds = startAt?.inSeconds ?? 0;
    final query = {
      ...params,
      if (isTv) ...autoNext ? autoNextParams : noAutoNextParams,
      if (accentParam != null && accent != null) accentParam!: accent,
      if (startParam != null && seconds > 0) startParam!: '$seconds',
    };
    if (query.isEmpty) return url;
    final uri = Uri.parse(url);
    return uri.replace(
        queryParameters: {...uri.queryParameters, ...query}).toString();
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
      id: 'vidrift',
      name: 'VidRift',
      description: 'Skips intros, many subtitles',
      movieTemplate: 'https://embed.vidrift.net/embed/movie/{id}',
      tvTemplate:
          'https://embed.vidrift.net/embed/tv/{id}/{season}/{episode}',
      // The app shows the title and is already fullscreen; casting and
      // picture in picture don't work in a WebView.
      params: {'hide': 'title,fullscreen,pip,cast'},
      autoNextParams: {'autonext': '1'},
      noAutoNextParams: {'autonext': '0'},
      accentParam: 'brandColor',
      resume: EmbedResume.message,
      playsNextEpisode: true,
    ),
    EmbedServer(
      id: 'vidy',
      name: 'Vidy',
      description: 'Simple player with an episode list',
      // vidy.st redirects to www.
      movieTemplate: 'https://www.vidy.st/movie/{id}',
      tvTemplate: 'https://www.vidy.st/tv/{id}/{season}/{episode}',
      params: {'autoplay': 'true'},
      autoNextParams: {
        'episodeSelector': 'true',
        'autoplayNextEpisode': 'true',
      },
      noAutoNextParams: {'episodeSelector': 'true'},
      accentParam: 'color',
      resume: EmbedResume.url,
      startParam: 'progress',
      playsNextEpisode: true,
    ),
    // Last, so not the default: it shows full-screen ads posing as robot checks.
    EmbedServer(
      id: 'vidzee',
      name: 'VidZee',
      description: 'Several servers, but intrusive ads',
      movieTemplate: 'https://player.vidzee.wtf/embed/movie/{id}',
      tvTemplate:
          'https://player.vidzee.wtf/embed/tv/{id}/{season}/{episode}',
      accentVariables: ['--primary', '--color-primary'],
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
      // Unknown player: leave moving on to it.
      playsNextEpisode: true,
    );
  }

  /// All servers, custom first when configured.
  static List<EmbedServer> get all => [
        if (custom != null) custom!,
        ...builtIn,
      ];

  /// Falls back to the first built-in server, for example when the saved one
  /// was removed from the app.
  static EmbedServer byId(String? id) =>
      all.firstWhere((s) => s.id == id, orElse: () => builtIn.first);

  /// The server chosen in Settings › Playback (or the first one).
  static EmbedServer get preferred =>
      byId(SettingsService.instance.defaultEmbedServer);
}
