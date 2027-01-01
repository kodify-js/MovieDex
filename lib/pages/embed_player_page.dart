// MovieDex - Web (embed) player
//
// Plays a title through a third-party embed server inside a WebView. Used when
// native stream extraction fails or when the user prefers the web player.
//
// Part of MovieDex - MIT Licensed

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/api/embed/embed_bridge.dart';
import 'package:moviedex/api/embed/embed_servers.dart';
import 'package:moviedex/pages/watch_page.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/content_store.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

class EmbedPlayerPage extends StatefulWidget {
  final Contentclass data;
  final int? season;
  final int? episode;

  /// Embed server id; defaults to the server chosen in settings.
  final String? serverId;

  /// Passed on when switching to the native player.
  final String? airDate;

  /// Where to start instead of the saved position.
  final Duration? startAt;

  const EmbedPlayerPage({
    super.key,
    required this.data,
    this.season,
    this.episode,
    this.serverId,
    this.airDate,
    this.startAt,
  });

  /// Whether the in-app web player works on this platform.
  static bool get isSupported {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  /// Builds the embed URL for [data] on [server] (or the preferred server).
  static String buildUrl(
    Contentclass data, {
    EmbedServer? server,
    int? season,
    int? episode,
    Color? accent,
    Duration? startAt,
  }) {
    final s = server ?? EmbedServers.preferred;
    final isTv = data.type == ContentType.tv.value;
    return s.buildUrl(
      tmdbId: data.id,
      type: data.type,
      season: isTv ? (season ?? 1) : null,
      episode: isTv ? (episode ?? 1) : null,
      accent: accent == null ? null : _hex(accent),
      startAt: startAt,
      autoNext: SettingsService.instance.isAutoPlayNext,
    );
  }

  /// [color] as RRGGBB.
  static String _hex(Color color) => (color.toARGB32() & 0xFFFFFF)
      .toRadixString(16)
      .padLeft(6, '0')
      .toUpperCase();

  /// Opens [url] in the external browser. Returns false when it failed.
  static Future<bool> openExternally(String url) async {
    try {
      return await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Could not open $url: $e');
      return false;
    }
  }

  @override
  State<EmbedPlayerPage> createState() => _EmbedPlayerPageState();
}

class _EmbedPlayerPageState extends State<EmbedPlayerPage>
    with WidgetsBindingObserver {
  static const _desktopUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const _androidUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';
  static const _iosUserAgent =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_6 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/131.0.6778.73 '
      'Mobile/15E148 Safari/604.1';

  /// Neuters window.open so pop-unders can't open new windows / navigate.
  static const _popupBlockerJs = '''
(function () {
  try {
    var noop = function () { return null; };
    Object.defineProperty(window, 'open', { value: noop, writable: false, configurable: false });
  } catch (e) {
    try { window.open = function () { return null; }; } catch (_) {}
  }
  try {
    var frames = document.querySelectorAll('iframe');
    for (var i = 0; i < frames.length; i++) {
      try { frames[i].contentWindow.open = function () { return null; }; } catch (_) {}
    }
  } catch (_) {}
})();
''';

  WebViewController? _controller;
  late EmbedServer _server;
  late String _currentUrl;

  int? _season;
  int? _episode;
  List<Episode>? _episodes;
  ContentStore? _storage;

  late final Color _accent;

  /// Counts page loads; events from an earlier one are ignored.
  int _loadId = 0;

  /// Where the page being loaded should start.
  Duration? _startAt;

  /// Position handed over by the native player, for the first episode only.
  late Duration? _handedOver = widget.startAt;

  /// The native player is taking over this page's place.
  bool _switching = false;

  /// Last known position in the current movie or episode.
  Duration? _position;
  Duration? _duration;
  Duration? _savedPosition;
  bool _historyRecorded = false;

  int _progress = 0;
  bool _loading = true;
  String? _error;

  bool _barVisible = true;
  Timer? _hideTimer;

  /// Hosts allowed for main-frame navigation (server host + its subdomains).
  final Set<String> _allowedHosts = {};

  /// One cross-host redirect is tolerated during the very first load (some
  /// servers redirect to a mirror domain). Reset when switching servers.
  bool _initialLoadFinished = false;
  bool _initialRedirectUsed = false;

  DateTime _lastBlockedToast = DateTime.fromMillisecondsSinceEpoch(0);

  /// Android "fullscreen" video widget from the page (custom view).
  Widget? _customWidget;
  VoidCallback? _hideCustomWidget;

  bool get _isTv => widget.data.type == ContentType.tv.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _season = _isTv ? (widget.season ?? 1) : null;
    _episode = _isTv ? (widget.episode ?? 1) : null;
    _server = widget.serverId != null
        ? EmbedServers.byId(widget.serverId)
        : EmbedServers.preferred;
    _accent = context.read<ThemeProvider>().accentColor;
    _startAt = _resumePoint();
    _currentUrl = _buildUrl();

    if (!EmbedPlayerPage.isSupported) return;

    _enterFullScreen();
    if (SettingsService.instance.keepScreenOn) {
      WakelockPlus.enable().catchError((_) {});
    }
    _initController();
    _scheduleHide();
    _openStorage();
    if (_isTv) _loadEpisodes();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    unawaited(_saveProgress(flush: true));
    if (EmbedPlayerPage.isSupported) {
      if (!_switching) WakelockPlus.disable().catchError((_) {});
      // Stop any audio still playing in the page.
      try {
        _controller
            ?.loadHtmlString('<html><body></body></html>')
            .catchError((Object _) {});
      } catch (_) {}
      // The native player has already set these up for itself.
      if (!_switching) restoreUiAfterPlayer();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && EmbedPlayerPage.isSupported) {
      _enterFullScreen();
    } else if (state == AppLifecycleState.paused) {
      unawaited(_saveProgress(flush: true));
    }
  }

  // ---------------------------------------------------------------------------
  // Setup
  // ---------------------------------------------------------------------------

  void _enterFullScreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky,
        overlays: []).catchError((_) {});
    if (Platform.isAndroid || Platform.isIOS) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]).catchError((_) {});
    }
  }

  String get _userAgent {
    if (Platform.isAndroid) return _androidUserAgent;
    if (Platform.isIOS) return _iosUserAgent;
    return _desktopUserAgent;
  }

  void _initController() {
    final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller = WebViewController.fromPlatformCreationParams(params);
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(_userAgent)
      ..addJavaScriptChannel(EmbedBridge.channel,
          onMessageReceived: (message) => _onPlayerMessage(message.message))
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigationRequest,
        onPageStarted: (_) {
          if (!mounted) return;
          setState(() {
            _loading = true;
            _error = null;
          });
        },
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _progress = progress);
        },
        onPageFinished: (_) {
          _initialLoadFinished = true;
          _controller
              ?.runJavaScript(EmbedBridge.script(
                _server,
                load: _loadId,
                // Once it has played, the player may have moved on by itself.
                startAt: _position == null ? _startAt : null,
                accent: EmbedPlayerPage._hex(_accent),
              ))
              .catchError((Object _) {});
          if (SettingsService.instance.embedBlockPopups) {
            _controller
                ?.runJavaScript(_popupBlockerJs)
                .catchError((Object _) {});
          }
          if (!mounted) return;
          setState(() => _loading = false);
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame != true) return;
          // -999 on Apple = navigation cancelled (e.g. by our own blocker).
          if (error.errorCode == -999) return;
          if (!mounted) return;
          setState(() {
            _loading = false;
            _error = error.description.isNotEmpty
                ? error.description
                : 'The page failed to load (${error.errorCode}).';
          });
        },
      ));

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      platform.setCustomWidgetCallbacks(
        onShowCustomWidget: (widget, onHidden) {
          if (!mounted) return;
          setState(() {
            _customWidget = widget;
            _hideCustomWidget = onHidden;
          });
        },
        onHideCustomWidget: () {
          if (!mounted) return;
          setState(() {
            _customWidget = null;
            _hideCustomWidget = null;
          });
        },
      );
    } else if (platform is WebKitWebViewController) {
      platform.setAllowsBackForwardNavigationGestures(false);
    }

    _controller = controller;
    _load(initial: true);
  }

  Future<void> _openStorage() async {
    try {
      _storage = await ContentStore.open(
          id: widget.data.id,
          type: widget.data.type,
          legacyTitle: widget.data.title);
      await _saveEpisodeProgress();
    } catch (e) {
      debugPrint('EmbedPlayer: could not open storage: $e');
    }
  }

  Future<void> _saveEpisodeProgress() async {
    if (!_isTv) return;
    try {
      await _storage?.put('season', 'S${_season ?? 1}');
      await _storage?.put('episode', 'E${_episode ?? 1}');
    } catch (e) {
      debugPrint('EmbedPlayer: could not save progress: $e');
    }
  }

  Future<void> _loadEpisodes() async {
    final season = _season;
    if (season == null) return;
    try {
      final List<Episode> list =
          await Api().getEpisodes(id: widget.data.id, season: season);
      if (!mounted || season != _season) return;
      setState(() => _episodes = list);
    } catch (e) {
      debugPrint('EmbedPlayer: could not load episodes: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Playback progress
  // ---------------------------------------------------------------------------

  /// Where to start: the position reached on this page (when changing server
  /// or reloading), or the one saved in Continue Watching.
  Duration? _resumePoint() {
    final position = _position;
    final duration = _duration;
    if (position != null) {
      final finished = duration != null && position >= duration * 0.95;
      return finished ? null : position;
    }
    if (_handedOver != null) return _handedOver;
    if (!SettingsService.instance.resumePlayback) return null;
    return WatchHistoryService.instance
        .resumePosition(widget.data, season: _season, episode: _episode);
  }

  void _onPlayerMessage(String raw) {
    final event = EmbedEvent.parse(raw);
    if (!mounted || event == null || event.load != _loadId) return;
    if (event.tmdbId != null && event.tmdbId != widget.data.id) return;

    if (event.kind == EmbedEventKind.failed) {
      _offerNextServer();
      return;
    }
    if (_isTv && event.season != null && event.episode != null) {
      if (event.season != _season || event.episode != _episode) {
        if (!event.tracksEpisode) return;
        _followEpisode(event.season!, event.episode!);
      }
    }

    // Players start at zero before they jump to the resume point.
    final position = event.position;
    if (position != null && position >= const Duration(seconds: 5)) {
      _position = position;
      _duration = event.duration ?? _duration;
      if (position >= const Duration(seconds: 30)) {
        unawaited(_recordWatchHistory());
      }
    }
    final ended = event.kind == EmbedEventKind.ended;
    unawaited(_saveProgress(
        flush: ended || event.kind == EmbedEventKind.paused));

    if (ended &&
        !_server.playsNextEpisode &&
        SettingsService.instance.isAutoPlayNext &&
        (_episodes?.isNotEmpty ?? false) &&
        _hasNext) {
      unawaited(_nextEpisode());
    }
  }

  /// Catches up with an episode picked inside the player, without reloading.
  void _followEpisode(int season, int episode) {
    final seasonChanged = season != _season;
    unawaited(_saveProgress(flush: true));
    setState(() {
      _season = season;
      _episode = episode;
      _resetProgress();
      _startAt = null;
      _currentUrl = _buildUrl();
      if (seasonChanged) _episodes = null;
    });
    unawaited(_saveEpisodeProgress());
    if (seasonChanged) unawaited(_loadEpisodes());
  }

  void _resetProgress() {
    _handedOver = null;
    _position = null;
    _duration = null;
    _savedPosition = null;
  }

  Future<void> _saveProgress({bool flush = false}) async {
    final position = _position;
    final duration = _duration;
    if (position == null || duration == null || duration <= Duration.zero) {
      return;
    }
    final saved = _savedPosition;
    if (position == saved) {
      if (flush) WatchHistoryService.instance.flushPendingProgressSync();
      return;
    }
    if (!flush &&
        saved != null &&
        (position - saved).abs() < const Duration(seconds: 5)) {
      return;
    }
    _savedPosition = position;
    try {
      await WatchHistoryService.instance.savePlaybackProgress(
        widget.data,
        season: _season,
        episode: _episode,
        position: position,
        duration: duration,
        syncNow: flush,
      );
    } catch (e) {
      debugPrint('EmbedPlayer: could not save position: $e');
    }
  }

  Future<void> _recordWatchHistory() async {
    if (_historyRecorded || SettingsService.instance.isIncognito) return;
    _historyRecorded = true;
    try {
      await WatchHistoryService.instance.addToHistory(widget.data);
    } catch (e) {
      _historyRecorded = false;
      debugPrint('EmbedPlayer: could not save watch history: $e');
    }
  }

  /// The player keeps its own message on screen, so its server menu stays
  /// usable.
  void _offerNextServer() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text('${_server.name} can\'t play this title'),
      behavior: SnackBarBehavior.floating,
      action: SnackBarAction(
        label: 'Try next server',
        onPressed: () {
          if (mounted) _tryNextServer();
        },
      ),
    ));
  }

  // ---------------------------------------------------------------------------
  // Navigation / loading
  // ---------------------------------------------------------------------------

  String _buildUrl() => EmbedPlayerPage.buildUrl(widget.data,
      server: _server,
      season: _season,
      episode: _episode,
      accent: _accent,
      startAt: _startAt);

  void _resetAllowedHosts() {
    _allowedHosts.clear();
    final serverHost = _server.host.toLowerCase();
    if (serverHost.isNotEmpty) _allowedHosts.add(serverHost);
    final urlHost = Uri.tryParse(_currentUrl)?.host.toLowerCase() ?? '';
    if (urlHost.isNotEmpty) _allowedHosts.add(urlHost);
    _initialLoadFinished = false;
    _initialRedirectUsed = false;
  }

  void _load({bool initial = false}) {
    _startAt = _resumePoint();
    _currentUrl = _buildUrl();
    _loadId++;
    _resetAllowedHosts();
    _loading = true;
    _progress = 0;
    _error = null;
    if (!initial && mounted) setState(() {});
    _controller?.loadRequest(Uri.parse(_currentUrl)).catchError((Object e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    });
  }

  bool _isAllowedHost(String host) {
    host = host.toLowerCase();
    for (final allowed in _allowedHosts) {
      final bare = allowed.startsWith('www.') ? allowed.substring(4) : allowed;
      if (host == allowed || host == bare || host.endsWith('.$bare')) {
        return true;
      }
    }
    return false;
  }

  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    if (!SettingsService.instance.embedBlockPopups) {
      return NavigationDecision.navigate;
    }
    // Players nest iframes from other hosts; never interfere with those.
    if (!request.isMainFrame) return NavigationDecision.navigate;

    final uri = Uri.tryParse(request.url);
    if (uri == null) return _block();
    if (uri.scheme == 'about' || uri.scheme == 'data' || uri.scheme == 'blob') {
      return NavigationDecision.navigate;
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') return _block();
    if (_isAllowedHost(uri.host)) return NavigationDecision.navigate;

    // Tolerate a single server-side redirect to a mirror domain while the
    // first page is still loading.
    if (!_initialLoadFinished && !_initialRedirectUsed) {
      _initialRedirectUsed = true;
      _allowedHosts.add(uri.host.toLowerCase());
      return NavigationDecision.navigate;
    }
    return _block();
  }

  NavigationDecision _block() {
    final now = DateTime.now();
    if (mounted && now.difference(_lastBlockedToast).inSeconds >= 4) {
      _lastBlockedToast = now;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: const Text('Blocked a pop-up'),
          duration: const Duration(milliseconds: 1500),
          behavior: SnackBarBehavior.floating,
          width: 180,
          backgroundColor: Colors.black.withValues(alpha: 0.75),
        ),
      );
    }
    return NavigationDecision.prevent;
  }

  void _switchServer(EmbedServer server) {
    if (!mounted) return;
    setState(() {
      _server = server;
    });
    _load();
  }

  void _tryNextServer() {
    final servers = EmbedServers.all;
    final index = servers.indexWhere((s) => s.id == _server.id);
    _switchServer(servers[(index + 1) % servers.length]);
  }

  // ---------------------------------------------------------------------------
  // Episodes
  // ---------------------------------------------------------------------------

  List<int> get _seasonNumbers {
    final seasons = widget.data.seasons
            ?.map((s) => s.season)
            .where((s) => s > 0)
            .toSet()
            .toList() ??
        <int>[];
    seasons.sort();
    return seasons;
  }

  bool get _hasPrevious {
    if (!_isTv) return false;
    if ((_episode ?? 1) > 1) return true;
    final seasons = _seasonNumbers;
    return seasons.isNotEmpty && seasons.first < (_season ?? 1);
  }

  bool get _hasNext {
    if (!_isTv) return false;
    final episodes = _episodes;
    if (episodes == null || episodes.isEmpty) return true;
    final last = episodes.map((e) => e.episode).reduce((a, b) => a > b ? a : b);
    if ((_episode ?? 1) < last) return true;
    return _seasonNumbers.any((s) => s > (_season ?? 1));
  }

  Future<void> _goToEpisode(int season, int episode) async {
    final seasonChanged = season != _season;
    unawaited(_saveProgress(flush: true));
    setState(() {
      _season = season;
      _episode = episode;
      _resetProgress();
      if (seasonChanged) _episodes = null;
    });
    _load();
    _showBar();
    await _saveEpisodeProgress();
    if (seasonChanged) await _loadEpisodes();
  }

  Future<void> _previousEpisode() async {
    final episode = _episode ?? 1;
    final season = _season ?? 1;
    if (episode > 1) {
      await _goToEpisode(season, episode - 1);
      return;
    }
    final earlier = _seasonNumbers.where((s) => s < season).toList();
    if (earlier.isEmpty) return;
    final prevSeason = earlier.last;
    int lastEpisode = 1;
    try {
      final List<Episode> list =
          await Api().getEpisodes(id: widget.data.id, season: prevSeason);
      if (list.isNotEmpty) {
        lastEpisode =
            list.map((e) => e.episode).reduce((a, b) => a > b ? a : b);
      }
    } catch (_) {}
    if (!mounted) return;
    await _goToEpisode(prevSeason, lastEpisode);
  }

  Future<void> _nextEpisode() async {
    final episode = _episode ?? 1;
    final season = _season ?? 1;
    final episodes = _episodes;
    if (episodes == null || episodes.isEmpty) {
      await _goToEpisode(season, episode + 1);
      return;
    }
    final last = episodes.map((e) => e.episode).reduce((a, b) => a > b ? a : b);
    if (episode < last) {
      await _goToEpisode(season, episode + 1);
      return;
    }
    final later = _seasonNumbers.where((s) => s > season).toList();
    if (later.isEmpty) return;
    await _goToEpisode(later.first, 1);
  }

  // ---------------------------------------------------------------------------
  // Overlay bar
  // ---------------------------------------------------------------------------

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _barVisible = false);
    });
  }

  void _showBar() {
    if (!mounted) return;
    setState(() => _barVisible = true);
    _scheduleHide();
  }

  Future<void> _showServerSheet() async {
    _hideTimer?.cancel();
    final servers = EmbedServers.all;
    final selected = await showModalBottomSheet<EmbedServer>(
      context: context,
      backgroundColor: const Color(0xFF181818),
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetContext).size.height * 0.85),
            child: ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Choose a server',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold)),
                ),
                for (final server in servers)
                  ListTile(
                    dense: true,
                    title: Text(server.name,
                        style: const TextStyle(color: Colors.white)),
                    subtitle: Text(server.host,
                        style: const TextStyle(color: Colors.white54)),
                    trailing: server.id == _server.id
                        ? Icon(Icons.check,
                            color: Theme.of(sheetContext).colorScheme.primary)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(server),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    if (selected != null && selected.id != _server.id) {
      _switchServer(selected);
    }
    _scheduleHide();
  }

  String get _titleText {
    if (!_isTv) return widget.data.title;
    final s = (_season ?? 1).toString().padLeft(2, '0');
    final e = (_episode ?? 1).toString().padLeft(2, '0');
    return '${widget.data.title} · S${s}E$e';
  }

  /// Continues in the native player from the same place.
  void _useNativePlayer() {
    if (_switching) return;
    _switching = true;
    if (EmbedPlayerPage.isSupported) {
      unawaited(_saveProgress(flush: true));
      WakelockPlus.disable().catchError((_) {});
    }
    final episode =
        _episodes?.where((item) => item.episode == _episode).firstOrNull;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => WatchPage(
        data: widget.data,
        seasonNumber: _season,
        episodeNumber: _episode,
        airDate: widget.airDate,
        title: episode?.name ?? widget.data.title,
        startAt: _position ?? _handedOver,
      ),
    ));
  }

  void _handleBack() {
    if (_customWidget != null) {
      _hideCustomWidget?.call();
      setState(() {
        _customWidget = null;
        _hideCustomWidget = null;
      });
      return;
    }
    Navigator.of(context).maybePop();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (!EmbedPlayerPage.isSupported) return _buildUnsupported(context);

    return PopScope(
      canPop: _customWidget == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(
              child: _controller == null
                  ? const SizedBox.shrink()
                  : WebViewWidget(controller: _controller!),
            ),
            if (_loading && _error == null) _buildLoading(),
            if (_error != null) _buildError(),
            // Invisible strip at the top edge that brings the bar back.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 20,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _showBar,
              ),
            ),
            if (!_barVisible) _buildHandle(),
            _buildTopBar(),
            if (_customWidget != null)
              Positioned.fill(
                child: ColoredBox(color: Colors.black, child: _customWidget),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHandle() {
    return Positioned(
      top: 4,
      left: 0,
      right: 0,
      child: Center(
        child: GestureDetector(
          onTap: _showBar,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.keyboard_arrow_down,
                size: 18, color: Colors.white70),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      top: _barVisible ? 0 : -80,
      left: 0,
      right: 0,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 220),
        opacity: _barVisible ? 1 : 0,
        child: IgnorePointer(
          ignoring: !_barVisible,
          child: Listener(
            onPointerDown: (_) => _scheduleHide(),
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.85),
                    Colors.black.withValues(alpha: 0.0),
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: _handleBack,
                    ),
                    Expanded(
                      child: Text(
                        _titleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (_isTv) ...[
                      IconButton(
                        tooltip: 'Previous episode',
                        icon: const Icon(Icons.skip_previous,
                            color: Colors.white),
                        onPressed: _hasPrevious ? _previousEpisode : null,
                      ),
                      IconButton(
                        tooltip: 'Next episode',
                        icon: const Icon(Icons.skip_next, color: Colors.white),
                        onPressed: _hasNext ? _nextEpisode : null,
                      ),
                    ],
                    TextButton.icon(
                      onPressed: _showServerSheet,
                      icon: const Icon(Icons.dns_outlined,
                          size: 18, color: Colors.white),
                      label: Text(_server.name,
                          style: const TextStyle(color: Colors.white)),
                    ),
                    IconButton(
                      tooltip: 'Use native player',
                      icon: const Icon(Icons.play_circle_outline,
                          color: Colors.white),
                      onPressed: _useNativePlayer,
                    ),
                    IconButton(
                      tooltip: 'Reload',
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      onPressed: () {
                        _load();
                        _scheduleHide();
                      },
                    ),
                    IconButton(
                      tooltip: 'Open in browser',
                      icon: const Icon(Icons.open_in_new, color: Colors.white),
                      onPressed: () =>
                          EmbedPlayerPage.openExternally(_currentUrl),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Positioned.fill(
      child: IgnorePointer(
        child: Container(
          color: Colors.black,
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 200,
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress / 100 : null,
                  backgroundColor: Colors.white12,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Loading ${_server.name}… ${_progress > 0 ? '$_progress%' : ''}',
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Positioned.fill(
      child: Container(
        color: Colors.black,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white70, size: 48),
            const SizedBox(height: 12),
            Text('${_server.name} failed to load',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(_error ?? '',
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white54)),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _tryNextServer,
                  icon: const Icon(Icons.skip_next),
                  label: const Text('Try next server'),
                ),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
                OutlinedButton.icon(
                  onPressed: _useNativePlayer,
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('Use native player'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnsupported(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_titleText)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.public, size: 56),
                const SizedBox(height: 16),
                const Text(
                  'The web player isn\'t available in-app on this platform',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'You can still watch it with ${_server.name} in your browser.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () async {
                    final ok =
                        await EmbedPlayerPage.openExternally(_currentUrl);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Could not open the browser')),
                      );
                    }
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open in browser'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
