import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/class/server_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/class/subtitle_class.dart';
import 'package:moviedex/api/contentproviders/anime_providers/shonen.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/components/content_player.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:http/http.dart' as http;
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/pages/embed_player_page.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:moviedex/widgets/player_waiting.dart';

class WatchPage extends StatefulWidget {
  final Contentclass data;
  final int? episodeNumber, seasonNumber;
  final String title;
  final ContentStore? storage;
  final int? providerIndex;
  final String? airDate;
  final bool resumeFromProgress;

  /// Where to start instead of the saved position.
  final Duration? startAt;
  const WatchPage({
    super.key,
    required this.data,
    this.episodeNumber,
    this.seasonNumber,
    required this.title,
    this.storage,
    this.airDate,
    this.resumeFromProgress = false,
    this.providerIndex = 0,
    this.startAt,
  });

  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> with WidgetsBindingObserver {
  TextEditingController textEditingController = TextEditingController();
  late ContentProvider contentProvider;
  int _providerIndex = 0;
  List<StreamClass> _stream = [];
  bool isError = false;
  List<Episode>? episodes;
  final Map<int, List<Episode>> _seasonEpisodes = {};
  Episode? _nextEpisode;
  Episode? _previousEpisode;
  bool isLoading = true;
  int? currentEpisodeNumber;
  int? currentSeasonNumber;
  ContentStore? storage;
  List<String> _addedSub = [];
  List<SubtitleClass>? subtitles;
  List<ServerClass> servers = [];

  /// Applies until the first video has started.
  late Duration? _startAt = widget.startAt;

  /// Server being asked for a stream.
  String? _tryingServer;

  /// Another player is taking over this page's place.
  bool _switching = false;

  void _showTrying(int index) {
    if (mounted && index < servers.length) {
      setState(() => _tryingServer = servers[index].name);
    }
  }

  void getStream() async {
    try {
      if (_providerIndex < 0 ||
          _providerIndex >= contentProvider.providers.length) {
        _markUnavailable();
        return;
      }
      if (servers[_providerIndex].status == ServerStatus.unavailable) {
        _providerIndex++;
        getStream();
        return;
      }
      _showTrying(_providerIndex);
      final provider = contentProvider.providers[_providerIndex];
      _stream = await provider.getStream();
      if (!mounted) return;
      _stream = _stream.where((element) => !element.isError).toList();
      if (_stream.isEmpty) {
        setState(() {
          if (_providerIndex < servers.length) {
            servers[_providerIndex].status = ServerStatus.unavailable;
          }
          _providerIndex++;
        });
        // Ends in _markUnavailable once every provider has been tried.
        getStream();
      } else {
        setState(() {
          if (_providerIndex < servers.length) {
            servers[_providerIndex].status = ServerStatus.active;
          }

          if (_stream.first.subtitles != null &&
              _stream.first.subtitles!.isNotEmpty) {
            subtitles = _stream.first.subtitles;
          } else {
            getSubtitles(
                episode: contentProvider.episodeNumber,
                season: contentProvider.seasonNumber);
          }
          isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Stream lookup failed: $e');
      _markUnavailable();
    }
  }

  /// Keeps the player open on the artwork and says so in a toast.
  void _markUnavailable() {
    if (!mounted) return;
    setState(() {
      isLoading = false;
      isError = true;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text('${widget.data.title} is not available right now')));
  }

  /// Starts the lookup again from the first provider.
  void _retry() {
    setState(() {
      isError = false;
      isLoading = true;
      _stream = [];
      _providerIndex = 0;
    });
    _start();
  }

  void getSubtitles({int? id, int? episode, int? season}) async {
    final requestedEpisode = currentEpisodeNumber;
    final requestedSeason = currentSeasonNumber;
    try {
      final api = new Api();
      final imdbId = await api.getExternalIds(
          id: id ?? widget.data.id, type: widget.data.type);
      if (imdbId.isEmpty) {
        throw Exception("No IMDB ID found for this content");
      }
      final data = await http.get(Uri.parse(widget.data.type ==
              ContentType.tv.value
          ? 'https://hilarious-rugelach-6767a8.netlify.app/?destination=https%3A%2F%2Frest.opensubtitles.org%2Fsearch%2Fepisode-${episode ?? widget.episodeNumber}%2Fimdbid-${imdbId.replaceAll("tt", "")}%2Fseason-${season ?? widget.seasonNumber}'
          : 'https://hilarious-rugelach-6767a8.netlify.app/?destination=https%3A%2F%2Frest.opensubtitles.org%2Fsearch%2Fimdbid-${imdbId.replaceAll("tt", "")}'));
      final response = jsonDecode(data.body);
      if (!mounted ||
          currentEpisodeNumber != requestedEpisode ||
          currentSeasonNumber != requestedSeason) return;
      setState(() {
        subtitles = (response as List)
            .where((e) => !_addedSub.contains(e['LanguageName']))
            .where((e) => e['SubFormat'] == 'srt')
            .map((e) {
          _addedSub.add(e['LanguageName']);
          return SubtitleClass(
              language: e['SubLanguageID'],
              url: e['SubDownloadLink'].split(".gz")[0],
              label: e['LanguageName']);
        }).toList();
      });
    } catch (e) {
      debugPrint('Could not load subtitles: $e');
    }
  }

  Future<void> _loadContentProvider() async {
    contentProvider = ContentProvider(
      title: widget.data.title,
      id: widget.data.id,
      type: widget.data.type,
      episodeNumber: currentEpisodeNumber,
      seasonNumber: currentSeasonNumber,
      airDate: widget.airDate,
      animeEpisode: [],
      isAnime: widget.data.isAnime,
      year: widget.data.releaseYear(season: currentSeasonNumber),
      releaseDate: widget.data.releaseDate,
    );
    await contentProvider.loadRiveProviders();
    // Initialize servers from content provider
    servers = contentProvider.providers
        .map((provider) => ServerClass(name: provider.name ?? 'Rive'))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    // Register as lifecycle observer
    WidgetsBinding.instance.addObserver(this);

    final isTv = widget.data.type == ContentType.tv.value;
    currentEpisodeNumber = isTv ? widget.episodeNumber ?? 1 : null;
    currentSeasonNumber = isTv ? widget.seasonNumber ?? 1 : null;

    // Use provided storage or create new one
    storage = widget.storage;
    if (storage == null || !storage!.isOpen) {
      _initStorage();
    }

    if (isTv) {
      _loadEpisodes();
    }

    // Set full immersive mode with improved reliability
    _setImmersiveMode();

    _start();
  }

  Future<void> _start() async {
    _tryingServer = null;
    try {
      await _loadContentProvider();
      if (!mounted) return;
      await _loadPreferredServer();
    } catch (e) {
      // Used to leave the page loading forever.
      debugPrint('Player setup failed: $e');
      _markUnavailable();
      return;
    }
    if (!mounted) return;
    if (_stream.isEmpty) {
      getStream();
      return;
    }
    setState(() {
      if (_stream.first.subtitles != null &&
          _stream.first.subtitles!.isNotEmpty) {
        subtitles = _stream.first.subtitles;
      } else {
        getSubtitles(
            episode: contentProvider.episodeNumber,
            season: contentProvider.seasonNumber);
      }
      isLoading = false;
    });
  }

  // Add method to set immersive mode reliably
  void _setImmersiveMode() {
    // Use a slight delay to ensure it works after any system UI changes
    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      // Enter fullscreen mode - hide system UI
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
        overlays: [],
      );

      // Set landscape orientation for all platforms
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeRight,
        DeviceOrientation.landscapeLeft,
      ]);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // When app is resumed, ensure we restore immersive mode
      _setImmersiveMode();
    }
  }

  // Anime starts on Shonen. Otherwise, and when Shonen has nothing, prefer a
  // server that previously initialized playback.
  Future<void> _loadPreferredServer() async {
    _providerIndex = widget.providerIndex ?? 0;
    if (await _tryServer(Shonen.serverName) || !mounted) return;
    try {
      final preferredServer =
          await SettingsService.instance.getPreferredServer(widget.data);
      if (!mounted ||
          preferredServer == null ||
          ContentProvider.isLowerPriorityRiveServer(preferredServer)) {
        return;
      }
      await _tryServer(preferredServer);
    } catch (e) {
      debugPrint('Error loading preferred server: $e');
    }
  }

  /// Loads the streams of the server called [name], if it is listed.
  Future<bool> _tryServer(String name) async {
    final index = servers.indexWhere((server) => server.name == name);
    if (index < 0 || servers[index].status == ServerStatus.unavailable) {
      return false;
    }
    _showTrying(index);
    try {
      final streams = await contentProvider.providers[index].getStream();
      if (!mounted) return false;
      _stream = streams.where((stream) => !stream.isError).toList();
    } catch (e) {
      debugPrint('Error loading $name: $e');
      if (!mounted) return false;
      _stream = [];
    }
    if (_stream.isEmpty) {
      servers[index].status = ServerStatus.unavailable;
      return false;
    }
    _providerIndex = index;
    servers[index].status = ServerStatus.active;
    return true;
  }

  Future<void> _initStorage() async {
    try {
      if (storage?.isOpen ?? false) return;

      storage = await ContentStore.open(
          id: widget.data.id,
          type: widget.data.type,
          legacyTitle: widget.data.title);
      await storage?.put("season", "S${widget.seasonNumber ?? 1}");
      await storage?.put("episode", "E${widget.episodeNumber ?? 1}");
    } catch (e) {
      debugPrint('Error initializing storage: $e');
    }
  }

  Future<void> _loadEpisodes() async {
    final season = currentSeasonNumber;
    final episode = currentEpisodeNumber;
    if (season == null || episode == null) return;
    bool isCurrent() =>
        mounted &&
        currentSeasonNumber == season &&
        currentEpisodeNumber == episode;
    try {
      final seasonEpisodes = await _episodesForSeason(season);
      if (!isCurrent()) return;
      setState(() {
        episodes = seasonEpisodes;
        _nextEpisode =
            seasonEpisodes.where((e) => e.episode > episode).firstOrNull;
        _previousEpisode = seasonEpisodes.reversed
            .where((e) => e.episode < episode)
            .firstOrNull;
      });

      if (_nextEpisode != null) return;
      final laterSeasons = (widget.data.seasons ?? [])
          .map((item) => item.season)
          .where((number) => number > season)
          .toList()
        ..sort();
      for (final number in laterSeasons) {
        final nextSeason = await _episodesForSeason(number);
        if (!isCurrent()) return;
        if (nextSeason.isNotEmpty) {
          setState(() => _nextEpisode = nextSeason.first);
          return;
        }
      }
    } catch (error) {
      debugPrint('Could not load episodes: $error');
    }
  }

  Future<List<Episode>> _episodesForSeason(int season) async {
    final cached = _seasonEpisodes[season];
    if (cached != null) return cached;
    final items = await Api().getEpisodes(
      id: widget.data.id,
      season: season,
      includeWithoutStill: true,
    );
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final released = items.where((item) {
      final airDate = DateTime.tryParse(item.airDate);
      return airDate == null || airDate.isBefore(tomorrow);
    }).toList()
      ..sort((a, b) => a.episode.compareTo(b.episode));
    return _seasonEpisodes[season] = released;
  }

  void _handleEpisodeSelected(Episode episode) {
    if (isLoading ||
        (episode.season == currentSeasonNumber &&
            episode.episode == currentEpisodeNumber)) return;
    setState(() {
      isLoading = true;
      isError = false;
      _startAt = null;
      currentEpisodeNumber = episode.episode;
      currentSeasonNumber = episode.season;
      episodes = _seasonEpisodes[episode.season];
      _nextEpisode = null;
      _previousEpisode = null;
      _stream = [];
      subtitles = null;
      _addedSub.clear();
    });
    unawaited(_rememberEpisode());
    unawaited(_loadEpisodes());
    unawaited(_start());
  }

  Future<void> _rememberEpisode() async {
    final season = currentSeasonNumber;
    final episode = currentEpisodeNumber;
    if (SettingsService.instance.isIncognito) return;
    try {
      await storage?.put('season', 'S$season');
      await storage?.put('episode', 'E$episode');
    } catch (error) {
      debugPrint('Could not remember selected episode: $error');
    }
  }

  Future<bool> _resetActiveServers(int index) async {
    if (!mounted) return false;
    if (index >= servers.length || index >= contentProvider.providers.length) {
      _markUnavailable();
      return false;
    }
    servers[_providerIndex].status = ServerStatus.unavailable;
    if (servers[index].status == ServerStatus.unavailable) {
      return _resetActiveServers(index + 1);
    }
    setState(() {
      isLoading = true;
      _tryingServer = servers[index].name;
    });
    try {
      List<StreamClass> stream =
          await contentProvider.providers[index].getStream();
      if (!mounted) return false;
      stream = stream.where((element) => !element.isError).toList();
      if (stream.isEmpty) {
        setState(() {
          servers[index].status = ServerStatus.unavailable;
          isLoading = false;
        });
        return await _resetActiveServers(index + 1);
      } else {
        setState(() {
          isLoading = false;
          _stream = stream;
          if (_stream.first.subtitles != null &&
              _stream.first.subtitles!.isNotEmpty) {
            subtitles = _stream.first.subtitles;
          }
          _providerIndex = index;
          servers[index].status = ServerStatus.active;
        });
        return true;
      }
    } catch (e) {
      debugPrint('Error loading stream from server: $e');
      if (!mounted) return false;
      setState(() {
        isLoading = false;
        servers[index].status = ServerStatus.unavailable;
      });
      return _resetActiveServers(index + 1);
    }
  }

  Future<bool> _handleServerChanged(int index) async {
    if (index == _providerIndex ||
        index < 0 ||
        index >= servers.length ||
        index >= contentProvider.providers.length) {
      return false;
    }

    setState(() {
      isLoading = true;
      _tryingServer = servers[index].name;
    });

    try {
      List<StreamClass> stream =
          await contentProvider.providers[index].getStream();
      if (!mounted) return false;
      stream = stream.where((element) => !element.isError).toList();
      if (stream.isEmpty) {
        setState(() {
          isLoading = false;
          servers[index].status = ServerStatus.unavailable;
        });
        return false;
      } else {
        setState(() {
          isLoading = false;
          _stream = stream;
          if (_stream.first.subtitles != null &&
              _stream.first.subtitles!.isNotEmpty) {
            subtitles = _stream.first.subtitles;
          }
          _providerIndex = index;
          servers[index].status = ServerStatus.active;
        });
        return true;
      }
    } catch (e) {
      debugPrint('Error loading stream from server: $e');
      if (!mounted) return false;
      setState(() {
        isLoading = false;
        servers[index].status = ServerStatus.unavailable;
      });
      return false;
    }
  }

  // Add new method to save preferred server
  Future<void> _savePreferredServer(String serverName) async {
    await SettingsService.instance.savePreferredServer(widget.data, serverName);
  }

  @override
  void dispose() {
    // Unregister lifecycle observer
    WidgetsBinding.instance.removeObserver(this);
    textEditingController.dispose();

    // Restore system UI and the app-wide orientation policy, unless the next
    // player has already set them up for itself.
    if (!_switching) restoreUiAfterPlayer();
    super.dispose();
  }

  /// Replaces this page with the web (embed) player for the same content,
  /// continuing at [position].
  Future<void> _openWebPlayer([Duration? position]) async {
    if (_switching) return;
    final isTv = widget.data.type == ContentType.tv.value;
    final season = isTv ? (currentSeasonNumber ?? 1) : null;
    final episode = isTv ? (currentEpisodeNumber ?? 1) : null;
    if (!EmbedPlayerPage.isSupported) {
      final wasLoading = isLoading;
      final ok = await EmbedPlayerPage.openExternally(EmbedPlayerPage.buildUrl(
          widget.data,
          season: season,
          episode: episode,
          accent: Theme.of(context).colorScheme.primary,
          startAt: position));
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the browser')),
        );
      } else if (wasLoading &&
          mounted &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        // Or the video would start here too once it is found.
        Navigator.of(context).pop();
      }
      return;
    }
    // Close the native player first: it releases the wake lock that the web
    // player is about to take.
    setState(() => _switching = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => EmbedPlayerPage(
        data: widget.data,
        season: season,
        episode: episode,
        airDate: widget.airDate,
        startAt: position,
      ),
    ));
  }

  Widget _buildWaiting() {
    final episode = widget.data.type == ContentType.tv.value
        ? 'Season ${currentSeasonNumber ?? 1}, episode ${currentEpisodeNumber ?? 1}'
        : null;
    return PlayerWaitingView(
      backdrop: widget.data.backdrop,
      title: widget.data.title,
      subtitle: episode,
      unavailable: isError,
      server: _tryingServer,
      onBack: () => Navigator.of(context).pop(),
      onRetry: _retry,
      actions: [
        OutlinedButton(
          onPressed: () => _openWebPlayer(_startAt),
          child: Text(
            EmbedPlayerPage.isSupported
                ? 'Use web player'
                : 'Use web player in browser',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _stream.isNotEmpty && !isLoading && !isError && !_switching
          ? SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: ContentPlayer(
                key: ValueKey((
                  currentSeasonNumber,
                  currentEpisodeNumber,
                  _providerIndex
                )),
                data: widget.data,
                streams: _stream,
                contentType: widget.data.type,
                title: widget.title,
                episodes: episodes,
                currentEpisode: currentEpisodeNumber,
                currentSeason: currentSeasonNumber,
                nextEpisode: _nextEpisode,
                previousEpisode: _previousEpisode,
                resumeFromProgress: widget.resumeFromProgress,
                onEpisodeSelected: _handleEpisodeSelected,
                subtitles: subtitles,
                servers: servers,
                onServerChanged: _handleServerChanged,
                onActiveServerReset: _resetActiveServers,
                startPosition: _startAt,
                onUseWebPlayer: _openWebPlayer,
                onPlaybackReady: (index) {
                  _startAt = null;
                  if (index == _providerIndex && index < servers.length) {
                    final name = servers[index].name;
                    // Shonen always goes first, so keep the best fallback.
                    if (name != Shonen.serverName &&
                        !ContentProvider.isLowerPriorityRiveServer(name)) {
                      _savePreferredServer(name);
                    }
                  }
                },
                currentServerIndex: _providerIndex,
              ),
            )
          : _buildWaiting(),
    );
  }
}
