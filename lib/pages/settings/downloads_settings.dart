// MovieDex - Settings › Downloads
//
// Part of MovieDex - MIT Licensed

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/services/m3u8_downloader_service.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/format_utils.dart';
import 'package:path_provider/path_provider.dart';

class DownloadsSettings extends StatefulWidget {
  const DownloadsSettings({super.key});

  @override
  State<DownloadsSettings> createState() => _DownloadsSettingsState();
}

class _DownloadsSettingsState extends State<DownloadsSettings> {
  final _settings = SettingsService.instance;
  final _downloads = DownloadsManager.instance;
  String? _path;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _settings.addListener(_loadPath);
    _loadPath();
    _downloads.init().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _settings.removeListener(_loadPath);
    super.dispose();
  }

  Future<void> _loadPath() async {
    final path = await _settings.downloadPath;
    if (mounted && path != _path) setState(() => _path = path);
  }

  Future<void> _pickFolder() async {
    try {
      final selected = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Select download folder',
      );
      if (selected == null) return;
      final dir = Directory(selected);
      if (!await dir.exists()) await dir.create(recursive: true);
      await _settings.setDownloadPath(selected);
      if (!mounted) return;
      showSettingsSnack(context, 'Download location updated');
    } catch (e) {
      if (!mounted) return;
      showSettingsSnack(context, 'Could not use that folder: $e', error: true);
    }
  }

  Future<void> _resetFolder() async {
    final path = await _settings.resetDownloadPath();
    if (!mounted) return;
    showSettingsSnack(context, 'Download location reset to $path');
  }

  Future<void> _useAppStorage() async {
    final path = await SettingsService.appStorageDownloadPath();
    if (!mounted) return;
    if (path == null) {
      showSettingsSnack(context, 'App storage is not available', error: true);
      return;
    }
    try {
      await Directory(path).create(recursive: true);
    } catch (_) {}
    await _settings.setDownloadPath(path);
    if (!mounted) return;
    showSettingsSnack(context, 'Downloads will be saved in app storage');
  }

  Future<void> _deleteAll() async {
    final confirmed = await showSettingsConfirmDialog(
      context,
      title: 'Delete all downloads?',
      message: 'All downloaded movies and episodes will be removed from this '
          'device and any active downloads will be cancelled.',
      confirmLabel: 'Delete all',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await M3U8DownloaderService().cancelAll();
      await _downloads.removeAllDownloads();
      if (!mounted) return;
      showSettingsSnack(context, 'All downloads deleted');
    } catch (e) {
      if (!mounted) return;
      showSettingsSnack(context, 'Could not delete downloads: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearTemp() async {
    final confirmed = await showSettingsConfirmDialog(
      context,
      title: 'Clear temporary data?',
      message: 'Active downloads will be cancelled and partially downloaded '
          'files will be deleted. Completed downloads are not affected.',
      confirmLabel: 'Clear',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await M3U8DownloaderService().cancelAll();
      final base = await getApplicationSupportDirectory();
      final tmp = Directory('${base.path}/download_tmp');
      if (await tmp.exists()) await tmp.delete(recursive: true);
      if (!mounted) return;
      showSettingsSnack(context, 'Temporary download data cleared');
    } catch (e) {
      if (!mounted) return;
      showSettingsSnack(context, 'Could not clear temporary data: $e',
          error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_settings, _downloads]),
      builder: (context, _) {
        final s = _settings;
        final items = _downloads.getDownloads();
        final count = items.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsGroup(
              title: 'Location',
              children: [
                SettingsTile(
                  icon: Icons.folder_outlined,
                  title: 'Download location',
                  subtitle: _path ?? 'Loading…',
                  trailing: IconButton(
                    tooltip: 'Choose folder',
                    icon: const Icon(Icons.folder_open_rounded),
                    onPressed: _pickFolder,
                  ),
                  onTap: _pickFolder,
                ),
                SettingsTile(
                  icon: Icons.restart_alt_rounded,
                  title: 'Reset to default',
                  subtitle: 'Use the standard Downloads folder',
                  onTap: _resetFolder,
                ),
                SettingsTile(
                  icon: Icons.phone_android_rounded,
                  title: 'Use app storage',
                  subtitle: 'No permission needed; removed when the app is '
                      'uninstalled',
                  onTap: _useAppStorage,
                ),
              ],
            ),
            SettingsGroup(
              title: 'Behaviour',
              children: [
                SettingsSwitchTile(
                  icon: Icons.wifi_rounded,
                  title: 'Download over Wi-Fi only',
                  subtitle: 'Avoid using mobile data for downloads',
                  value: s.downloadWifiOnly,
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.downloadWifiOnly, v),
                ),
                SettingsChoiceTile<String>(
                  icon: Icons.high_quality_outlined,
                  title: 'Download quality',
                  value: s.downloadQuality,
                  options: const [
                    SettingsOption('ask', 'Ask every time'),
                    SettingsOption('highest', 'Highest available'),
                    SettingsOption('lowest', 'Lowest (saves space)'),
                  ],
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.downloadQuality, v),
                ),
                SettingsSliderTile(
                  icon: Icons.call_split_rounded,
                  title: 'Parallel connections',
                  subtitle: 'More is faster but uses more bandwidth',
                  value: s.parallelSegments.toDouble(),
                  min: 1,
                  max: 8,
                  divisions: 7,
                  format: (v) => '${v.round()}',
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.parallelSegments, v.round()),
                ),
                SettingsSwitchTile(
                  icon: Icons.notifications_outlined,
                  title: 'Download notifications',
                  subtitle: 'Show progress and completion notifications',
                  value: s.downloadNotifications,
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.downloadNotifications, v),
                ),
              ],
            ),
            SettingsGroup(
              title: 'Storage',
              children: [
                SettingsTile(
                  icon: Icons.storage_rounded,
                  title: 'Storage used',
                  subtitle:
                      '${FormatUtils.formatBytes(_downloads.totalDownloadedBytes)}'
                      ' · $count ${count == 1 ? 'item' : 'items'}',
                  trailing: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                ),
                SettingsTile(
                  icon: Icons.cleaning_services_outlined,
                  title: 'Clear temporary download data',
                  subtitle: 'Removes partial files from cancelled downloads',
                  onTap: _busy ? null : _clearTemp,
                ),
                SettingsTile(
                  icon: Icons.delete_sweep_outlined,
                  title: 'Delete all downloads',
                  destructive: true,
                  onTap: _busy || count == 0 ? null : _deleteAll,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
