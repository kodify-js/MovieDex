// MovieDex - Settings › Privacy & data
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/appwrite_service.dart';
import 'package:moviedex/services/cache_service.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:provider/provider.dart';

class PrivacySettings extends StatefulWidget {
  const PrivacySettings({super.key});

  @override
  State<PrivacySettings> createState() => _PrivacySettingsState();
}

class _PrivacySettingsState extends State<PrivacySettings> {
  final _settings = SettingsService.instance;
  bool _isLoggedIn = false;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    AppwriteService.instance.isLoggedIn().then((value) {
      if (mounted) setState(() => _isLoggedIn = value);
    }).catchError((_) {});
  }

  void _showIncognitoInfo() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(AppIcons.incognito),
        title: const Text('Incognito mode'),
        content: const Text('While in incognito mode:\n'
            '• Watch history won\'t be saved\n'
            '• Preferences won\'t be stored\n'
            '• Data won\'t be synced\n'
            '• My List will be temporarily disabled\n\n'
            'This applies until you turn incognito mode off.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _clearAllLocalData() async {
    final themeProvider = context.read<ThemeProvider>();
    final confirmed = await showSettingsConfirmDialog(
      context,
      title: 'Clear all local data?',
      message: 'This permanently deletes from this device:\n'
          '• Watch history, continue watching and recent files\n'
          '• Preferences and saved settings\n'
          '• Cached data\n\n'
          'Downloads and your online account are not affected. '
          'This action cannot be undone.',
      confirmLabel: 'Clear all',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _clearing = true);
    try {
      await WatchHistoryService.instance.clearHistory();
      await WatchHistoryService.instance.clearContinueWatching();
      await MediaLibrary.instance.clear();
      await CacheService.instance.clear();
      await _settings.clearAllSettings();
      // Theme state lives in memory too; restore its defaults.
      themeProvider
        ..setAmoledMode(false)
        ..setAccentColor(ThemeProvider.defaultAccent)
        ..setFontFamily('Inter');
      await applyOrientationPolicy();
      if (!mounted) return;
      showSettingsSnack(context, 'All local data cleared');
    } catch (e) {
      if (!mounted) return;
      showSettingsSnack(context, 'Could not clear data: $e', error: true);
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final incognito = _settings.isIncognito;
        return SettingsGroup(
          title: 'Privacy & data',
          children: [
            SettingsSwitchTile(
              icon: AppIcons.sync,
              title: 'Sync data',
              subtitle: incognito
                  ? 'Sync is disabled in incognito mode'
                  : _isLoggedIn
                      ? 'Sync watch history and preferences across devices'
                      : 'Sign in to enable sync',
              value: _isLoggedIn && _settings.isSyncEnabled && !incognito,
              onChanged: _isLoggedIn && !incognito
                  ? (v) => _settings.setSyncEnabled(v)
                  : null,
            ),
            SettingsSwitchTile(
              icon: AppIcons.incognito,
              title: 'Incognito mode',
              subtitle: 'Browse without saving history or preferences',
              value: incognito,
              onChanged: (v) async {
                await _settings.setIncognitoMode(v);
                if (v && mounted) _showIncognitoInfo();
              },
            ),
            for (final list in SavedTitles.values)
              SettingsTile(
                icon: list.icon,
                title: list.title,
                subtitle: 'Remove titles or clear all',
                trailing: const Icon(AppIcons.chevronRight, size: 18),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ManageTitlesPage(list: list),
                  ),
                ),
              ),
            SettingsTile(
              icon: AppIcons.delete,
              title: 'Clear all local data',
              subtitle: 'History, preferences and cache on this device',
              destructive: true,
              trailing: _clearing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _clearing ? null : _clearAllLocalData,
            ),
          ],
        );
      },
    );
  }
}
