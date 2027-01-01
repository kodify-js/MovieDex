import 'package:flutter/material.dart';
import 'package:moviedex/api/class/title_filters.dart';
import 'package:moviedex/pages/movie_page.dart';
import 'package:moviedex/pages/search_page.dart';
import 'package:moviedex/pages/tvshow_page.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/anime_toggle.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/page_header.dart';
import 'package:moviedex/widgets/title_browser.dart';

/// Browse movies and TV shows by genre, or explore them with filters.
class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  int _section = 0;
  bool _tvVisited = false;
  bool _exploreVisited = false;
  TitleFilters _filters = const TitleFilters();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SettingsService.instance,
        builder: (context, _) =>
            _build(context, SettingsService.instance.animeMode),
      );

  Widget _build(BuildContext context, bool anime) {
    final pad = Responsive.pagePadding(context);
    final enabled = TickerMode.valuesOf(context).enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Discover',
          actions: [
            const AnimeToggle(),
            GlassIconButton(
              icon: AppIcons.search,
              tooltip: 'Search',
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const SearchPage())),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 14),
          child: GlassSegments(
            labels: anime
                ? const ['Movies', 'Series', 'Explore']
                : const ['Movies', 'TV shows', 'Explore'],
            index: _section,
            onChanged: (i) => setState(() {
              _section = i;
              if (i == 1) _tvVisited = true;
              if (i == 2) _exploreVisited = true;
            }),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: IndexedStack(
              index: _section,
              sizing: StackFit.expand,
              children: [
                TickerMode(
                    enabled: enabled && _section == 0, child: Movie(anime: anime)),
                TickerMode(
                  enabled: enabled && _section == 1,
                  child: _tvVisited
                      ? Tvshows(anime: anime)
                      : const SizedBox.shrink(),
                ),
                TickerMode(
                  enabled: enabled && _section == 2,
                  child: _exploreVisited
                      ? TitleBrowser(
                          // Anime follows the switch in the header.
                          filters: _filters.copyWith(anime: anime),
                          onFiltersChanged: (f) => setState(() => _filters = f),
                          heroScope: 'explore',
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
