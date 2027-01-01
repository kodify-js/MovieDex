import 'package:flutter/material.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/motion.dart';

/// Dimmed artwork filling the player until there is a picture.
class PlayerBackdrop extends StatelessWidget {
  final String imageUrl;
  const PlayerBackdrop({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        if (imageUrl.isNotEmpty)
          CachedPoster(
            imageUrl: imageUrl,
            decodeWidth: MediaQuery.sizeOf(context).longestSide,
            showPlaceholder: false,
            showError: false,
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xB3000000), Color(0x80000000), Color(0xD9000000)],
            ),
          ),
        ),
      ],
    );
  }
}

/// The player before playback: artwork, what is about to play, and either
/// progress or, when [unavailable], what to do next.
class PlayerWaitingView extends StatelessWidget {
  final String backdrop;
  final String title;
  final String? subtitle;
  final bool unavailable;

  /// Name of the server being tried, shown above the progress bar.
  final String? server;
  final VoidCallback onBack;
  final VoidCallback? onRetry;

  /// Further options, shown in the top right corner.
  final List<Widget> actions;

  const PlayerWaitingView({
    super.key,
    required this.backdrop,
    required this.title,
    this.subtitle,
    this.unavailable = false,
    this.server,
    required this.onBack,
    this.onRetry,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PlayerBackdrop(imageUrl: backdrop),
        SafeArea(
          minimum: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: onBack,
                    color: Colors.white,
                    icon: const Icon(AppIcons.back, size: 22),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600),
                        ),
                        if (subtitle != null)
                          Text(subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13)),
                      ],
                    ),
                  ),
                  for (final action in actions)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: ConstrainedBox(
                        // Leaves room for the title on small phones.
                        constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                        child: action,
                      ),
                    ),
                ],
              ),
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: Motion.of(context, Motion.medium),
                    child: unavailable ? _unavailable() : _loading(),
                  ),
                ),
              ),
              if (!unavailable && server != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: AnimatedSwitcher(
                    duration: Motion.of(context, Motion.short),
                    child: Text(
                      'Trying $server',
                      key: ValueKey(server),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                ),
              if (!unavailable)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: Colors.white,
                    backgroundColor: Colors.white24,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _loading() => const Text(
        'Getting your video ready…',
        key: ValueKey('loading'),
        style: TextStyle(
            color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
      );

  Widget _unavailable() => SingleChildScrollView(
        key: const ValueKey('unavailable'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Not available right now',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              "We couldn't find a way to play this title.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF111113)),
                child: const Text('Try again'),
              ),
            ],
          ],
        ),
      );
}
