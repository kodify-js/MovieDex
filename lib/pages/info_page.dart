import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/components/horizontal_scroll_list.dart';
import 'package:moviedex/pages/search_page.dart';
import 'package:moviedex/services/playback_launcher.dart';
import 'package:moviedex/components/description_text.dart';
import 'package:moviedex/components/episodes_section.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/services/m3u8_downloader_service.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/pages/downloads_page.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/components/download_icon_widget.dart';
import 'package:moviedex/services/share_service.dart';
import 'package:moviedex/components/download_button_widget.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/error_widget.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/skeletons.dart';

class Infopage extends StatefulWidget {
  final int id;
  final String title;
  final String type;
  final ContentStore? storage;

  /// Poster shown immediately (and used for the Hero flight) while the
  /// details load.
  final String? posterUrl;

  /// Hero tag of the poster that opened this page (must be unique).
  final Object? heroTag;

  const Infopage(
      {super.key,
      required this.id,
      required this.type,
      required this.title,
      this.storage,
      this.posterUrl,
      this.heroTag});

  @override
  State<Infopage> createState() => _InfopageState();
}

class _InfopageState extends State<Infopage> {
  Api api = Api();
  TextEditingController textEditingController = TextEditingController();
  bool isDescriptionExpanded = false;
  int selectedSeason = 1;
  ContentStore? storage;
  bool _isInList = false;
  bool _isProcessing = false;
  final M3U8DownloaderService _downloader = M3U8DownloaderService();
  bool _isLoadingStream = false;
  String _appname = "";
  String? airDate;
  Future<Contentclass>? _detailsFuture;
  Future<void> _initStorage() async {
    try {
      if (storage == null || !storage!.isOpen) {
        storage = widget.storage ??
            await ContentStore.open(
                id: widget.id, type: widget.type, legacyTitle: widget.title);
        if (mounted) setState(() {});
      }
    } catch (e) {
      debugPrint('Error initializing storage: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _initStorage();
    _isInList = ListService.instance.isInList(widget.id);
  }

  void _navigateToPlayer(Contentclass data) async {
    await _initStorage(); // Ensure storage is open

    if (!mounted) return;
    PlaybackLauncher.play(
      context,
      data: data,
      episode: int.tryParse(
              (storage?.get("episode") ?? "E1").toString().replaceAll("E", "")) ??
          1,
      season: selectedSeason,
      airDate: airDate,
      title: data.title,
      storage: storage,
    ).then((value) async {
      // Re-initialize storage when returning
      await _initStorage();
    });
  }

  /// Shows a small "looking for streams" dialog. Returns a function that
  /// closes it (safe to call more than once).
  VoidCallback _showLoadingDialog(ValueNotifier<bool> cancelled) {
    var open = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Preparing download…'),
                    SizedBox(height: 4),
                    Text('Looking for a downloadable stream',
                        style: TextStyle(fontSize: 12, color: Colors.white60)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cancel',
                icon: const Icon(Icons.close),
                onPressed: () {
                  cancelled.value = true;
                  if (open) {
                    open = false;
                    Navigator.of(dialogContext).pop();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
    return () {
      if (open && mounted) {
        open = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
    };
  }

  /// Entry point for every download button on this page.
  Future<void> _handleDownload(
    Contentclass data, {
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    final isTv = data.type == ContentType.tv.value;
    if (isTv && (seasonNumber == null || episodeNumber == null)) {
      _showEpisodeDownloadDialog(data);
      return;
    }
    if (_isLoadingStream) return;

    // Already downloaded → play it.
    final existing = DownloadsManager.instance.getDownload(data.id,
        seasonNumber: seasonNumber, episodeNumber: episodeNumber);
    if (existing != null &&
        (isTv ? existing.isEpisode : !existing.isEpisode) &&
        existing.fileExists) {
      await openDownloadedFile(context,
          path: existing.filePath,
          title: isTv
              ? '${data.title} ${existing.episodeLabel}'
              : data.title);
      return;
    }

    final cancelled = ValueNotifier(false);
    setState(() => _isLoadingStream = true);
    final closeDialog = _showLoadingDialog(cancelled);
    try {
      final streams = await _fetchDownloadStreams(
        data,
        season: seasonNumber,
        episode: episodeNumber,
        cancelled: cancelled,
      );
      closeDialog();
      if (cancelled.value || !mounted) return;
      if (streams.isEmpty) {
        throw 'No downloadable stream found for this title right now. '
            'Try again later or watch it with the web player.';
      }

      // Language
      final language = streams.length > 1
          ? await _showLanguageDialog(streams)
          : streams.first.language;
      if (language == null || !mounted) return;
      final stream = streams.firstWhere((s) => s.language == language,
          orElse: () => streams.first);

      // Quality
      final quality = await _pickDownloadQuality(stream);
      if (quality == null || !mounted) return;

      await _startDownload(data, stream, quality,
          episodeNumber: episodeNumber, seasonNumber: seasonNumber);
    } catch (e) {
      closeDialog();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      cancelled.dispose();
      if (mounted) setState(() => _isLoadingStream = false);
    }
  }

  /// Tries every download-capable provider for the requested episode until
  /// one returns a stream.
  Future<List<StreamClass>> _fetchDownloadStreams(
    Contentclass data, {
    int? season,
    int? episode,
    required ValueNotifier<bool> cancelled,
  }) async {
    final provider = ContentProvider(
      title: widget.title,
      id: widget.id,
      type: widget.type,
      isAnime: data.genres.contains('Animation'),
      isDownloadMode: true,
      episodeNumber: episode,
      seasonNumber: season,
      airDate: airDate,
      animeEpisode: [],
    );
    try {
      await provider.loadRiveProviders().timeout(const Duration(seconds: 8));
    } catch (_) {}

    for (final source in provider.providers) {
      if (cancelled.value) return [];
      try {
        final List<StreamClass> result = List<StreamClass>.from(
            await source.getStream().timeout(const Duration(seconds: 25)));
        final usable = result
            .where((s) => !s.isError && (s.url.isNotEmpty || s.sources.isNotEmpty))
            .toList();
        if (usable.isNotEmpty) return usable;
      } catch (e) {
        debugPrint('Download provider failed: $e');
      }
    }
    return [];
  }

  /// Picks a quality according to Settings › Downloads, or asks.
  Future<String?> _pickDownloadQuality(StreamClass stream) async {
    final sources =
        stream.sources.where((s) => s.url.isNotEmpty).toList();
    if (sources.isEmpty) return 'Auto';
    if (sources.length == 1) return sources.first.quality;

    int height(String q) =>
        int.tryParse(q.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    final sorted = [...sources]
      ..sort((a, b) => height(b.quality).compareTo(height(a.quality)));

    switch (SettingsService.instance.downloadQuality) {
      case 'highest':
        return sorted.first.quality;
      case 'lowest':
        return sorted.last.quality;
      default:
        return _showQualityDialog(stream);
    }
  }

  Future<void> _startDownload(
    Contentclass data,
    StreamClass stream,
    String quality, {
    int? episodeNumber,
    int? seasonNumber,
  }) async {
    final match = stream.sources
        .where((s) => s.quality == quality && s.url.isNotEmpty)
        .toList();
    final sourceUrl = quality == 'Auto' || match.isEmpty
        ? (stream.url.isNotEmpty ? stream.url : stream.sources.first.url)
        : match.first.url;

    final base = stream.baseUrl;
    final headers = <String, String>{
      if (base != null && base.isNotEmpty) ...{
        'Referer': base.endsWith('/') ? base : '$base/',
        'Origin': base.endsWith('/') ? base.substring(0, base.length - 1) : base,
      },
    };

    await _downloader.startDownload(
      context,
      sourceUrl,
      data.title,
      data,
      quality,
      episodeNumber: episodeNumber,
      seasonNumber: seasonNumber,
      headers: headers,
    );

    if (mounted) {
      final label = episodeNumber != null
          ? 'S${seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}'
          : data.title;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$label added to downloads'),
          action: SnackBarAction(
            label: 'View',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DownloadsPage()),
            ),
          ),
        ),
      );
    }
  }

  Future<String?> _showQualityDialog(StreamClass stream) {
    print(stream.sources);
    return showModalBottomSheet<String>(
      context: context,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Select Quality',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                    ),
              ),
            ),
            Divider(color: Colors.white.withOpacity(0.1)),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...stream.sources.map((source) => ListTile(
                          title: Text('${source.quality}p',
                              style: const TextStyle(color: Colors.white)),
                          onTap: () => Navigator.pop(context, source.quality),
                        )),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _showLanguageDialog(List<StreamClass> streams) {
    return showModalBottomSheet<String>(
      context: context,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Select Language',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                    ),
              ),
            ),
            Divider(color: Colors.white.withOpacity(0.1)),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: streams
                      .map((stream) => ListTile(
                            title: Text(
                              stream.language,
                              style: const TextStyle(color: Colors.white),
                            ),
                            onTap: () =>
                                Navigator.pop(context, stream.language),
                          ))
                      .toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEpisodeDownloadDialog(Contentclass data) {
    if (data.seasons == null || data.seasons!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No episodes available for download')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          builder: (context, scrollController) => Container(
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      // Drag handle
                      Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.grey[600],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Row(
                        children: [
                          const Text(
                            'Download Episodes',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          // Season selector
                          _buildSeasonPicker(data, setDialogState),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // Episodes list
                Expanded(
                  child: FutureBuilder(
                    key: ValueKey(selectedSeason), // Add key to force rebuild
                    future:
                        api.getEpisodes(id: data.id, season: selectedSeason),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final episodes = snapshot.data!;
                      return ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: episodes.length,
                        itemBuilder: (context, index) {
                          final episode = episodes[index];
                          final isDownloaded = _isEpisodeDownloaded(
                            episode.episode,
                            selectedSeason,
                          );

                          return _buildDownloadEpisodeItem(
                            episode: episode,
                            isDownloaded: isDownloaded,
                            onTap: () async {
                              Navigator.pop(context);
                              await _handleDownload(
                                data,
                                seasonNumber: selectedSeason,
                                episodeNumber: episode.episode,
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSeasonPicker(Contentclass data, StateSetter setDialogState) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: PopupMenuButton<int>(
        initialValue: selectedSeason,
        onSelected: (season) {
          setDialogState(() {
            selectedSeason = season;
          });
        },
        itemBuilder: (context) => List.generate(
          data.seasons?.length ?? 0,
          (index) => PopupMenuItem(
            value: index + 1,
            child: Text('Season ${index + 1}'),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Season $selectedSeason',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.arrow_drop_down,
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDownloadEpisodeItem({
    required Episode episode,
    required bool isDownloaded,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 120,
          height: 68,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                episode.image,
                fit: BoxFit.cover,
              ),
              if (isDownloaded)
                Container(
                  color: Colors.black54,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: Colors.green,
                        size: 32,
                      ),
                      Text(
                        'S${selectedSeason}E${episode.episode}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      title: Row(
        children: [
          Text(
            'S${selectedSeason}E${episode.episode}',
            style: const TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              episode.name,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      subtitle: Text(
        episode.description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        icon: Icon(isDownloaded ? Icons.check : Icons.download),
        onPressed: isDownloaded ? null : onTap,
      ),
    );
  }

  /// Adds/removes [data] from My List (shared by both layouts).
  Future<void> _toggleList(Contentclass data) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      if (_isInList) {
        await ListService.instance.removeFromList(data.id);
      } else {
        await ListService.instance.addToList(data);
      }
      if (!mounted) return;
      setState(() {
        _isInList = !_isInList;
        _isProcessing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isInList ? 'Added to My List' : 'Removed from My List',
            style: const TextStyle(color: Colors.white),
          ),
          backgroundColor: Theme.of(context).colorScheme.primary,
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Check/add icon that morphs when the list state changes.
  Widget _listIcon({double size = 24}) {
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.medium),
      switchInCurve: Motion.enter,
      switchOutCurve: Motion.exit,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: animation,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: _isProcessing
          ? SizedBox(
              key: const ValueKey('busy'),
              width: size * 0.8,
              height: size * 0.8,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            )
          : Icon(
              _isInList ? Icons.check : Icons.add,
              key: ValueKey(_isInList),
              size: size,
              color: Colors.white,
            ),
    );
  }

  Widget _buildAddToListButton(Contentclass data) {
    return TextButton(
      onPressed: _isProcessing ? null : () => _toggleList(data),
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(
          _isInList
              ? Theme.of(context).colorScheme.primary
              : const Color.fromARGB(177, 34, 34, 34),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _listIcon(),
          const SizedBox(width: 8),
          Text(
            _isInList ? "In My List" : "Add to List",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// Icon + caption action used in the phone layout (My List, Share...).
  Widget _buildIconAction({
    required Widget icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 72),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 36, child: Center(child: icon)),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileListButton(Contentclass data) {
    return _buildIconAction(
      icon: _listIcon(size: 30),
      label: _isInList ? "In My List" : "Add to List",
      onPressed: _isProcessing ? null : () => _toggleList(data),
    );
  }

  Widget _buildDownloadIcon(Contentclass data) {
    return DownloadIconWidget(
      contentId: data.id,
      data: data,
      onDownload: (data) => _handleDownload(data),
    );
  }

  bool _isEpisodeDownloaded(int episodeNumber, int seasonNumber) {
    return DownloadsManager.instance.hasEpisodeDownload(
      widget.id,
      episodeNumber: episodeNumber,
      seasonNumber: seasonNumber,
    );
  }

  Widget _buildDownloadButton(Contentclass data) {
    return DownloadButtonWidget(
      data: data,
      onDownloadStarted: () => _handleDownload(data),
      isLoadingStream: _isLoadingStream,
    );
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Future.microtask(
        () => _initStorage()); // Ensure storage is open when rebuilding
    storage?.get("season") ??
        hivePut(storage: storage, key: "season", value: "S1");
    selectedSeason = int.tryParse(
            (storage?.get("season") ?? "S1").toString().replaceAll("S", "")) ??
        1;
    storage?.get("episode") ??
        hivePut(storage: storage, key: "episode", value: "E1");

    // Cached: rebuilds (storage opening, resizes, list toggles) must not
    // refetch the details.
    _detailsFuture ??= api.getDetails(id: widget.id, type: widget.type);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title != '' ? widget.title : _appname,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        toolbarHeight: Responsive.isShortHeight(context) ? 48 : kToolbarHeight,
        actions: [
          IconButton(
            tooltip: 'Search',
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (context) => const SearchPage()));
            },
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Side-by-side layout from 600dp (tablets, desktop, landscape
          // phones); stacked hero layout on phones.
          final wide = constraints.maxWidth >= Responsive.compactMax;
          return FutureBuilder<Contentclass>(
            future: _detailsFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return ContentErrorWidget(
                  error: snapshot.error.toString(),
                  onRetry: () => setState(() => _detailsFuture =
                      api.getDetails(id: widget.id, type: widget.type)),
                );
              }
              final data = snapshot.data;
              if (data != null) {
                _appname = data.title;
                final seasons = data.seasons;
                if (airDate == null &&
                    seasons != null &&
                    selectedSeason >= 1 &&
                    selectedSeason <= seasons.length) {
                  airDate = seasons[selectedSeason - 1].airDate;
                }
              }
              final loading =
                  snapshot.connectionState == ConnectionState.waiting ||
                      data == null;

              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    wide
                        ? _buildWideHeader(context, constraints, data)
                        : _buildCompactHeader(context, constraints, data),
                    if (loading)
                      _buildDetailsSkeleton(context)
                    else
                      FadeInUp(
                        child: _buildExtraSection(context, data),
                      ),
                    const SizedBox(height: 24),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  String get _playLabel {
    if (widget.type != ContentType.tv.value) return 'Play';
    return 'Play ${storage?.get("season") ?? "S1"}${storage?.get("episode") ?? "E1"}';
  }

  bool get _isMobilePlatform {
    final platform = Theme.of(context).platform;
    return !kIsWeb &&
        (platform == TargetPlatform.iOS || platform == TargetPlatform.android);
  }

  Widget _buildPosterImage(String? url, {double? decodeWidth}) {
    final image = url == null || url.isEmpty
        ? Container(color: Colors.grey[900])
        : CachedPoster(imageUrl: url, decodeWidth: decodeWidth);
    return MaybeHero(tag: widget.heroTag, child: image);
  }

  Widget _buildTitle(Contentclass data,
      {required double maxWidth, required double maxHeight, TextAlign? align}) {
    final style = TextStyle(
      color: Colors.white,
      fontSize: Responsive.value(context,
          compact: 26.0, medium: 30.0, expanded: 34.0, large: 40.0),
      fontWeight: FontWeight.bold,
      height: 1.15,
    );
    final text = Text(
      data.title,
      textAlign: align,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final logo = data.logoPath;
    if (logo == null || logo.isEmpty) return text;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
      child: Image.network(
        logo,
        fit: BoxFit.contain,
        alignment:
            align == TextAlign.center ? Alignment.center : Alignment.centerLeft,
        errorBuilder: (_, __, ___) => text,
      ),
    );
  }

  Widget _buildPlayButton(Contentclass data, {bool expand = false}) {
    final button = FilledButton.icon(
      onPressed: () => _navigateToPlayer(data),
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.play_arrow_rounded, size: 26),
      label: Text(
        _playLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }

  /// Rating / year / type / seasons chips.
  Widget _buildMeta(Contentclass data, {WrapAlignment? alignment}) {
    final year = (data.releaseDate ?? '').length >= 4
        ? data.releaseDate!.substring(0, 4)
        : null;
    final seasons = data.seasons?.length ?? 0;
    const style = TextStyle(color: Colors.white70, fontSize: 14);
    final items = <Widget>[
      if (data.rating != null && data.rating! > 0)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, color: Colors.amber, size: 18),
            const SizedBox(width: 4),
            Text(data.rating!.toStringAsFixed(1),
                style: style.copyWith(
                    color: Colors.white, fontWeight: FontWeight.w600)),
          ],
        ),
      if (year != null) Text(year, style: style),
      Text(data.type == ContentType.tv.value ? 'TV Series' : 'Movie',
          style: style),
      if (data.type == ContentType.tv.value && seasons > 0)
        Text('$seasons Season${seasons == 1 ? '' : 's'}', style: style),
    ];
    return Wrap(
      alignment: alignment ?? WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 14,
      runSpacing: 6,
      children: items,
    );
  }

  Widget _buildGenres(Contentclass data, {WrapAlignment? alignment}) {
    if (data.genres.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: alignment ?? WrapAlignment.start,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final genre in data.genres)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Text('$genre',
                style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ),
      ],
    );
  }

  Widget _buildShareAction(Contentclass data) {
    return _buildIconAction(
      icon: const Icon(Icons.share, color: Colors.white, size: 28),
      label: 'Share',
      onPressed: () => ShareService.shareContent(data.id, data.type, data.title),
    );
  }

  // ---------------------------------------------------------------------
  // Phone layout: full-width poster hero, then details below.
  // ---------------------------------------------------------------------
  Widget _buildCompactHeader(
      BuildContext context, BoxConstraints constraints, Contentclass? data) {
    final width = constraints.maxWidth;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final heroHeight = (width * 1.35)
        .clamp(320.0, 560.0)
        .clamp(0.0, (screenHeight * 0.72).clamp(320.0, 560.0));
    final pad = Responsive.pagePadding(context);
    final surface = Theme.of(context).colorScheme.surface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: heroHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildPosterImage(data?.poster ?? widget.posterUrl,
                  decodeWidth: width),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.35, 0.8, 1.0],
                    colors: [
                      Colors.transparent,
                      surface.withValues(alpha: 0.8),
                      surface,
                    ],
                  ),
                ),
              ),
              if (data != null)
                Positioned(
                  left: pad,
                  right: pad,
                  bottom: 8,
                  child: FadeInUp(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildTitle(data,
                            maxWidth: width * 0.6,
                            maxHeight: heroHeight * 0.22,
                            align: TextAlign.center),
                        const SizedBox(height: 10),
                        _buildMeta(data, alignment: WrapAlignment.center),
                        const SizedBox(height: 14),
                        _buildPlayButton(data, expand: true),
                        if (_isMobilePlatform) _buildDownloadButton(data),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (data != null)
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
            child: FadeInUp(
              delay: const Duration(milliseconds: 60),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DescriptionText(text: data.description),
                  const SizedBox(height: 12),
                  _buildGenres(data),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildMobileListButton(data),
                      if (!_isMobilePlatform && !kIsWeb)
                        _buildDownloadIcon(data),
                      _buildShareAction(data),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Tablet / desktop layout: backdrop band, poster left, details right.
  // ---------------------------------------------------------------------
  Widget _buildWideHeader(
      BuildContext context, BoxConstraints constraints, Contentclass? data) {
    final size = MediaQuery.sizeOf(context);
    final short = Responsive.isShortHeight(context);
    final pad = Responsive.pagePadding(context);
    final contentWidth =
        constraints.maxWidth.clamp(0.0, Responsive.maxPageWidth) - pad * 2;
    final posterWidth = (contentWidth * 0.26).clamp(150.0, 300.0);
    final bandHeight = (size.height * 0.6).clamp(260.0, 560.0);
    final topOffset = short ? 16.0 : (bandHeight * 0.28).clamp(32.0, 140.0);
    final surface = Theme.of(context).colorScheme.surface;
    final backdrop = data?.backdrop ?? '';

    return Stack(
      // The band may extend below short headers; it fades into the page.
      clipBehavior: Clip.none,
      children: [
        // Full-bleed backdrop band fading into the page.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: bandHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (backdrop.isNotEmpty)
                CachedPoster(
                  imageUrl: backdrop,
                  alignment: Alignment.topCenter,
                  decodeWidth: constraints.maxWidth,
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.6, 1.0],
                    colors: [
                      surface.withValues(alpha: 0.35),
                      surface.withValues(alpha: 0.85),
                      surface,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        MaxWidthBox(
          maxWidth: Responsive.maxPageWidth,
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, topOffset, pad, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Poster card (Hero target).
                Container(
                  width: posterWidth,
                  height: posterWidth * 1.5,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: _buildPosterImage(data?.poster ?? widget.posterUrl,
                        decodeWidth: posterWidth),
                  ),
                ),
                SizedBox(width: Responsive.value(context,
                    compact: 20.0, medium: 24.0, expanded: 32.0, large: 40.0)),
                Expanded(
                  child: data == null
                      ? _buildHeaderSkeleton()
                      : FadeInUp(child: _buildWideDetails(data, contentWidth)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWideDetails(Contentclass data, double contentWidth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle(data, maxWidth: 420, maxHeight: 110),
        const SizedBox(height: 14),
        _buildMeta(data),
        const SizedBox(height: 12),
        _buildGenres(data),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _buildPlayButton(data),
            _buildAddToListButton(data),
            if (_isMobilePlatform)
              SizedBox(width: 220, child: _buildDownloadButton(data))
            else if (!kIsWeb)
              _buildDownloadIcon(data),
            IconButton.filledTonal(
              tooltip: 'Share',
              onPressed: () =>
                  ShareService.shareContent(data.id, data.type, data.title),
              icon: const Icon(Icons.share),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: DescriptionText(text: data.description),
        ),
      ],
    );
  }

  Widget _buildHeaderSkeleton() {
    return Skeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          SkeletonBox(width: 280, height: 40, radius: 8),
          SizedBox(height: 16),
          SkeletonBox(width: 180, height: 16, radius: 4),
          SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SkeletonBox(width: 140, height: 48, radius: 8),
              SkeletonBox(width: 150, height: 48, radius: 8),
            ],
          ),
          SizedBox(height: 24),
          SkeletonBox(height: 14, radius: 4),
          SizedBox(height: 8),
          SkeletonBox(height: 14, radius: 4),
          SizedBox(height: 8),
          SkeletonBox(width: 240, height: 14, radius: 4),
        ],
      ),
    );
  }

  /// Placeholder below the header while details load.
  Widget _buildDetailsSkeleton(BuildContext context) {
    if (Responsive.isTabletOrLarger(context)) {
      return const PosterRowSkeleton();
    }
    final pad = Responsive.pagePadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
      child: Skeleton(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            SkeletonBox(width: 200, height: 28, radius: 6),
            SizedBox(height: 16),
            SkeletonBox(height: 48, radius: 8),
            SizedBox(height: 20),
            SkeletonBox(height: 14, radius: 4),
            SizedBox(height: 8),
            SkeletonBox(height: 14, radius: 4),
            SizedBox(height: 8),
            SkeletonBox(width: 220, height: 14, radius: 4),
          ],
        ),
      ),
    );
  }

  /// Recommendations (movies) or episodes (TV) below the header.
  Widget _buildExtraSection(BuildContext context, Contentclass data) {
    if (data.type == ContentType.movie.value) {
      return MaxWidthBox(
        maxWidth: Responsive.maxPageWidth,
        child: HorizontalScrollList(
          title: "Recommendations",
          fetchMovies: () =>
              api.getRecommendations(id: widget.id, type: widget.type),
          showNumber: false,
        ),
      );
    }
    final pad = Responsive.pagePadding(context);
    return MaxWidthBox(
      maxWidth: Responsive.maxPageWidth,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, 24, pad, 0),
        child: EpisodesSection(data: data, initialSeason: selectedSeason),
      ),
    );
  }
}
