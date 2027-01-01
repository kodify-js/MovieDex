import 'package:flutter/material.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/glass.dart';

/// Options for a poster in one of the saved lists: open it or take it out.
Future<void> showSavedTitleOptions(
    BuildContext context, SavedTitles list, ListItem item) async {
  final remove = await showGlassSheet<bool>(
    context,
    title: item.title,
    builder: (sheet) => SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(AppIcons.info),
            title: const Text('View details'),
            onTap: () => Navigator.pop(sheet, false),
          ),
          ListTile(
            leading: const Icon(AppIcons.delete, color: Colors.redAccent),
            title: Text('Remove from ${list.title}'),
            onTap: () => Navigator.pop(sheet, true),
          ),
        ],
      ),
    ),
  );
  if (remove == null || !context.mounted) return;
  if (!remove) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Infopage(
          id: item.contentId,
          type: item.type,
          title: item.title,
          posterUrl: item.poster,
        ),
      ),
    );
    return;
  }
  try {
    // The title disappears at once; only the cloud copy may take longer.
    final pending = list.remove(item);
    showSettingsSnack(context, 'Removed from ${list.title}');
    await pending;
  } catch (e) {
    if (context.mounted) {
      showSettingsSnack(context, 'Could not remove: $e', error: true);
    }
  }
}
