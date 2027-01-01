import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/class/trailer.dart';
import 'package:moviedex/api/contentproviders/contentprovider.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/components/horizontal_scroll_list.dart';
import 'package:moviedex/pages/search_page.dart';
import 'package:moviedex/pages/trailer_page.dart';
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
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/format_utils.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/error_widget.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/page_header.dart';
import 'package:moviedex/widgets/season_picker.dart';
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
  int selectedSeason = 1;
  ContentStore? storage;
  bool _isInList = false;
  bool _isProcessing = false;
  bool _isSharing = false;
  final M3U8DownloaderService _downloader = M3U8DownloaderService();
  bool _isLoadingStream = false;
  String? airDate;
  Future<Contentclass>? _detailsFuture;
  List<Trailer> _trailers = const [];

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

  Future<Contentclass> _loadDetails() async {
    final data = await api.getDetails(id: widget.id, type: widget.type);
    _loadTrailers(data);
    return data;
  }

  /// The trailer button stays hidden when this finds none or fails.
  Future<void> _loadTrailers(Contentclass data) async {
    try {
      final trailers = await api.getTrailers(
          id: widget.id, type: widget.type, language: data.language);
      if (mounted) setState(() => _trailers = trailers);
    } catch (e) {
      debugPrint('Could not load trailers: $e');
    }
  }

  void _openTrailers(Contentclass data) =>
      TrailerPage.open(context, title: data.title, trailers: _trailers);

  void _navigateToPlayer(Contentclass data) async {
    await _initStorage(); // Ensure storage is open

    if (!mounted) return;
    PlaybackLauncher.play(
      context,
      data: data,
      episode: int.tryParse((storage?.get("episode") ?? "E1")
              .toString()
              .replaceAll("E", "")) ??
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

  /// Shows download progress and returns a callback that closes the dialog.
  VoidCallback _showLoadingDialog(
      String message, ValueNotifier<bool> cancelled) {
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
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Preparing download…'),
                    const SizedBox(height: 4),
                    Text(message,
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white60)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cancel',
                icon: const Icon(AppIcons.close),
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

  Future<T?> _withDownloadLoading<T>(
    String message,
    Future<T> Function(ValueNotifier<bool>) load,
  ) async {
    final cancelled = ValueNotifier(false);
    final closeDialog = _showLoadingDialog(message, cancelled);
    try {
      final result = await load(cancelled);
      return cancelled.value || !mounted ? null : result;
    } finally {
      closeDialog();
      cancelled.dispose();
    }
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
          title: isTv ? '${data.title} ${existing.episodeLabel}' : data.title);
      return;
    }

    setState(() => _isLoadingStream = true);
    try {
      final provider = ContentProvider(
        title: widget.title,
        id: widget.id,
        type: widget.type,
        isAnime: data.isAnime,
        year: data.releaseYear(season: seasonNumber),
        releaseDate: data.releaseDate,
        isDownloadMode: true,
        episodeNumber: episodeNumber,
        seasonNumber: seasonNumber,
        airDate: airDate,
        animeEpisode: [],
      );
      final streams = isTv
          ? await _withDownloadLoading('Looking for a downloadable stream',
              (cancelled) async {
              final providers = await _loadDownloadProviders(provider);
              return _fetchDownloadStreams(providers, cancelled);
            })
          : await _chooseMovieDownloadStreams(provider);
      if (streams == null || !mounted) return;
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingStream = false);
    }
  }

  Future<List<Provider>> _loadDownloadProviders(
      ContentProvider provider) async {
    await provider.loadRiveProviders();
    return provider.providers;
  }

  Future<List<StreamClass>?> _chooseMovieDownloadStreams(
      ContentProvider provider) async {
    final providers = await _withDownloadLoading(
        'Loading providers', (_) => _loadDownloadProviders(provider));
    if (providers == null || !mounted) return null;

    const automatic = -1;
    final options = <int, String>{
      automatic: 'Automatic',
      for (final (index, source) in providers.indexed)
        index: source.name ?? 'Provider ${index + 1}',
    };
    String? message;
    while (mounted) {
      final choice =
          await _pickFromSheet('Download provider', options, message: message);
      if (choice == null || !mounted) return null;

      final streams = await _withDownloadLoading(
        'Looking for a downloadable stream',
        (cancelled) => _fetchDownloadStreams(
          choice == automatic ? providers : [providers[choice]],
          cancelled,
        ),
      );
      if (streams == null || streams.isNotEmpty) return streams;
      message = choice == automatic
          ? 'No provider returned a downloadable stream.'
          : '${options[choice]} did not return a downloadable stream.';
    }
    return null;
  }

  /// Returns the first usable streams from the requested providers.
  Future<List<StreamClass>> _fetchDownloadStreams(
    List<Provider> providers,
    ValueNotifier<bool> cancelled,
  ) async {
    for (final source in providers) {
      if (cancelled.value) return [];
      try {
        final result =
            await source.getStream().timeout(const Duration(seconds: 25));
        final usable = result
            .where(
                (s) => !s.isError && (s.url.isNotEmpty || s.sources.isNotEmpty))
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
    final sources = stream.sources.where((s) => s.url.isNotEmpty).toList();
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

    await _downloader.startDownload(
      context,
      sourceUrl,
      data.title,
      data,
      quality,
      episodeNumber: episodeNumber,
      seasonNumber: seasonNumber,
      headers: stream.headersFor(sourceUrl),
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

  Future<String?> _showQualityDialog(StreamClass stream) => _pickFromSheet(
        'Choose quality',
        {
          for (final s in stream.sources)
            s.quality: FormatUtils.formatQuality(s.quality),
        },
      );

  Future<String?> _showLanguageDialog(List<StreamClass> streams) =>
      _pickFromSheet(
        'Choose language',
        {for (final s in streams) s.language: s.language},
      );

  /// Glass sheet with one row per entry (value -> label).
  Future<T?> _pickFromSheet<T>(String title, Map<T, String> options,
      {String? message}) {
    return showGlassSheet<T>(
      context,
      title: title,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          if (message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
              child: Text(message),
            ),
          for (final option in options.entries)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 22),
              title: Text(option.value),
              trailing: const Icon(AppIcons.chevronRight, size: 16),
              onTap: () => Navigator.pop(context, option.key),
            ),
        ],
      ),
    );
  }

  Future<void> _showEpisodeDownloadDialog(Contentclass data) async {
    final seasons = data.seasons?.length ?? 0;
    if (seasons == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No episodes available for download')),
      );
      return;
    }
    final picked = await showGlassSheet<(int, int)>(
      context,
      maxHeightFactor: 0.9,
      builder: (_) => _EpisodeDownloadSheet(
        contentId: data.id,
        seasons: seasons,
        initialSeason: selectedSeason.clamp(1, seasons),
      ),
    );
    if (picked == null || !mounted) return;
    await _handleDownload(data,
        seasonNumber: picked.$1, episodeNumber: picked.$2);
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
          content:
              Text(_isInList ? 'Added to My List' : 'Removed from My List'),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update My List: $e'),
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
              _isInList ? AppIcons.check : AppIcons.add,
              key: ValueKey(_isInList),
              size: size,
              color: Colors.white,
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
      borderRadius: BorderRadius.circular(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 80),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 36, child: Center(widthFactor: 1, child: icon)),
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
      icon: _listIcon(size: 27),
      label: _isInList ? "In My List" : "Add to List",
      onPressed: _isProcessing ? null : () => _toggleList(data),
    );
  }

  Widget _buildDesktopDownload(Contentclass data, {bool inline = false}) {
    return DownloadIconWidget(
      contentId: data.id,
      data: data,
      onDownload: (data) => _handleDownload(data),
      inline: inline,
      isLoadingStream: _isLoadingStream,
    );
  }

  Widget _buildDownloadButton(Contentclass data, {bool expand = true}) {
    return DownloadButtonWidget(
      data: data,
      onDownloadStarted: () => _handleDownload(data),
      isLoadingStream: _isLoadingStream,
      expand: expand,
    );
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
    _detailsFuture ??= _loadDetails();

    return FutureBuilder<Contentclass>(
      future: _detailsFuture,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final seasons = data?.seasons;
        if (airDate == null &&
            seasons != null &&
            selectedSeason >= 1 &&
            selectedSeason <= seasons.length) {
          airDate = seasons[selectedSeason - 1].airDate;
        }
        final backdrop = data?.backdrop ?? '';
        return AmbientScaffold(
          imageUrl: backdrop.isNotEmpty ? backdrop : widget.posterUrl,
          body: Stack(
            children: [
              Positioned.fill(
                child: snapshot.hasError
                    ? ContentErrorWidget(
                        error: snapshot.error.toString(),
                        onRetry: () =>
                            setState(() => _detailsFuture = _loadDetails()),
                      )
                    : _buildScroll(
                        snapshot.connectionState == ConnectionState.waiting
                            ? null
                            : data),
              ),
              _buildTopBar(),
            ],
          ),
        );
      },
    );
  }

  /// Floating back and search buttons.
  Widget _buildTopBar() {
    final pad = Responsive.pagePadding(context);
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
          // One blur for both buttons.
          child: BackdropGroup(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GlassIconButton(
                  icon: AppIcons.back,
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                GlassIconButton(
                  icon: AppIcons.search,
                  tooltip: 'Search',
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SearchPage())),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScroll(Contentclass? data) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Side-by-side layout from 600dp (tablets, desktop, landscape
        // phones); stacked hero layout on phones.
        final wide = constraints.maxWidth >= Responsive.compactMax;
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              wide
                  ? _buildWideHeader(context, constraints, data)
                  : _buildCompactHeader(context, constraints, data),
              if (data == null)
                _buildDetailsSkeleton(context)
              else
                FadeInUp(child: _buildExtraSection(context, data)),
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
            ],
          ),
        );
      },
    );
  }

  /// Fades the lower part of artwork into the ambient page background.
  Widget _fadeOut({required Widget child, required List<double> stops}) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: stops,
        colors: const [Colors.white, Colors.transparent],
      ).createShader(rect),
      child: child,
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
        ? const ColoredBox(color: Color(0xFF18181B))
        : Stack(
            fit: StackFit.expand,
            children: [
              // The poster from the previous page is already cached: show it
              // until the sharper one has loaded.
              CachedPoster(
                  imageUrl: widget.posterUrl ?? url, decodeWidth: decodeWidth),
              if (widget.posterUrl != null && widget.posterUrl != url)
                CachedPoster(
                  imageUrl: url,
                  decodeWidth: decodeWidth,
                  showPlaceholder: false,
                  showError: false,
                ),
            ],
          );
    return MaybeHero(tag: widget.heroTag, child: image);
  }

  Widget _buildTitle(Contentclass data,
      {required double maxWidth, required double maxHeight, TextAlign? align}) {
    final style = TextStyle(
      color: Colors.white,
      fontSize: Responsive.value(context,
          compact: 34.0, medium: 38.0, expanded: 46.0, large: 56.0),
      fontWeight: FontWeight.w700,
      letterSpacing: -1,
      height: 1.05,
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
        // The API stores a small logo; this is shown large.
        logo.replaceFirst('/w342/', '/w500/'),
        fit: BoxFit.contain,
        alignment:
            align == TextAlign.center ? Alignment.center : Alignment.centerLeft,
        errorBuilder: (_, __, ___) => text,
      ),
    );
  }

  Widget _buildPlayButton(Contentclass data, {bool expand = false}) =>
      GlassButton(
        primary: true,
        expand: expand,
        icon: AppIcons.play,
        label: _playLabel,
        onPressed: () => _navigateToPlayer(data),
      );

  /// Rating / year / type / seasons, and optionally the main genres.
  Widget _buildMeta(Contentclass data,
      {WrapAlignment? alignment, bool showGenres = false}) {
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
            const Icon(AppIcons.star, color: Color(0xFFFFC857), size: 15),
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
      if (showGenres && data.genres.isNotEmpty)
        Text(data.genres.take(3).join(', '), style: style),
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('$genre',
                style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ),
      ],
    );
  }

  Future<void> _share(BuildContext context, Contentclass data) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await ShareService.shareContent(context, data);
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Widget _buildShareAction(Contentclass data, {bool wide = false}) {
    return Builder(
      builder: (context) {
        final label = _isSharing ? 'Preparing…' : 'Share';
        final onPressed = _isSharing ? null : () => _share(context, data);
        if (wide) {
          return GlassButton.icon(
            icon: AppIcons.share,
            label: label,
            onPressed: onPressed,
          );
        }
        return _buildIconAction(
          icon: const Icon(AppIcons.share, color: Colors.white, size: 26),
          label: label,
          onPressed: onPressed,
        );
      },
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
              _fadeOut(
                stops: const [0.45, 1],
                child: _buildPosterImage(data?.poster ?? widget.posterUrl,
                    decodeWidth: width),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.35, 0.75, 1.0],
                    colors: [
                      Colors.transparent,
                      surface.withValues(alpha: 0.66),
                      Colors.transparent,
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
                        if (_isMobilePlatform) ...[
                          const SizedBox(height: 10),
                          _buildDownloadButton(data),
                        ],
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
                        _buildDesktopDownload(data),
                      _buildShareAction(data),
                      if (_trailers.isNotEmpty)
                        _buildIconAction(
                          icon: const Icon(AppIcons.film,
                              color: Colors.white, size: 26),
                          label: 'Trailer',
                          onPressed: () => _openTrailers(data),
                        ),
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
  // Tablet / desktop layout: backdrop on the right, details bottom-left.
  // ---------------------------------------------------------------------
  Widget _buildWideHeader(
      BuildContext context, BoxConstraints constraints, Contentclass? data) {
    final short = Responsive.isShortHeight(context);
    final pad = Responsive.pagePadding(context);
    final width = constraints.maxWidth;
    final roomy = width >= Responsive.mediumMax;
    // Leaves the top of the next section visible as a cue to scroll.
    final heroHeight =
        (MediaQuery.sizeOf(context).height * 0.76).clamp(260.0, 820.0);
    // Clears the floating back / search buttons.
    final topOffset = MediaQuery.paddingOf(context).top + (short ? 72.0 : 88.0);

    return Stack(
      children: [
        if (data != null)
          Positioned.fill(
            // Shifted right so the artwork's subject clears the text.
            left: roomy ? width * 0.2 : 0,
            child: _buildWideArtwork(data, width, heroHeight, pad, roomy),
          ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: heroHeight),
          child: MaxWidthBox(
            maxWidth: Responsive.maxPageWidth,
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, topOffset, pad, 8),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: data == null
                      ? _buildHeaderSkeleton()
                      : FadeInUp(child: _buildWideDetails(data)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Backdrop melting into the page on its left and bottom edges, or the
  /// poster card for titles without a backdrop.
  Widget _buildWideArtwork(Contentclass data, double width, double heroHeight,
      double pad, bool roomy) {
    if (data.backdrop.isEmpty) {
      if (!roomy || data.poster.isEmpty) return const SizedBox.shrink();
      final height = heroHeight * 0.72;
      return Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: EdgeInsets.only(right: pad, bottom: 8),
          child: CachedPoster(
            imageUrl: data.poster,
            width: height / 1.5,
            height: height,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      );
    }
    final surface = Theme.of(context).colorScheme.surface;
    return _fadeOut(
      stops: const [0.5, 1],
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(
          stops: const [0, 0.55],
          colors: [
            roomy ? Colors.transparent : Colors.white,
            Colors.white,
          ],
        ).createShader(rect),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedPoster(
              imageUrl: data.backdrop,
              alignment: Alignment.topCenter,
              decodeWidth: width,
              showPlaceholder: false,
              showError: false,
            ),
            // Keeps the text readable over bright artwork.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  stops: [0, roomy ? 0.65 : 1],
                  colors: [
                    surface.withValues(alpha: 0.85),
                    surface.withValues(alpha: roomy ? 0 : 0.35),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWideDetails(Contentclass data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle(data, maxWidth: 400, maxHeight: 120),
        const SizedBox(height: 18),
        _buildMeta(data, showGenres: true),
        const SizedBox(height: 12),
        DescriptionText(text: data.description),
        const SizedBox(height: 22),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _buildPlayButton(data),
            if (_isMobilePlatform)
              _buildDownloadButton(data, expand: false)
            else if (!kIsWeb)
              _buildDesktopDownload(data, inline: true),
            if (_trailers.isNotEmpty)
              GlassButton(
                icon: AppIcons.film,
                label: 'Trailer',
                onPressed: () => _openTrailers(data),
              ),
            GlassButton.icon(
              leading: _listIcon(size: 20),
              label: _isInList ? 'Remove from My List' : 'Add to My List',
              onPressed: _isProcessing ? null : () => _toggleList(data),
            ),
            _buildShareAction(data, wide: true),
          ],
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
              SkeletonBox(width: 110, height: 48, radius: 12),
              SkeletonBox(width: 150, height: 48, radius: 12),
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
            SkeletonBox(height: 52, radius: 26),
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
        // Full width, so short content (an empty season) stays left-aligned.
        child: SizedBox(
          width: double.infinity,
          child: EpisodesSection(data: data, initialSeason: selectedSeason),
        ),
      ),
    );
  }
}

/// Season picker and episode list for downloads. Pops with (season, episode).
class _EpisodeDownloadSheet extends StatefulWidget {
  final int contentId;
  final int seasons;
  final int initialSeason;
  const _EpisodeDownloadSheet({
    required this.contentId,
    required this.seasons,
    required this.initialSeason,
  });

  @override
  State<_EpisodeDownloadSheet> createState() => _EpisodeDownloadSheetState();
}

class _EpisodeDownloadSheetState extends State<_EpisodeDownloadSheet> {
  final Api _api = Api();
  late int _season = widget.initialSeason;
  late Future<List<Episode>> _episodes = _load();

  Future<List<Episode>> _load() async => List<Episode>.from(
      await _api.getEpisodes(id: widget.contentId, season: _season) as List);

  void _select(int season) => setState(() {
        _season = season;
        _episodes = _load();
      });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Text('Download episodes',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              SeasonPicker(
                season: _season,
                count: widget.seasons,
                onChanged: _select,
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Episode>>(
            future: _episodes,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ContentErrorWidget(
                  error: snapshot.error.toString(),
                  onRetry: () => _select(_season),
                );
              }
              final episodes = snapshot.data ?? const <Episode>[];
              if (episodes.isEmpty) {
                return const StatusView(
                  compact: true,
                  icon: AppIcons.tv,
                  title: 'No episodes in this season yet',
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: episodes.length,
                itemBuilder: (context, i) => _tile(episodes[i]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tile(Episode episode) {
    final downloaded = DownloadsManager.instance.hasEpisodeDownload(
      widget.contentId,
      episodeNumber: episode.episode,
      seasonNumber: _season,
    );
    return ListTile(
      enabled: !downloaded,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 96,
          height: 54,
          child: CachedPoster(imageUrl: episode.image, decodeWidth: 96),
        ),
      ),
      title: Text('${episode.episode}. ${episode.name}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        downloaded ? 'Downloaded' : episode.description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Icon(
        downloaded ? AppIcons.checkCircle : AppIcons.download,
        semanticLabel: downloaded ? 'Downloaded' : 'Download',
      ),
      onTap: () => Navigator.pop(context, (_season, episode.episode)),
    );
  }
}
