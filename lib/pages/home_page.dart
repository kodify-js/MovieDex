import 'package:flutter/material.dart';
import 'package:moviedex/components/responsive_navigation.dart';
import 'package:moviedex/pages/downloads_page.dart';
import 'package:moviedex/pages/movie_page.dart';
import 'package:moviedex/pages/profile_page.dart';
import 'package:moviedex/pages/tvshow_page.dart';
import 'package:moviedex/providers/downloads_provider.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';

/// Root page with the main navigation (bottom bar on phones, rail on
/// tablets/desktop). Tabs keep their state (IndexedStack); the incoming tab
/// fades through (fade + slight scale) when switching.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late int currentIndex =
      SettingsService.instance.startupTab.clamp(0, _pages.length - 1);

  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  late final Animation<double> _opacity =
      CurvedAnimation(parent: _fade, curve: Motion.enter);
  late final Animation<double> _scale = Tween<double>(begin: 0.97, end: 1)
      .animate(CurvedAnimation(parent: _fade, curve: Motion.enter));

  static const List<Widget> _pages = [
    Movie(),
    Tvshows(),
    DownloadsPage(embedded: true),
    ProfilePage(),
  ];

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  List<NavigationDestination> _navItems(int activeDownloads) => [
        const NavigationDestination(
          icon: Icon(Icons.movie_outlined),
          selectedIcon: Icon(Icons.movie_rounded),
          label: 'Movies',
        ),
        const NavigationDestination(
          icon: Icon(Icons.tv_outlined),
          selectedIcon: Icon(Icons.tv_rounded),
          label: 'TV Shows',
        ),
        NavigationDestination(
          icon: Badge(
            isLabelVisible: activeDownloads > 0,
            label: Text('$activeDownloads'),
            child: const Icon(Icons.download_outlined),
          ),
          selectedIcon: Badge(
            isLabelVisible: activeDownloads > 0,
            label: Text('$activeDownloads'),
            child: const Icon(Icons.download_rounded),
          ),
          label: 'Downloads',
        ),
        const NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          selectedIcon: Icon(Icons.person_rounded),
          label: 'Profile',
        ),
      ];

  void _select(int index) {
    if (index == currentIndex) return;
    setState(() => currentIndex = index);
    if (Motion.reduced(context)) {
      _fade.value = 1;
    } else {
      _fade.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final useRail = Responsive.useNavigationRail(context);

    final body = FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: IndexedStack(
          index: currentIndex,
          children: [
            for (var i = 0; i < _pages.length; i++)
              // Pause tickers (carousels, shimmers) of hidden tabs.
              TickerMode(enabled: i == currentIndex, child: _pages[i]),
          ],
        ),
      ),
    );

    return ListenableBuilder(
      listenable: DownloadsProvider.instance,
      builder: (context, _) {
        final active = DownloadsProvider.instance.downloads
            .where((d) => d.isActive || d.isQueued)
            .length;
        final items = _navItems(active);

        return Scaffold(
          // Same tree shape for rail/bar so tabs keep state on resize.
          body: Row(
            children: [
              if (useRail)
                ResponsiveNavigation(
                  currentIndex: currentIndex,
                  onTap: _select,
                  items: items,
                ),
              Expanded(key: const ValueKey('home-body'), child: body),
            ],
          ),
          bottomNavigationBar: useRail
              ? null
              : ResponsiveNavigation(
                  currentIndex: currentIndex,
                  onTap: _select,
                  items: items,
                ),
        );
      },
    );
  }
}
