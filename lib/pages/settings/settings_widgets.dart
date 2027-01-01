// MovieDex - shared building blocks for the Settings screen.
//
// Part of MovieDex - MIT Licensed

import 'package:flutter/material.dart';

/// One selectable value of a choice / segmented setting.
class SettingsOption<T> {
  final T value;
  final String label;
  final String? description;
  const SettingsOption(this.value, this.label, {this.description});
}

/// A titled card grouping several setting tiles.
class SettingsGroup extends StatelessWidget {
  final String? title;
  final String? footer;
  final List<Widget> children;

  const SettingsGroup({
    super.key,
    this.title,
    this.footer,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tiles = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        tiles.add(Divider(
          height: 1,
          indent: 16,
          endIndent: 16,
          color: scheme.outlineVariant.withValues(alpha: 0.35),
        ));
      }
      tiles.add(children[i]);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                title!,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            color: scheme.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: tiles,
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                footer!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Large header shown above each section (icon, title, description).
class SettingsSectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? description;

  const SettingsSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.description,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: scheme.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (description != null)
                  Text(
                    description!,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Plain tappable tile.
class SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : null;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: color == null ? null : TextStyle(color: color)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: TextStyle(color: scheme.onSurfaceVariant)),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

/// On/off setting.
class SettingsSwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const SettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SwitchListTile(
      secondary: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: TextStyle(color: scheme.onSurfaceVariant)),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Tile that opens a dialog with a single-choice list.
class SettingsChoiceTile<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final T value;
  final List<SettingsOption<T>> options;
  final ValueChanged<T> onChanged;

  const SettingsChoiceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  String get _currentLabel {
    for (final o in options) {
      if (o.value == value) return o.label;
    }
    return '$value';
  }

  Future<void> _pick(BuildContext context) async {
    final picked = await showDialog<SettingsOption<T>>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SimpleDialog(
          title: Text(title),
          children: [
            for (final o in options)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(
                  o.value == value
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: o.value == value ? scheme.primary : null,
                ),
                title: Text(o.label),
                subtitle: o.description == null ? null : Text(o.description!),
                onTap: () => Navigator.pop(ctx, o),
              ),
          ],
        );
      },
    );
    if (picked != null && picked.value != value) onChanged(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(_currentLabel, style: TextStyle(color: scheme.primary)),
      trailing: const Icon(Icons.unfold_more_rounded),
      onTap: () => _pick(context),
    );
  }
}

/// Tile with a segmented button underneath (few short options).
class SettingsSegmentedTile<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final T value;
  final List<SettingsOption<T>> options;
  final ValueChanged<T> onChanged;

  const SettingsSegmentedTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: theme.listTileTheme.iconColor),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.bodyLarge),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<T>(
              showSelectedIcon: false,
              segments: [
                for (final o in options)
                  ButtonSegment<T>(value: o.value, label: Text(o.label)),
              ],
              selected: {value},
              onSelectionChanged: (s) {
                if (s.isNotEmpty) onChanged(s.first);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Slider setting. The value is saved when the drag ends; [previewBuilder]
/// renders a live preview of the value being dragged.
class SettingsSliderTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double value) format;
  final ValueChanged<double> onChanged;
  final Widget Function(BuildContext context, double value)? previewBuilder;

  const SettingsSliderTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.format,
    required this.onChanged,
    this.previewBuilder,
  });

  @override
  State<SettingsSliderTile> createState() => _SettingsSliderTileState();
}

class _SettingsSliderTileState extends State<SettingsSliderTile> {
  double? _dragValue;

  @override
  void didUpdateWidget(covariant SettingsSliderTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The saved value arrived: stop showing the local drag value.
    if (oldWidget.value != widget.value) _dragValue = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value =
        (_dragValue ?? widget.value).clamp(widget.min, widget.max).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(widget.icon),
            title: Text(widget.title),
            subtitle: widget.subtitle == null
                ? null
                : Text(widget.subtitle!,
                    style:
                        TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            trailing: Text(
              widget.format(value),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Slider(
              value: value,
              min: widget.min,
              max: widget.max,
              divisions: widget.divisions,
              label: widget.format(value),
              onChanged: (v) => setState(() => _dragValue = v),
              onChangeEnd: (v) {
                if (v != widget.value) {
                  widget.onChanged(v);
                } else {
                  setState(() => _dragValue = null);
                }
              },
            ),
          ),
          if (widget.previewBuilder != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: widget.previewBuilder!(context, value),
            ),
        ],
      ),
    );
  }
}

/// Asks the user to confirm an action. Resolves to true when confirmed.
Future<bool> showSettingsConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Shows a short message at the bottom of the screen.
void showSettingsSnack(BuildContext context, String message,
    {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(
        message,
        style: error
            ? TextStyle(color: Theme.of(context).colorScheme.onError)
            : null,
      ),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    ));
}
