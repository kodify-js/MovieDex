// MovieDex - Settings › Cache
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/services/cache_service.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/format_utils.dart';

class CacheSettings extends StatefulWidget {
  const CacheSettings({super.key});

  @override
  State<CacheSettings> createState() => _CacheSettingsState();
}

class _CacheSettingsState extends State<CacheSettings> {
  static const _durations = [
    SettingsOption(60, '1 hour'),
    SettingsOption(6 * 60, '6 hours'),
    SettingsOption(12 * 60, '12 hours'),
    SettingsOption(24 * 60, '1 day'),
    SettingsOption(3 * 24 * 60, '3 days'),
    SettingsOption(7 * 24 * 60, '1 week'),
  ];

  final _cache = CacheService.instance;
  int? _cacheSize;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  Future<void> _loadSize() async {
    try {
      final size = await _cache.getCacheSize();
      if (mounted) setState(() => _cacheSize = size);
    } catch (_) {
      if (mounted) setState(() => _cacheSize = 0);
    }
  }

  Future<void> _clear() async {
    setState(() => _clearing = true);
    await _cache.clearCache();
    await _loadSize();
    if (!mounted) return;
    setState(() => _clearing = false);
    showSettingsSnack(context, 'Cache cleared');
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => SettingsGroup(
        title: 'Cache',
        footer: 'Cached posters and API responses make browsing faster '
            'and reduce data usage.',
        children: [
          SettingsTile(
            icon: AppIcons.storage,
            title: 'Cache size',
            subtitle: _cacheSize == null
                ? 'Calculating…'
                : FormatUtils.formatBytes(_cacheSize!),
            trailing: _clearing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : FilledButton.tonal(
                    onPressed: _clear,
                    child: const Text('Clear'),
                  ),
          ),
          SettingsChoiceTile<int>(
            icon: AppIcons.timer,
            title: 'Cache duration',
            value: settings.cacheValidityMinutes,
            options: [
              ..._durations,
              if (!_durations
                  .any((d) => d.value == settings.cacheValidityMinutes))
                SettingsOption(settings.cacheValidityMinutes,
                    '${settings.cacheValidityMinutes} minutes'),
            ],
            onChanged: (v) =>
                settings.saveSetting(SettingKeys.cacheValidity, v),
          ),
        ],
      ),
    );
  }
}
