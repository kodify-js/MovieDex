// MovieDex - Trailer player
//
// Plays YouTube trailers in a WebView.
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/api/class/trailer.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/pages/embed_player_page.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/player_route.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

class TrailerPage extends StatefulWidget {
  final String title;

  /// Must not be empty; the first one plays.
  final List<Trailer> trailers;

  const TrailerPage({super.key, required this.title, required this.trailers});

  /// Plays [trailers] in the app, or in the browser on platforms without a
  /// WebView.
  static Future<void> open(BuildContext context,
      {required String title, required List<Trailer> trailers}) async {
    if (EmbedPlayerPage.isSupported) {
      await Navigator.of(context).push(PlayerRoute(
          builder: (_) => TrailerPage(title: title, trailers: trailers)));
      return;
    }
    final trailer = trailers.length == 1
        ? trailers.first
        : await pickTrailer(context, trailers);
    if (trailer == null || !context.mounted) return;
    await _openInBrowser(context, trailer.watchUrl);
  }

  static Future<void> _openInBrowser(BuildContext context, String url) async {
    final opened = await EmbedPlayerPage.openExternally(url);
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open the trailer')),
    );
  }

  @override
  State<TrailerPage> createState() => _TrailerPageState();
}

/// Lets the user choose one of [trailers].
Future<Trailer?> pickTrailer(BuildContext context, List<Trailer> trailers,
    {Trailer? selected}) {
  return showGlassSheet<Trailer>(
    context,
    title: 'Trailers',
    builder: (context) => ListView(
      shrinkWrap: true,
      children: [
        for (final trailer in trailers)
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 22, vertical: 4),
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 96,
                height: 54,
                child:
                    CachedPoster(imageUrl: trailer.thumbnail, decodeWidth: 96),
              ),
            ),
            title: Text(trailer.name,
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(trailer.type),
            trailing: trailer == selected
                ? const Icon(AppIcons.check, semanticLabel: 'Playing')
                : null,
            onTap: () => Navigator.pop(context, trailer),
          ),
      ],
    ),
  );
}

class _TrailerPageState extends State<TrailerPage> with WidgetsBindingObserver {
  /// YouTube refuses to play (error 153) in pages without an origin. For apps
  /// it asks for the application id.
  static const _origin = 'https://com.kodify.moviedex';

  late final WebViewController _controller;
  late Trailer _trailer = widget.trailers.first;
  bool _loading = true;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (SettingsService.instance.keepScreenOn) {
      WakelockPlus.enable().catchError((_) {});
    }

    _controller = WebViewController.fromPlatformCreationParams(
      WebViewPlatform.instance is WebKitWebViewPlatform
          ? WebKitWebViewControllerCreationParams(
              allowsInlineMediaPlayback: true,
              mediaTypesRequiringUserAction: const {},
            )
          : const PlatformWebViewControllerCreationParams(),
    );
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    _controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigationRequest,
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
      ));
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakelockPlus.disable().catchError((_) {});
    _stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && PlayerRoute.isOpen(context)) {
      enterPlayerUi();
    }
  }

  /// Stops the audio, which can outlive the page.
  void _stop() {
    if (_stopped) return;
    _stopped = true;
    _controller
        .loadHtmlString('<html><body></body></html>')
        .catchError((Object _) {});
  }

  void _load() {
    final src =
        Uri.https('www.youtube-nocookie.com', '/embed/${_trailer.key}', {
      'autoplay': '1',
      'playsinline': '1',
      'rel': '0',
      // The page is full screen already.
      'fs': '0',
      'origin': _origin,
    });
    _controller.loadHtmlString('''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
html, body { margin: 0; height: 100%; background: #000; overflow: hidden; }
iframe { border: 0; width: 100%; height: 100%; display: block; }
</style>
</head>
<body>
<iframe src="${src.toString().replaceAll('&', '&amp;')}"
  allow="autoplay; encrypted-media; picture-in-picture"></iframe>
</body>
</html>
''', baseUrl: _origin).catchError((Object e) {
      debugPrint('Could not load the trailer: $e');
      if (mounted) setState(() => _loading = false);
    });
  }

  /// Links in the player ("Watch on YouTube") leave the app.
  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (!request.isMainFrame ||
        uri == null ||
        uri.scheme == 'about' ||
        uri.host == Uri.parse(_origin).host) {
      return NavigationDecision.navigate;
    }
    if (uri.scheme == 'https') {
      TrailerPage._openInBrowser(context, request.url);
    }
    return NavigationDecision.prevent;
  }

  Future<void> _choose() async {
    final trailer =
        await pickTrailer(context, widget.trailers, selected: _trailer);
    if (trailer == null || trailer == _trailer || !mounted) return;
    setState(() {
      _trailer = trailer;
      _loading = true;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _stop();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(AppIcons.back, color: Colors.white),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Text(
                      '${widget.title} · ${_trailer.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (widget.trailers.length > 1)
                    IconButton(
                      tooltip: 'More trailers',
                      icon: const Icon(AppIcons.queue, color: Colors.white),
                      onPressed: _choose,
                    ),
                  IconButton(
                    tooltip: 'Open in YouTube',
                    icon:
                        const Icon(AppIcons.openExternal, color: Colors.white),
                    onPressed: () =>
                        TrailerPage._openInBrowser(context, _trailer.watchUrl),
                  ),
                ],
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    WebViewWidget(controller: _controller),
                    if (_loading)
                      const Center(child: CircularProgressIndicator()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
