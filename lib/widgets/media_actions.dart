import 'package:flutter/material.dart';
import 'package:moviedex/pages/local_player_page.dart';
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/glass.dart';

/// "Open file" and "Open link" buttons.
class MediaActions extends StatelessWidget {
  const MediaActions({super.key});

  static Future<void> openFiles(BuildContext context) async {
    try {
      final files = await MediaLibrary.instance.pickFiles();
      if (files.isEmpty || !context.mounted) return;
      await openMedia(context, files);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't open the file picker: $e")));
    }
  }

  static Future<void> openLink(BuildContext context) async {
    final item = await showDialog<MediaItem>(
        context: context, builder: (_) => const _LinkDialog());
    if (item != null && context.mounted) await openMedia(context, [item]);
  }

  /// Empties the list of recent videos after asking.
  static Future<void> removeAll(BuildContext context) async {
    final confirmed = await showSettingsConfirmDialog(
      context,
      title: 'Remove all your videos?',
      message: 'This empties the list and forgets where you stopped watching. '
          'The video files themselves are not deleted.',
      confirmLabel: 'Remove all',
      destructive: true,
    );
    if (confirmed) await MediaLibrary.instance.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        GlassButton(
          icon: AppIcons.folderOpen,
          label: 'Open file',
          onPressed: () => openFiles(context),
        ),
        GlassButton(
          icon: AppIcons.link,
          label: 'Open link',
          onPressed: () => openLink(context),
        ),
      ],
    );
  }
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog();

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final item = MediaItem.fromLink(_controller.text);
    if (item == null) {
      setState(() =>
          _error = 'Enter a full address starting with http:// or https://');
      return;
    }
    Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Glass(
          radius: 32,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Open stream link',
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 18),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _submit(),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'HLS, DASH, MP4 or M3U playlist address',
                    hintText: 'https://',
                    errorText: _error,
                    errorMaxLines: 2,
                    prefixIcon: const Icon(AppIcons.link),
                  ),
                ),
                const SizedBox(height: 20),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(onPressed: _submit, child: const Text('Play')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
