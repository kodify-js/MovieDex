import 'package:flutter/material.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/services/update_service.dart';
import 'package:moviedex/utils/title_link.dart';
import 'dart:async';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io';
import 'package:moviedex/widgets/brand.dart';
import 'package:moviedex/widgets/motion.dart';

class SplashScreen extends StatefulWidget {
  /// Title to open once the app is ready, when a shared link started it.
  final TitleLink? link;

  const SplashScreen({super.key, this.link});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  bool _isNavigating = false;
  late final AnimationController _controller = AnimationController(
    duration: const Duration(milliseconds: 500),
    vsync: this,
  );
  late final Animation<double> _nameFade =
      CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    }).catchError((Object e) {
      debugPrint('PackageInfo failed: $e');
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (Motion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
    if (!_started) {
      _started = true;
      _initializeAndCheck();
    }
  }

  bool _started = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _initializeAndCheck() async {
    final shown = Future<void>.delayed(const Duration(milliseconds: 900));
    try {
      await SettingsService.instance.init();
      final showUpdateDialog = SettingsService.instance.showUpdateDialog;
      // A slow connection must not hold up the app: give up for this launch.
      final (update, latestRelease) = await _checkForUpdate().timeout(
          const Duration(milliseconds: 2500),
          onTimeout: () => (false, null));
      await shown;
      if (!mounted) return;

      if (update && showUpdateDialog && latestRelease != null) {
        await _showUpdateDialog(latestRelease);
      } else {
        _navigateToHome();
      }
    } catch (e) {
      debugPrint('Error checking updates: $e');
      await shown;
      _navigateToHome();
    }
  }

  Future<(bool, Map<String, dynamic>?)> _checkForUpdate() async {
    final update = await UpdateService.instance.checkForUpdate();
    if (!update) return (false, null);
    return (true, await UpdateService.instance.getLatestRelease());
  }

  Future<void> _showUpdateDialog(Map<String, dynamic> update) async {
    if (!mounted) return;

    final currentVersion = _version;
    final newVersion =
        update['tag_name']?.toString().replaceAll("v", "").split("-")[0] ?? '';
    final hasChangelog = update['body']?.toString().isNotEmpty ?? false;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Update available'),
        content: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.6,
          ),
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('A new version of MovieDex is available!'),
              const SizedBox(height: 8),
              Text(
                'Current version: $currentVersion\nNew version: $newVersion',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (hasChangelog) ...[
                const SizedBox(height: 16),
                const Text('What\'s new:'),
                const SizedBox(height: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Markdown(
                      data: update['body']?.toString() ?? '',
                      styleSheet: MarkdownStyleSheet(
                        p: const TextStyle(fontSize: 14, color: Colors.white),
                        strong: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        h1: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        h2: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        a: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          decoration: TextDecoration.underline,
                        ),
                        listBullet: const TextStyle(color: Colors.white),
                      ),
                      onTapLink: (text, href, title) {
                        if (href != null) {
                          launchUrl(Uri.parse(href),
                              mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Update now'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await _handleUpdate(update);
    } else {
      _navigateToHome();
    }
  }

  /// Installs [update] on Android; other platforms open the release page.
  /// Always ends on the home page.
  Future<void> _handleUpdate(Map<String, dynamic> update) async {
    final messenger = ScaffoldMessenger.of(context);
    var progressOpen = false;
    try {
      final url = UpdateService.apkUrl(update);
      if (!Platform.isAndroid || url == null) {
        await UpdateService.instance.launchUpdate();
        return;
      }
      final tagName = update['tag_name']?.toString() ?? '';
      if (_mayConflict(tagName)) {
        final direct = await _askUpdateMethod();
        if (!mounted) return;
        if (direct != true) {
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
          messenger.showSnackBar(const SnackBar(
            content: Text('Uninstall the current app before installing '
                'the new version'),
            duration: Duration(seconds: 8),
          ));
          return;
        }
      }

      progressOpen = true;
      unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Downloading update…'),
              ],
            ),
          ),
        ),
      ));
      await UpdateService.instance.downloadAndInstallUpdate(url, tagName);
      messenger.showSnackBar(
          const SnackBar(content: Text('Update downloaded. Installing…')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Update failed: $e')));
    } finally {
      if (mounted) {
        if (progressOpen) Navigator.of(context).pop();
        _navigateToHome();
      }
    }
  }

  /// A new major or minor version may not install over the current one.
  bool _mayConflict(String tagName) {
    try {
      List<int> parse(String v) => v.split('.').map(int.parse).toList();
      final current = parse(_version);
      final next = parse(tagName.replaceAll('v', '').split('-')[0]);
      return next[0] > current[0] ||
          (next[0] == current[0] && next[1] > current[1]);
    } catch (_) {
      return true;
    }
  }

  Future<bool?> _askUpdateMethod() {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Update method'),
        content: const Text('This update might conflict with the installed '
            'app. How do you want to install it?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Try direct update'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Manual download'),
          ),
        ],
      ),
    );
  }

  void _navigateToHome() {
    if (!mounted || _isNavigating) return;
    _isNavigating = true;
    final navigator = Navigator.of(context);
    final link = widget.link;
    navigator.pushReplacementNamed('/home');
    if (link != null) {
      navigator.push(MaterialPageRoute(
        builder: (context) =>
            Infopage(id: link.id, type: link.type, title: link.title),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Continues the native launch screen: same background, and the mark at the
    // same size and place, so only the name appears to animate in.
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Center(child: BrandMark(size: 96)),
          Center(
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.only(top: 172),
              child: FadeTransition(
                opacity: _nameFade,
                child: const Text(
                  'MovieDex',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
