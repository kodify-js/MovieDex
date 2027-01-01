// MovieDex - Settings › Appearance
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/providers/theme_provider.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/orientation.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:provider/provider.dart';

class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  static const fonts = [
    SettingsOption('Inter', 'Inter (Default)'),
    SettingsOption('Roboto', 'Roboto'),
    SettingsOption('Poppins', 'Poppins'),
    SettingsOption('Lato', 'Lato'),
    SettingsOption('Montserrat', 'Montserrat'),
  ];

  static const _accentColors = <Color>[
    ThemeProvider.defaultAccent,
    Colors.blue,
    Colors.red,
    Colors.green,
    Colors.purple,
    Colors.orange,
    Colors.pink,
    Colors.teal,
    Colors.indigo,
    Colors.amber,
    Colors.cyan,
  ];

  static const _tabs = [
    SettingsOption(0, 'Home'),
    SettingsOption(1, 'Library'),
    SettingsOption(2, 'Discover'),
    SettingsOption(3, 'Profile'),
  ];

  /// Compares colours by value (MaterialColor != Color with ==).
  static bool _sameColor(Color a, Color b) => a.toARGB32() == b.toARGB32();

  void _showColorPicker(BuildContext context) {
    final themeProvider = context.read<ThemeProvider>();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Accent colour'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: themeProvider,
              builder: (ctx, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final color in _accentColors)
                        _ColorDot(
                          color: color,
                          selected:
                              _sameColor(themeProvider.accentColor, color),
                          onTap: () {
                            themeProvider.setAccentColor(color);
                            Navigator.pop(ctx);
                          },
                        ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('Or pick a custom colour'),
                  ),
                  ColorPicker(
                    pickerColor: themeProvider.accentColor,
                    onColorChanged: themeProvider.setAccentColor,
                    enableAlpha: false,
                    labelTypes: const [],
                    pickerAreaHeightPercent: 0.7,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _showFontSelector(BuildContext context) {
    final themeProvider = context.read<ThemeProvider>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text('Font', style: Theme.of(ctx).textTheme.titleLarge),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final font in fonts)
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 24),
                        title: Text(
                          font.label,
                          style: TextStyle(fontFamily: font.value),
                        ),
                        subtitle: Text(
                          'The quick brown fox jumps over the lazy dog',
                          style: TextStyle(fontFamily: font.value),
                        ),
                        selected: themeProvider.fontFamily == font.value,
                        trailing: themeProvider.fontFamily == font.value
                            ? Icon(AppIcons.check,
                                color: Theme.of(ctx).colorScheme.primary)
                            : null,
                        onTap: () {
                          themeProvider.setFontFamily(font.value);
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final settings = SettingsService.instance;
    final fontLabel = fonts
        .firstWhere((f) => f.value == themeProvider.fontFamily,
            orElse: () => fonts.first)
        .label;

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup(
            title: 'Theme',
            children: [
              SettingsSwitchTile(
                icon: AppIcons.moon,
                title: 'AMOLED dark mode',
                subtitle: 'Pure black background for OLED displays',
                value: themeProvider.amoledMode,
                onChanged: themeProvider.setAmoledMode,
              ),
              SettingsTile(
                icon: AppIcons.palette,
                title: 'Accent colour',
                subtitle: 'Used for buttons, highlights and icons',
                trailing: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: themeProvider.accentColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
                onTap: () => _showColorPicker(context),
              ),
              SettingsTile(
                icon: AppIcons.text,
                title: 'Font',
                subtitle: fontLabel,
                trailing: const Icon(AppIcons.chevronRight, size: 18),
                onTap: () => _showFontSelector(context),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Liquid glass',
            footer: 'Soft and Solid are lighter on older devices.',
            children: [
              SettingsSegmentedTile<GlassStrength>(
                icon: AppIcons.glass,
                title: 'Glass effect',
                value: settings.glassStrength,
                options: [
                  for (final s in GlassStrength.values)
                    SettingsOption(s, s.label),
                ],
                onChanged: (s) =>
                    settings.saveSetting(SettingKeys.glassStrength, s.value),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Display',
            children: [
              SettingsSliderTile(
                icon: AppIcons.textSize,
                title: 'Text size',
                value: settings.textScale,
                min: 0.85,
                max: 1.3,
                divisions: 9,
                format: (v) => '${(v * 100).round()}%',
                onChanged: (v) => settings.saveSetting(
                    SettingKeys.textScale, double.parse(v.toStringAsFixed(2))),
                previewBuilder: (context, scale) => Text(
                  'Preview: The quick brown fox jumps over the lazy dog',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        // Show the size relative to the currently applied one.
                        fontSize:
                            (Theme.of(context).textTheme.bodyMedium?.fontSize ??
                                    14) *
                                scale /
                                settings.textScale,
                      ),
                ),
              ),
              SettingsSwitchTile(
                icon: AppIcons.motion,
                title: 'Reduce motion',
                subtitle: 'Turn off non-essential animations',
                value: settings.reduceMotion,
                onChanged: (v) =>
                    settings.saveSetting(SettingKeys.reduceMotion, v),
              ),
              SettingsSwitchTile(
                icon: AppIcons.rotateLock,
                title: 'Lock portrait on phones',
                subtitle: 'Tablets and desktops can always rotate',
                value: settings.lockPortraitOnPhones,
                onChanged: (v) async {
                  await settings.saveSetting(
                      SettingKeys.lockPortraitOnPhones, v);
                  await applyOrientationPolicy();
                },
              ),
              SettingsChoiceTile<int>(
                icon: AppIcons.home,
                title: 'Start-up tab',
                value: settings.startupTab,
                options: _tabs,
                onChanged: (v) =>
                    settings.saveSetting(SettingKeys.startupTab, v),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 26,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.white : Colors.transparent,
            width: 3,
          ),
        ),
        child: selected
            ? Icon(AppIcons.check,
                color: color.computeLuminance() > 0.3
                    ? Colors.black87
                    : Colors.white)
            : null,
      ),
    );
  }
}
