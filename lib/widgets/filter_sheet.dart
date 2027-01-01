import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/api/class/title_filters.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// Rounded toggle used for every filter choice.
class FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  /// Shows a cross: tapping removes the filter.
  final bool removable;

  const FilterPill({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
    this.removable = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final color = !selected
        ? Colors.white
        : ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
            ? Colors.white
            : const Color(0xFF111113);
    return Semantics(
      button: true,
      selected: selected,
      hint: removable ? 'Removes this filter' : null,
      child: Pressable(
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.medium),
          decoration: BoxDecoration(
            color: selected ? accent : const Color(0x2EFFFFFF),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 17, color: color),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (removable) ...[
                        const SizedBox(width: 7),
                        Icon(AppIcons.close, size: 13, color: color),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets the user edit all filters. Returns null when dismissed.
Future<TitleFilters?> showFilterSheet(
  BuildContext context,
  TitleFilters filters, {
  bool canChangeAnime = false,
}) {
  final draft = ValueNotifier(filters);
  return showGlassSheet<TitleFilters>(
    context,
    title: 'Filters',
    maxHeightFactor: 0.85,
    trailing: TextButton(
      onPressed: () => draft.value = draft.value.cleared(),
      child: const Text('Reset'),
    ),
    builder: (_) => _FilterForm(draft: draft, canChangeAnime: canChangeAnime),
  );
}

class _FilterForm extends StatelessWidget {
  final ValueNotifier<TitleFilters> draft;
  final bool canChangeAnime;
  const _FilterForm({required this.draft, required this.canChangeAnime});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: draft,
      builder: (context, filters, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _sections(filters),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
            child: GlassButton(
              primary: true,
              expand: true,
              label: 'Show titles',
              onPressed: () => Navigator.pop(context, filters),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _sections(TitleFilters f) {
    void set(TitleFilters value) => draft.value = value;

    /// Single choice with "Any"; tapping the current choice clears it.
    List<Widget> choice<T>(Iterable<T> values, T? current,
            String Function(T) label, void Function(T?) onChanged) =>
        [
          FilterPill(
              label: 'Any',
              selected: current == null,
              onTap: () => onChanged(null)),
          for (final value in values)
            FilterPill(
              label: label(value),
              selected: value == current,
              onTap: () => onChanged(value == current ? null : value),
            ),
        ];

    List<Widget> genres(List<Genre> all) => [
          for (final genre in all)
            if (f.type == null || genre.of(f.type!) != null)
              FilterPill(
                label: genre.name,
                selected: f.genres.contains(genre),
                onTap: () => set(f.toggleGenre(genre)),
              ),
        ];

    return [
      _Section('Type', [
        ...choice(
            ContentType.values,
            f.type,
            (t) => t == ContentType.movie ? 'Movies' : 'TV shows',
            (t) => set(f.copyWith(type: () => t))),
        if (canChangeAnime)
          FilterPill(
            label: 'Anime only',
            selected: f.anime,
            onTap: () => set(f.copyWith(anime: !f.anime)),
          ),
      ]),
      _Section('Sort by', [
        for (final sort in TitleSort.values)
          FilterPill(
            label: sort.label,
            selected: f.sort == sort,
            onTap: () => set(f.copyWith(sort: sort)),
          ),
      ]),
      _Section('Genres', genres(browseGenres)),
      _Section('Themes', genres(browseThemes)),
      if (f.genres.length > 1)
        _Section('Titles must match', [
          FilterPill(
            label: 'All of them',
            selected: !f.matchAny,
            onTap: () => set(f.copyWith(matchAny: false)),
          ),
          FilterPill(
            label: 'Any of them',
            selected: f.matchAny,
            onTap: () => set(f.copyWith(matchAny: true)),
          ),
        ]),
      _Section(
          'Released',
          choice(ReleasePeriod.values, f.period, (p) => p.label,
              (p) => set(f.copyWith(period: () => p)))),
      _Section(
          'Rating',
          choice(ratingSteps, f.minRating, (r) => '★ $r+',
              (r) => set(f.copyWith(minRating: () => r)))),
      if (f.type == ContentType.movie)
        _Section(
            'Length',
            choice(MovieLength.values, f.length, (l) => l.label,
                (l) => set(f.copyWith(length: () => l)))),
      if (!f.anime)
        _Section(
            'Original language',
            choice(
                browseLanguages.keys,
                f.language,
                (code) => browseLanguages[code]!,
                (code) => set(f.copyWith(language: () => code)))),
    ];
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section(this.title, this.children);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}
