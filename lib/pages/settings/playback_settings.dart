// MovieDex - Settings › Playback
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:moviedex/api/embed/embed_servers.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/services/settings_service.dart';

class PlaybackSettings extends StatefulWidget {
  const PlaybackSettings({super.key});

  @override
  State<PlaybackSettings> createState() => _PlaybackSettingsState();
}

class _PlaybackSettingsState extends State<PlaybackSettings> {
  static const _qualities = ['Auto', '1080p', '720p', '480p', '360p'];
  static const _languages = [
    'English',
    'Hindi',
    'Japanese',
    'Spanish',
    'French',
    'German',
    'Korean',
    'Italian',
    'Portuguese',
    'Tamil',
    'Telugu',
  ];
  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

  final _settings = SettingsService.instance;
  late final TextEditingController _templateController =
      TextEditingController(text: _settings.customEmbedTemplate);
  String? _templateError;

  @override
  void dispose() {
    _templateController.dispose();
    super.dispose();
  }

  static String? validateTemplate(String value) {
    final template = value.trim();
    if (template.isEmpty) return 'Enter a URL template';
    if (!template.startsWith('http')) {
      return 'The URL must start with http:// or https://';
    }
    if (!template.contains('{id}')) {
      return 'The template must contain the {id} placeholder';
    }
    return null;
  }

  Future<void> _saveTemplate() async {
    final error = validateTemplate(_templateController.text);
    setState(() => _templateError = error);
    if (error != null) return;
    await _settings.saveSetting(
        SettingKeys.customEmbedTemplate, _templateController.text.trim());
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    showSettingsSnack(context, 'Custom server saved');
  }

  String _speedLabel(double speed) =>
      speed == 1.0 ? '1.0x (Normal)' : '${speed}x';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final s = _settings;
        final serverId = s.defaultEmbedServer == EmbedServers.customId
            ? EmbedServers.customId
            : EmbedServers.byId(s.defaultEmbedServer).id;
        final language = s.preferredLanguage;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsGroup(
              title: 'Player',
              children: [
                SettingsChoiceTile<PlayerMode>(
                  icon: AppIcons.tv,
                  title: 'Default player',
                  value: s.playerMode,
                  options: const [
                    SettingsOption(PlayerMode.native, 'Native player',
                        description: 'Built-in player with quality, '
                            'subtitles and downloads'),
                    SettingsOption(PlayerMode.embed, 'Web (embed) player',
                        description: 'Works when native streams are '
                            'unavailable'),
                    SettingsOption(PlayerMode.ask, 'Ask every time'),
                  ],
                  onChanged: s.setPlayerMode,
                ),
                SettingsChoiceTile<String>(
                  icon: AppIcons.server,
                  title: 'Default web server',
                  value: serverId,
                  options: [
                    for (final server in EmbedServers.builtIn)
                      SettingsOption(server.id, server.name,
                          description: server.description),
                    const SettingsOption(EmbedServers.customId, 'Custom',
                        description: 'Use your own URL template'),
                  ],
                  onChanged: (id) =>
                      s.saveSetting(SettingKeys.defaultEmbedServer, id),
                ),
                if (serverId == EmbedServers.customId)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: TextField(
                      controller: _templateController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'Custom server URL template',
                        hintText: 'https://example.com/embed/{type}/{id}',
                        helperText:
                            'Placeholders: {id} {type} {season} {episode}',
                        errorText: _templateError,
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: 'Save',
                          icon: const Icon(AppIcons.check),
                          onPressed: _saveTemplate,
                        ),
                      ),
                      onChanged: (_) {
                        if (_templateError != null) {
                          setState(() => _templateError = null);
                        }
                      },
                      onSubmitted: (_) => _saveTemplate(),
                    ),
                  ),
                SettingsSwitchTile(
                  icon: AppIcons.block,
                  title: 'Block pop-ups in web player',
                  subtitle: 'Stops ads from opening new pages or redirects',
                  value: s.embedBlockPopups,
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.embedBlockPopups, v),
                ),
              ],
            ),
            SettingsGroup(
              title: 'Video',
              children: [
                SettingsChoiceTile<String>(
                  icon: AppIcons.quality,
                  title: 'Default quality',
                  value: s.defaultQuality,
                  options: [
                    for (final q in _qualities) SettingsOption(q, q),
                  ],
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.defaultQuality, v),
                ),
                SettingsChoiceTile<String>(
                  icon: AppIcons.language,
                  title: 'Preferred audio language',
                  value: language,
                  options: [
                    const SettingsOption('original', 'Original',
                        description: 'Use the first available audio track'),
                    for (final l in _languages) SettingsOption(l, l),
                    if (language != 'original' &&
                        !_languages.contains(language))
                      SettingsOption(language, language),
                  ],
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.preferredLanguage, v),
                ),
                SettingsChoiceTile<double>(
                  icon: AppIcons.speed,
                  title: 'Default playback speed',
                  value: _speeds.contains(s.defaultPlaybackSpeed)
                      ? s.defaultPlaybackSpeed
                      : 1.0,
                  options: [
                    for (final sp in _speeds)
                      SettingsOption(sp, _speedLabel(sp)),
                  ],
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.defaultPlaybackSpeed, v),
                ),
                SettingsSegmentedTile<int>(
                  icon: AppIcons.seekForward,
                  title: 'Seek duration',
                  subtitle: 'Double-tap, arrow keys and skip buttons',
                  value: const [5, 10, 15, 30].contains(s.seekDuration)
                      ? s.seekDuration
                      : 10,
                  options: const [
                    SettingsOption(5, '5s'),
                    SettingsOption(10, '10s'),
                    SettingsOption(15, '15s'),
                    SettingsOption(30, '30s'),
                  ],
                  onChanged: (v) => s.saveSetting(SettingKeys.seekDuration, v),
                ),
                SettingsSwitchTile(
                  icon: AppIcons.next,
                  title: 'Autoplay next episode',
                  subtitle: 'Start the next episode when one ends',
                  value: s.isAutoPlayNext,
                  onChanged: (v) => s.saveSetting(SettingKeys.autoPlayNext, v),
                ),
                SettingsSwitchTile(
                  icon: AppIcons.history,
                  title: 'Resume where you left off',
                  subtitle: 'Continue from your last watched position',
                  value: s.resumePlayback,
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.resumePlayback, v),
                ),
                SettingsSwitchTile(
                  icon: AppIcons.sun,
                  title: 'Keep screen on',
                  subtitle: 'Prevent the screen from sleeping while playing',
                  value: s.keepScreenOn,
                  onChanged: (v) => s.saveSetting(SettingKeys.keepScreenOn, v),
                ),
              ],
            ),
            SettingsGroup(
              title: 'Subtitles',
              children: [
                SettingsSwitchTile(
                  icon: AppIcons.captions,
                  title: 'Show subtitles',
                  subtitle: 'Turn subtitles on automatically when available',
                  value: s.subtitlesEnabled,
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.subtitlesEnabled, v),
                ),
                SettingsSliderTile(
                  icon: AppIcons.textSize,
                  title: 'Subtitle size',
                  value: s.subtitleFontSize,
                  min: 12,
                  max: 32,
                  divisions: 20,
                  format: (v) => '${v.round()}',
                  onChanged: (v) => s.saveSetting(
                      SettingKeys.subtitleFontSize, v.roundToDouble()),
                  previewBuilder: (context, size) => _SubtitlePreview(
                    fontSize: size,
                    background: s.subtitleBackground,
                  ),
                ),
                SettingsSwitchTile(
                  icon: AppIcons.captions,
                  title: 'Subtitle background',
                  subtitle: 'Dark box behind the text for readability',
                  value: s.subtitleBackground,
                  onChanged: (v) =>
                      s.saveSetting(SettingKeys.subtitleBackground, v),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Mimics the player's subtitle rendering.
class _SubtitlePreview extends StatelessWidget {
  final double fontSize;
  final bool background;

  const _SubtitlePreview({required this.fontSize, required this.background});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 110,
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A4A5C), Color(0xFF1B2330)],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: background
              ? Colors.black.withValues(alpha: 0.7)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          'This is how subtitles will look',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontFamily: 'Arial',
            shadows: const [
              Shadow(
                blurRadius: 4,
                color: Colors.black,
                offset: Offset(2, 2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
