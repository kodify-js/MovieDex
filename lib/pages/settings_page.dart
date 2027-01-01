// MovieDex - Settings screen
//
// Phones get a single scrolling list of all sections; screens >= 840dp get
// a two-pane layout with the section list on the left. Every section reads
// its values straight from SettingsService, so changes apply live.
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';
import 'package:moviedex/pages/settings/about_settings.dart';
import 'package:moviedex/pages/settings/advanced_settings.dart';
import 'package:moviedex/pages/settings/appearance_settings.dart';
import 'package:moviedex/pages/settings/cache_settings.dart';
import 'package:moviedex/pages/settings/downloads_settings.dart';
import 'package:moviedex/pages/settings/playback_settings.dart';
import 'package:moviedex/pages/settings/privacy_settings.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/utils/responsive.dart';

/// Top-level groups of the settings screen.
enum SettingsCategory {
  playback(
    'Playback',
    'Player, quality, subtitles',
    Icons.play_circle_outline_rounded,
    Icons.play_circle_rounded,
  ),
  downloads(
    'Downloads',
    'Location, network, storage',
    Icons.download_outlined,
    Icons.download_rounded,
  ),
  appearance(
    'Appearance',
    'Theme, text size, layout',
    Icons.palette_outlined,
    Icons.palette_rounded,
  ),
  privacy(
    'Privacy',
    'Sync, incognito, local data',
    Icons.shield_outlined,
    Icons.shield_rounded,
  ),
  cache(
    'Cache',
    'Cached data and duration',
    Icons.cached_outlined,
    Icons.cached_rounded,
  ),
  advanced(
    'Advanced',
    'Proxy, updates, reset',
    Icons.tune_outlined,
    Icons.tune_rounded,
  ),
  about(
    'About',
    'Version, GitHub, licences',
    Icons.info_outline_rounded,
    Icons.info_rounded,
  );

  final String label;
  final String description;
  final IconData icon;
  final IconData selectedIcon;

  const SettingsCategory(
      this.label, this.description, this.icon, this.selectedIcon);

  Widget buildContent() {
    switch (this) {
      case SettingsCategory.playback:
        return const PlaybackSettings();
      case SettingsCategory.downloads:
        return const DownloadsSettings();
      case SettingsCategory.appearance:
        return const AppearanceSettings();
      case SettingsCategory.privacy:
        return const PrivacySettings();
      case SettingsCategory.cache:
        return const CacheSettings();
      case SettingsCategory.advanced:
        return const AdvancedSettings();
      case SettingsCategory.about:
        return const AboutSettings();
    }
  }
}

class SettingsPage extends StatefulWidget {
  /// Section shown first (selected on wide screens, scrolled to on phones).
  final SettingsCategory initialCategory;

  const SettingsPage({
    super.key,
    this.initialCategory = SettingsCategory.playback,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const double _twoPaneBreakpoint = Responsive.mediumMax; // 840dp

  late SettingsCategory _selected = widget.initialCategory;
  final _narrowKeys = {
    for (final c in SettingsCategory.values) c: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    if (widget.initialCategory != SettingsCategory.playback) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _narrowKeys[widget.initialCategory]?.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(ctx, duration: Duration.zero);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth >= _twoPaneBreakpoint
                ? _buildTwoPane(context)
                : _buildSingleList(context),
      ),
    );
  }

  /// Phones / small tablets: every section in one scrolling list.
  Widget _buildSingleList(BuildContext context) {
    final padding = Responsive.pagePadding(context);
    const categories = SettingsCategory.values;
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(padding, 8, padding, 32),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        return MaxWidthBox(
          key: _narrowKeys[category],
          maxWidth: 720,
          child: Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsSectionHeader(
                  icon: category.selectedIcon,
                  title: category.label,
                  description: category.description,
                ),
                category.buildContent(),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Tablets / desktop: section list on the left, content on the right.
  Widget _buildTwoPane(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final animate = !MediaQuery.disableAnimationsOf(context);

    return MaxWidthBox(
      maxWidth: Responsive.maxContentWidth + 200,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 300,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 24),
              children: [
                for (final category in SettingsCategory.values)
                  _CategoryTile(
                    category: category,
                    selected: category == _selected,
                    onTap: () => setState(() => _selected = category),
                  ),
              ],
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.3),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration:
                  animate ? const Duration(milliseconds: 220) : Duration.zero,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, if (current != null) current],
              ),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.02),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: ListView(
                key: ValueKey(_selected),
                padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
                children: [
                  MaxWidthBox(
                    maxWidth: 760,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SettingsSectionHeader(
                          icon: _selected.selectedIcon,
                          title: _selected.label,
                          description: _selected.description,
                        ),
                        _selected.buildContent(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final SettingsCategory category;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        selected: selected,
        shape: const StadiumBorder(),
        selectedTileColor: scheme.primary.withValues(alpha: 0.16),
        selectedColor: scheme.primary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: Icon(selected ? category.selectedIcon : category.icon,
            color: selected ? scheme.primary : null),
        title: Text(
          category.label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? scheme.primary : null,
          ),
        ),
        subtitle: Text(
          category.description,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        onTap: onTap,
      ),
    );
  }
}
