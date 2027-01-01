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
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/page_header.dart';

/// Top-level groups of the settings screen.
enum SettingsCategory {
  playback(
    'Playback',
    'Player, quality, subtitles',
    AppIcons.playCircle,
    AppIcons.playCircleFill,
  ),
  downloads(
    'Downloads',
    'Location, network, storage',
    AppIcons.download,
    AppIcons.downloadFill,
  ),
  appearance(
    'Appearance',
    'Theme, glass, text size',
    AppIcons.palette,
    AppIcons.paletteFill,
  ),
  privacy(
    'Privacy',
    'Sync, incognito, lists, history',
    AppIcons.shield,
    AppIcons.shieldFill,
  ),
  cache(
    'Cache',
    'Cached data and duration',
    AppIcons.storage,
    AppIcons.storageFill,
  ),
  advanced(
    'Advanced',
    'Proxy, updates, reset',
    AppIcons.tune,
    AppIcons.tune,
  ),
  about(
    'About',
    'Version, GitHub, licences',
    AppIcons.info,
    AppIcons.infoFill,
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
    return AmbientScaffold(
      body: Column(
        children: [
          const PageHeader(title: 'Settings', back: true),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  constraints.maxWidth >= _twoPaneBreakpoint
                      ? _buildTwoPane(context)
                      : _buildSingleList(context),
            ),
          ),
        ],
      ),
    );
  }

  /// Phones / small tablets: every section in one scrolling list.
  Widget _buildSingleList(BuildContext context) {
    final padding = Responsive.pagePadding(context);
    const categories = SettingsCategory.values;
    final insets = EdgeInsets.fromLTRB(
        padding, 0, padding, MediaQuery.paddingOf(context).bottom + 32);
    Widget section(SettingsCategory category) => MaxWidthBox(
          key: _narrowKeys[category],
          maxWidth: 720,
          child: Padding(
            padding: EdgeInsets.only(top: category.index == 0 ? 0 : 12),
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

    // Scrolling to a section needs every section built; otherwise build them
    // as they come into view so the page opens quickly.
    if (widget.initialCategory != SettingsCategory.playback) {
      return SingleChildScrollView(
        padding: insets,
        child: Column(children: [for (final c in categories) section(c)]),
      );
    }
    return ListView.builder(
      padding: insets,
      itemCount: categories.length,
      itemBuilder: (_, index) => section(categories[index]),
    );
  }

  /// Tablets / desktop: section list on the left, content on the right.
  Widget _buildTwoPane(BuildContext context) {
    const tileHeight = 62.0;
    const categories = SettingsCategory.values;
    final pad = Responsive.pagePadding(context);
    final animate = !MediaQuery.disableAnimationsOf(context);

    return MaxWidthBox(
      maxWidth: Responsive.maxContentWidth + 200,
      alignment: Alignment.topLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 284 + pad,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(pad, 4, 0, 24),
              child: Glass(
                radius: 32,
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  height: tileHeight * categories.length,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: LiquidPill(
                          index: _selected.index,
                          count: categories.length,
                          axis: Axis.vertical,
                        ),
                      ),
                      Column(
                        children: [
                          for (final category in categories)
                            Expanded(
                              child: _CategoryTile(
                                category: category,
                                selected: category == _selected,
                                onTap: () =>
                                    setState(() => _selected = category),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
                padding: EdgeInsets.fromLTRB(
                    pad, 0, pad, MediaQuery.paddingOf(context).bottom + 32),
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
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(31),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Icon(selected ? category.selectedIcon : category.icon,
                  color: Colors.white, size: 22),
              const SizedBox(width: 16),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        category.label,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      Text(
                        category.description,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
