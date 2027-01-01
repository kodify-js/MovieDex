import 'package:flutter/material.dart';
import 'package:moviedex/services/update_service.dart';
import 'dart:ui' as ui;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io';
import 'package:moviedex/widgets/motion.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  bool _isNavigating = false;
  late final AnimationController _controller;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _footerFade;
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    }).catchError((Object e) {
      debugPrint('PackageInfo failed: $e');
    });

    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    // Staged entrance: logo (0-55%), title + tagline (30-80%), spinner and
    // version (60-100%).
    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutBack),
      ),
    );
    _titleFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.3, 0.8, curve: Motion.enter),
    );
    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.4),
      end: Offset.zero,
    ).animate(_titleFade);
    _footerFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
    );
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
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    try {
      await SettingsService.instance.init();
      final showUpdateDialog = SettingsService.instance.showUpdateDialog;
      final update = await UpdateService.instance.checkForUpdate();
      final latestRelease = await UpdateService.instance.getLatestRelease();

      if (!mounted) return;

      if (update && showUpdateDialog && latestRelease != null) {
        await _showUpdateDialog(latestRelease);
      } else {
        _navigateToHome();
      }
    } catch (e) {
      debugPrint('Error checking updates: $e');
      _navigateToHome();
    }
  }

  Future<void> _showUpdateDialog(Map<String, dynamic> update) async {
    if (!mounted) return;

    final currentVersion = _version;
    final newVersion =
        update['tag_name']?.toString().replaceAll("v", "").split("-")[0] ?? '';
    final hasChangelog = update['body']?.toString().isNotEmpty ?? false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Update Available'),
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
                      color: Colors.grey[850],
                      borderRadius: BorderRadius.circular(8),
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
                        a: const TextStyle(
                          color: Colors.blue,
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
            onPressed: () {
              Navigator.pop(context);
              _navigateToHome();
            },
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => _handleUpdate(update, context),
            child: const Text('Update Now'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleUpdate(
      Map<String, dynamic> update, BuildContext context) async {
    try {
      // Show progress dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Downloading update...'),
            ],
          ),
        ),
      );

      final downloadUrl = update['assets'].first['browser_download_url'];
      final tagName = update['tag_name']?.toString() ?? '';

      // Check if this is an update that might cause package conflicts
      bool isConflictPossible = false;
      try {
        PackageInfo packageInfo = await PackageInfo.fromPlatform();
        final String currentVersion = packageInfo.version;

        // Major version change might indicate package structure changes
        List<int> currentVersionParts =
            currentVersion.split('.').map(int.parse).toList();
        String newVersionCleaned = tagName.replaceAll('v', '').split('-')[0];
        List<int> newVersionParts =
            newVersionCleaned.split('.').map(int.parse).toList();

        // Check if major or minor version changed
        if (newVersionParts[0] > currentVersionParts[0] ||
            (newVersionParts[0] == currentVersionParts[0] &&
                newVersionParts[1] > currentVersionParts[1])) {
          isConflictPossible = true;
        }
      } catch (e) {
        // If we can't determine, assume conflict is possible
        isConflictPossible = true;
      }

      if (isConflictPossible && Platform.isAndroid) {
        // On Android, suggest uninstall and reinstall for major updates
        if (!mounted) return;
        Navigator.pop(context); // Close progress dialog

        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Update Method'),
            content: const Text(
                'This update might conflict with your existing app. Would you like to:'),
            actions: [
              TextButton(
                onPressed: () async {
                  // Try direct update anyway
                  Navigator.pop(context);
                  await _proceedWithDirectUpdate(downloadUrl, tagName);
                },
                child: const Text('Try Direct Update'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(context);
                  // Open browser for manual download
                  final Uri url = Uri.parse(downloadUrl);
                  await launchUrl(url, mode: LaunchMode.externalApplication);

                  if (!mounted) return;
                  Navigator.pop(context); // Close update dialog

                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          'Please uninstall the current app before installing the new version'),
                      duration: Duration(seconds: 8),
                    ),
                  );
                  _navigateToHome();
                },
                child: const Text('Manual Download'),
              ),
            ],
          ),
        );
      } else {
        // Direct update for iOS or non-major Android updates
        await _proceedWithDirectUpdate(downloadUrl, tagName);
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // Close progress dialog
      Navigator.pop(context); // Close update dialog

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Update failed: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
      _navigateToHome();
    }
  }

  Future<void> _proceedWithDirectUpdate(
      String downloadUrl, String tagName) async {
    await UpdateService.instance.downloadAndInstallUpdate(
      downloadUrl,
      tagName,
    );

    if (!mounted) return;
    Navigator.pop(context); // Close progress dialog
    Navigator.pop(context); // Close update dialog

    // Show success message
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Update downloaded. Installing...')),
    );
  }

  void _navigateToHome() {
    if (!mounted || _isNavigating) return;
    _isNavigating = true;
    Navigator.of(context).pushReplacementNamed('/home');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final size = MediaQuery.sizeOf(context);
    final short = size.height < 500;
    // Logo scales with the window; smaller on landscape phones.
    final logoSize =
        (size.shortestSide * (short ? 0.3 : 0.4)).clamp(80.0, 200.0);
    final gap = short ? 16.0 : 40.0;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              primary.withValues(alpha: 0.1),
              theme.colorScheme.surface,
            ],
          ),
        ),
        child: Stack(
          children: [
            // Background design elements
            Positioned(
              top: -100,
              right: -100,
              child: FadeTransition(
                opacity: _logoFade,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: primary.withValues(alpha: 0.1),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  // Never overflows: scales down on tiny/short windows.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FadeTransition(
                          opacity: _logoFade,
                          child: ScaleTransition(
                            scale: _logoScale,
                            child: _buildLogo(primary, logoSize, theme),
                          ),
                        ),
                        SizedBox(height: gap),
                        FadeTransition(
                          opacity: _titleFade,
                          child: SlideTransition(
                            position: _titleSlide,
                            child: Column(
                              children: [
                                Text(
                                  'MovieDex',
                                  style:
                                      theme.textTheme.headlineMedium?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Your Ultimate Movie Companion',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.7),
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: gap),
                        FadeTransition(
                          opacity: _footerFade,
                          child: Container(
                            width: 40,
                            height: 40,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: primary.withValues(alpha: 0.2),
                                width: 2,
                              ),
                            ),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(primary),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 20,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: FadeTransition(
                  opacity: _footerFade,
                  child: Center(
                    child: Text(
                      _version.isEmpty ? '' : 'Version $_version',
                      style: TextStyle(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.5),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogo(Color primary, double logoSize, ThemeData theme) {
    return Container(
      padding: EdgeInsets.all(logoSize * 0.12),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.2),
            blurRadius: 30,
            spreadRadius: 10,
          ),
          BoxShadow(
            color: primary.withValues(alpha: 0.1),
            blurRadius: 60,
            spreadRadius: 20,
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: Container(
            padding: EdgeInsets.all(logoSize * 0.1),
            color: theme.colorScheme.surface.withValues(alpha: 0.1),
            child: Image.asset(
              'assets/images/icon-bg.png',
              width: logoSize,
              height: logoSize,
            ),
          ),
        ),
      ),
    );
  }
}
