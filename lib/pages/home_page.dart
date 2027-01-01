import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moviedex/components/responsive_navigation.dart';
import 'package:moviedex/pages/discover_page.dart';
import 'package:moviedex/pages/home_tab.dart';
import 'package:moviedex/pages/library_page.dart';
import 'package:moviedex/pages/profile_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/motion.dart';

/// Root page: the current tab, and the floating glass
/// navigation on top. Tabs are built on first visit and then keep state.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  static const List<Widget> _tabs = [
    HomeTab(),
    LibraryPage(),
    DiscoverPage(),
    ProfilePage(),
  ];

  late int _index =
      SettingsService.instance.startupTab.clamp(0, _tabs.length - 1);
  late final Set<int> _visited = {_index};

  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _enter, curve: Motion.enter);

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _index) return;
    if (index == 0) {
      unawaited(WatchHistoryService.instance.syncContinueWatching());
    }
    setState(() {
      _index = index;
      _visited.add(index);
    });
    if (Motion.reduced(context)) {
      _enter.value = 1;
    } else {
      _enter.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final style = ResponsiveNavigation.styleFor(context);
    final bar = style == NavStyle.bar;
    const margin = ResponsiveNavigation.margin;
    final inset = bar
        ? 0.0
        : media.padding.left + margin + ResponsiveNavigation.widthOf(style);

    // Pages see the space they really have, and pad their scroll views by
    // the height of the floating bar.
    final tabMedia = media.copyWith(
      size: Size(media.size.width - inset, media.size.height),
      padding: media.padding.copyWith(
        left: bar ? media.padding.left : 0,
        bottom: media.padding.bottom +
            (bar ? ResponsiveNavigation.barHeight + margin + 10 : 12),
      ),
    );

    return Scaffold(
      // The keyboard must not push the navigation around.
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            left: inset,
            child: MediaQuery(
              data: tabMedia,
              child: FadeTransition(
                opacity: _curve,
                child: SlideTransition(
                  position:
                      Tween(begin: const Offset(0, 0.025), end: Offset.zero)
                          .animate(_curve),
                  child: IndexedStack(
                    index: _index,
                    sizing: StackFit.expand,
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        // Pause carousels and shimmers of hidden tabs.
                        TickerMode(
                          enabled: i == _index,
                          child: _visited.contains(i)
                              ? _tabs[i]
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: media.padding.left + margin,
            right: bar ? media.padding.right + margin : null,
            top: bar ? null : media.padding.top + margin,
            bottom: media.padding.bottom + margin,
            child: ListenableBuilder(
              listenable: DownloadsProvider.instance,
              builder: (context, _) {
                final active = DownloadsProvider.instance.downloads
                    .where((d) => d.isActive || d.isQueued)
                    .length;
                return ResponsiveNavigation(
                  currentIndex: _index,
                  onTap: _select,
                  style: style,
                  items: [
                    const NavItem(AppIcons.home, AppIcons.homeFill, 'Home'),
                    NavItem(AppIcons.library, AppIcons.libraryFill, 'Library',
                        badge: active),
                    const NavItem(
                        AppIcons.discover, AppIcons.discoverFill, 'Discover'),
                    const NavItem(
                        AppIcons.person, AppIcons.personFill, 'Profile'),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
