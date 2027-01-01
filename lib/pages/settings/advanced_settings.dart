// MovieDex - Settings › Advanced
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/proxy_service.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/update_service.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class AdvancedSettings extends StatefulWidget {
  const AdvancedSettings({super.key});

  @override
  State<AdvancedSettings> createState() => _AdvancedSettingsState();
}

class _AdvancedSettingsState extends State<AdvancedSettings> {
  final _settings = SettingsService.instance;
  late final TextEditingController _proxyController =
      TextEditingController(text: _settings.proxyUrl);
  bool _validatingProxy = false;
  bool _checkingForUpdates = false;
  String? _latestVersion;
  Map<String, dynamic>? _latestRelease;

  @override
  void dispose() {
    _proxyController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Proxy
  // ---------------------------------------------------------------------

  Future<void> _toggleProxy(bool value) async {
    final url = _proxyController.text.trim();
    if (!value || url.isEmpty) {
      // Turning on with an empty field just reveals the URL field.
      await _settings.saveSetting(SettingKeys.useCustomProxy, value);
      return;
    }
    await _validateAndSaveProxy(url);
  }

  Future<void> _validateAndSaveProxy(String rawValue) async {
    final value = rawValue.trim();
    if (value.isEmpty) {
      await _settings.saveSetting(SettingKeys.proxyUrl, '');
      return;
    }

    setState(() => _validatingProxy = true);
    bool isValid;
    try {
      isValid = await ProxyService.instance.validateProxy(value);
    } catch (_) {
      isValid = false;
    }
    if (!mounted) return;
    setState(() => _validatingProxy = false);

    if (isValid) {
      await _settings.saveSetting(SettingKeys.proxyUrl, value);
      await _settings.saveSetting(SettingKeys.useCustomProxy, true);
      if (!mounted) return;
      showSettingsSnack(context, 'Proxy configured successfully');
    } else {
      await _settings.saveSetting(SettingKeys.useCustomProxy, false);
      if (!mounted) return;
      showSettingsSnack(
          context, 'Invalid proxy. Please check the URL and try again.',
          error: true);
    }
  }

  // ---------------------------------------------------------------------
  // Updates
  // ---------------------------------------------------------------------

  Future<void> _checkForUpdates() async {
    if (_checkingForUpdates) return;
    setState(() => _checkingForUpdates = true);
    try {
      final updateAvailable = await UpdateService.instance.checkForUpdate();
      if (!mounted) return;
      if (updateAvailable) {
        final release = await UpdateService.instance.getLatestRelease();
        if (!mounted) return;
        if (release == null) {
          showSettingsSnack(context, 'Failed to get update information',
              error: true);
          return;
        }
        setState(() {
          _latestRelease = release;
          _latestVersion = release['tag_name']
              .toString()
              .replaceAll('v', '')
              .split('-')
              .first;
        });
        _showReleaseDialog(updateAvailable: true);
      } else {
        showSettingsSnack(context, 'You have the latest version');
      }
    } catch (e) {
      if (mounted) {
        showSettingsSnack(context, 'Error checking for updates: $e',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _checkingForUpdates = false);
    }
  }

  void _showReleaseDialog({required bool updateAvailable}) {
    final release = _latestRelease;
    if (release == null) return;
    final notes = release['body']?.toString() ?? '';

    showDialog<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          title: Text(updateAvailable
              ? 'Update available'
              : 'What\'s new in $_latestVersion'),
          content: SizedBox(
            width: 520,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.6,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (updateAvailable) ...[
                      Text('Version $_latestVersion is available'),
                      const SizedBox(height: 16),
                    ],
                    MarkdownBody(
                      data:
                          notes.isEmpty ? 'No release notes available' : notes,
                      styleSheet: MarkdownStyleSheet.fromTheme(theme),
                      onTapLink: (text, href, title) {
                        if (href != null) {
                          launchUrl(Uri.parse(href),
                              mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(updateAvailable ? 'Later' : 'Close'),
            ),
            if (updateAvailable)
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  UpdateService.instance.launchUpdate();
                },
                child: const Text('Update now'),
              ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Reset
  // ---------------------------------------------------------------------

  Future<void> _resetAll() async {
    final themeProvider = context.read<ThemeProvider>();
    final confirmed = await showSettingsConfirmDialog(
      context,
      title: 'Reset all settings?',
      message: 'Playback, download, appearance and advanced settings will '
          'return to their defaults. Your watch history, lists and '
          'downloads are kept.',
      confirmLabel: 'Reset',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    await _settings.resetToDefaults();
    themeProvider
      ..setAmoledMode(false)
      ..setAccentColor(Colors.blue)
      ..setFontFamily('Inter');
    await applyOrientationPolicy();
    if (!mounted) return;
    _proxyController.text = _settings.proxyUrl;
    showSettingsSnack(context, 'Settings restored to defaults');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final s = _settings;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsGroup(
              title: 'Network',
              children: [
                SettingsSwitchTile(
                  icon: Icons.vpn_lock_outlined,
                  title: 'Use custom proxy',
                  subtitle: 'Route streams through your own proxy',
                  value: s.useCustomProxy,
                  onChanged: _validatingProxy ? null : _toggleProxy,
                ),
                if (s.useCustomProxy)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: TextField(
                      controller: _proxyController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'Proxy URL',
                        helperText: 'Example: http://proxy.example.com:8080/',
                        border: const OutlineInputBorder(),
                        suffixIcon: _validatingProxy
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : IconButton(
                                tooltip: 'Validate and save',
                                icon: const Icon(Icons.check_circle_outline),
                                onPressed: () => _validateAndSaveProxy(
                                    _proxyController.text),
                              ),
                      ),
                      onSubmitted: _validateAndSaveProxy,
                    ),
                  ),
              ],
            ),
            SettingsGroup(
              title: 'Updates',
              children: [
                SettingsSwitchTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Show update dialog',
                  subtitle: 'Tell me when a new version is available',
                  value: s.showUpdateDialog,
                  onChanged: s.setShowUpdateDialog,
                ),
                SettingsTile(
                  icon: Icons.system_update_outlined,
                  title: 'Check for updates',
                  trailing: _checkingForUpdates
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: _checkingForUpdates ? null : _checkForUpdates,
                ),
                if (_latestVersion != null)
                  SettingsTile(
                    icon: Icons.new_releases_outlined,
                    title: 'What\'s new',
                    subtitle: 'Release notes for $_latestVersion',
                    onTap: () => _showReleaseDialog(updateAvailable: false),
                  ),
              ],
            ),
            SettingsGroup(
              title: 'Reset',
              children: [
                SettingsTile(
                  icon: Icons.settings_backup_restore_rounded,
                  title: 'Reset all settings to defaults',
                  subtitle: 'Keeps watch history, lists and downloads',
                  destructive: true,
                  onTap: _resetAll,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
