import 'package:flutter/material.dart';
import 'package:moviedex/utils/app_icons.dart';

/// Pill that opens a menu of seasons (1-based).
class SeasonPicker extends StatelessWidget {
  final int season;
  final int count;
  final ValueChanged<int> onChanged;

  const SeasonPicker({
    super.key,
    required this.season,
    required this.count,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<int>(
        tooltip: 'Choose season',
        initialValue: season,
        onSelected: onChanged,
        itemBuilder: (_) => [
          for (var i = 1; i <= count; i++)
            PopupMenuItem(value: i, child: Text('Season $i')),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Season $season',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                const Icon(AppIcons.chevronDown, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
