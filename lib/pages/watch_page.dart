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
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/components/content_player.dart';
import 'package:lottie/lottie.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:http/http.dart' as http;
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/pages/embed_player_page.dart';
import 'package:moviedex/utils/orientation.dart';

class WatchPage extends StatefulWidget {
  final Contentclass data;
  final int? episodeNumber, seasonNumber;
  final String title;
  final ContentStore? storage;
  final int? providerIndex;
  final String? airDate;
  const WatchPage({
    super.key,
    required this.data,
    this.episodeNumber,
    this.seasonNumber,
    required this.title,
    this.storage,
    this.airDate,
    this.providerIndex = 0,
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
  bool isLoading = true;
  int? currentEpisodeNumber;
  int? currentSeasonNumber;
  ContentStore? storage;
  List<String> _addedSub = [];
  List<SubtitleClass>? subtitles;
  List<ServerClass> servers = [];

  void getStream() async {
    try {
      if (_providerIndex < 0 ||
          _providerIndex >= contentProvider.providers.length) {
        if (!mounted) return;
        setState(() {
          isError = true;
        });
        return;
      }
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
          if (_providerIndex >= contentProvider.providers.length) {
            isError = true;
          }
        });
        if (!isError) getStream();
      } else {
        setState(() {
          if (_providerIndex < servers.length) {
            servers[_providerIndex].status = ServerStatus.active;
          }

          // Save this working server as preference
          if (_providerIndex < servers.length) {
            _savePreferredServer(servers[_providerIndex].name);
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
      if (!mounted) return;
      setState(() {
        isError = true;
      });
    }
  }

  void getSubtitles({int? id, int? episode, int? season}) async {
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
      if (!mounted) return;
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
      subtitles = [];
    }
  }

  Future<void> _loadContentProvider(
    bool isAnime,
  ) async {
    contentProvider = ContentProvider(
      title: "${widget.data.title} ${widget.seasonNumber != null && widget.seasonNumber! > 1 ? "Season ${widget.seasonNumber}" : ""}",
      id: widget.data.id,
      type: widget.data.type,
      episodeNumber: widget.episodeNumber,
      seasonNumber: widget.seasonNumber,
      airDate: widget.airDate,
      animeEpisode: [],
      isAnime: isAnime,
    );
    await contentProvider.loadRiveProviders();
    // Initialize servers from content provider
    servers = contentProvider.providers
        .map((provider) => ServerClass(name: provider.name))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    // Register as lifecycle observer
    WidgetsBinding.instance.addObserver(this);

    currentEpisodeNumber = widget.episodeNumber;
    currentSeasonNumber = widget.seasonNumber;

    // Use provided storage or create new one
    storage = widget.storage;
    if (storage == null || !storage!.isOpen) {
      _initStorage();
    }

    if (widget.data.type == ContentType.tv.value) {
      _loadEpisodes();
    }

    // Set full immersive mode with improved reliability
    _setImmersiveMode();

    _loadContentProvider(widget.data.genres.contains("Animation")).then((_) {
      if (!mounted) return;
      _loadPreferredServer().then((_) {
        if (!mounted) return;
        if (_stream.isEmpty) {
          getStream();
        } else {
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
      });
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

  // Enhanced method to load the preferred server with fallback
  Future<void> _loadPreferredServer() async {
    try {
      // Get the appropriate preference based on content type
      final preferredServer =
          await SettingsService.instance.getPreferredServer(widget.data);

      if (preferredServer != null) {
        bool preferredServerAvailable = false;
        bool preferredServerUsable = false;

        // Find index of preferred server if it exists
        for (int i = 0; i < servers.length; i++) {
          if (servers[i].name == preferredServer) {
            _providerIndex = i;
            preferredServerAvailable = true;

            // Try to get stream from preferred server
            try {
              _stream = await contentProvider.providers[i].getStream();
              _stream = _stream.where((element) => !element.isError).toList();
              if (_stream.isNotEmpty) {
                preferredServerUsable = true;
              }
            } catch (e) {
              debugPrint('Error loading stream from preferred server: $e');
            }
            break;
          }
        }

        // If preferred server isn't available or usable, fall back to default behavior
        if (!preferredServerAvailable || !preferredServerUsable) {
          debugPrint(
              'Preferred server "$preferredServer" not available/usable for this content');
          _providerIndex = widget.providerIndex ?? 0;
        }
      } else {
        _providerIndex = widget.providerIndex ?? 0;
      }
    } catch (e) {
      // Fallback to default or provided index
      debugPrint('Error loading preferred server: $e');
      _providerIndex = widget.providerIndex ?? 0;
    }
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
    try {
      if (currentSeasonNumber == null) return;

      final episodesList = await Api().getEpisodes(
        id: widget.data.id,
        season: currentSeasonNumber!,
      );

      if (mounted) {
        setState(() {
          episodes = episodesList;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
      // Handle error
    }
  }

  void _handleEpisodeSelected(int episodeNumber) async {
    setState(() {
      isLoading = true;
      isError = false;
      currentEpisodeNumber = episodeNumber;
      _stream = []; // Clear current stream
    });

    // Create new content provider for selected episode
    if (contentProvider.animeEpisode != null) {
      contentProvider = ContentProvider(
          title: widget.data.title,
          id: widget.data.id,
          type: widget.data.type,
          airDate: widget.airDate,
          episodeNumber: episodeNumber,
          seasonNumber: currentSeasonNumber,
          animeEpisode: contentProvider.animeEpisode,
          isAnime: contentProvider.isAnime);
    } else {
      contentProvider = ContentProvider(
          title: widget.data.title,
          id: widget.data.id,
          type: widget.data.type,
          episodeNumber: episodeNumber,
          airDate: widget.airDate,
          seasonNumber: currentSeasonNumber,
          isAnime: contentProvider.isAnime);
    }

    // Load the Rive providers for the new episode too, then reset servers.
    await contentProvider.loadRiveProviders();
    if (!mounted) return;
    _providerIndex = 0;
    servers = contentProvider.providers
        .map((provider) => ServerClass(name: provider.name))
        .toList();

    // Load preferred server index
    _loadPreferredServer().then((_) {
      if (!mounted) return;
      if (_stream.isEmpty) {
        getStream();
      } else {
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
    });
  }

  Future<bool> _resetActiveServers(int index) async {
    if (!mounted) return false;
    if (index >= servers.length ||
        index >= contentProvider.providers.length) {
      setState(() {
        isLoading = false;
        isError = true;
      });
      return false;
    }
    if (index == _providerIndex) {
      return _resetActiveServers(index + 1);
    }
    setState(() {
      isLoading = true;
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

          // Save preferred server
          _savePreferredServer(servers[index].name);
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

  Future<bool> _handleServerChanged(int index) async {
    if (index == _providerIndex ||
        index < 0 ||
        index >= servers.length ||
        index >= contentProvider.providers.length) {
      return false;
    }

    setState(() {
      isLoading = true;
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

          // Save preferred server
          _savePreferredServer(servers[index].name);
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

    // Restore system UI and the app-wide orientation policy.
    restoreUiAfterPlayer();
    super.dispose();
  }

  Widget _buildLoadingState() {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }

  /// Replaces this page with the web (embed) player for the same content.
  Future<void> _openWebPlayer() async {
    final isTv = widget.data.type == ContentType.tv.value;
    final season = isTv ? (currentSeasonNumber ?? 1) : null;
    final episode = isTv ? (currentEpisodeNumber ?? 1) : null;
    if (!EmbedPlayerPage.isSupported) {
      final ok = await EmbedPlayerPage.openExternally(EmbedPlayerPage.buildUrl(
          widget.data,
          season: season,
          episode: episode));
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the browser')),
        );
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => EmbedPlayerPage(
        data: widget.data,
        season: season,
        episode: episode,
      ),
    ));
  }

  Widget _buildErrorState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Lottie.asset(
              'assets/animations/error.json',
              width: 150,
              height: 150,
              repeat: false,
            ),
            const SizedBox(height: 24),
            const Text(
              "Oops! Stream not found",
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              "We couldn't find a stream for this content",
              style: TextStyle(
                color: Colors.grey,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _openWebPlayer,
              icon: const Icon(Icons.public),
              label: const Text("Watch with web player"),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                textStyle: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(
                Icons.arrow_back,
                color: Colors.white,
              ),
              label: const Text("Go Back"),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _stream.isNotEmpty && !isLoading && !isError
          ? SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: ContentPlayer(
                data: widget.data,
                streams: _stream,
                contentType: widget.data.type,
                title: widget.title,
                episodes: episodes,
                currentEpisode: currentEpisodeNumber,
                onEpisodeSelected: _handleEpisodeSelected,
                subtitles: subtitles,
                servers: servers,
                onServerChanged: _handleServerChanged,
                onActiveServerReset: _resetActiveServers,
                currentServerIndex: _providerIndex,
              ),
            )
          : !isError
              ? _buildLoadingState()
              : _buildErrorState(),
    );
  }
}
