import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moviedex/api/class/episode_class.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// Offers the next episode near the end and starts a countdown on completion.
class NextEpisodeButton extends StatefulWidget {
  final Episode episode;
  final bool autoAdvance;
  final VoidCallback onPlay;
  final VoidCallback onCancel;

  const NextEpisodeButton({
    super.key,
    required this.episode,
    required this.autoAdvance,
    required this.onPlay,
    required this.onCancel,
  });

  static bool shouldOffer(Duration position, Duration duration,
      {required bool completed}) {
    if (duration <= Duration.zero) return false;
    return completed ||
        (position.inMilliseconds >= duration.inMilliseconds * 0.9 &&
            duration - position <= const Duration(seconds: 30));
  }

  @override
  State<NextEpisodeButton> createState() => _NextEpisodeButtonState();
}

class _NextEpisodeButtonState extends State<NextEpisodeButton> {
  static const _countdownSeconds = 5;
  Timer? _countdown;
  int _remaining = _countdownSeconds;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void didUpdateWidget(NextEpisodeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episode.id != widget.episode.id ||
        oldWidget.autoAdvance != widget.autoAdvance) {
      _countdown?.cancel();
      _remaining = _countdownSeconds;
      _submitted = false;
      _startCountdown();
    }
  }

  void _startCountdown() {
    if (!widget.autoAdvance) return;
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_remaining == 1) {
        _play();
      } else {
        setState(() => _remaining--);
      }
    });
  }

  void _play() {
    if (_submitted) return;
    _submitted = true;
    _countdown?.cancel();
    widget.onPlay();
  }

  @override
  void dispose() {
    _countdown?.cancel();
    super.dispose();
  }

  void _stay() {
    _countdown?.cancel();
    widget.onCancel();
  }

  @override
  Widget build(BuildContext context) {
    // Solid rather than glass: a live blur over playing video is expensive.
    return FadeInUp(
      offset: 16,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0x1FFFFFFF)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _details(context),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (widget.autoAdvance) ...[
                      _CardButton(label: 'Stay here', onPressed: _stay),
                      const SizedBox(width: 8),
                    ],
                    Expanded(child: _playButton(context)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context) {
    final theme = Theme.of(context);
    final episode = widget.episode;
    return InkWell(
      // The button below already exposes this action to screen readers.
      excludeFromSemantics: true,
      borderRadius: BorderRadius.circular(10),
      onTap: _play,
      child: Row(
        children: [
          if (episode.image.isNotEmpty) ...[
            CachedPoster(
              imageUrl: episode.image,
              width: 112,
              height: 63,
              borderRadius: BorderRadius.circular(10),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: episode.image.isEmpty ? 6 : 0, vertical: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Up next · S${episode.season} E${episode.episode}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    episode.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600, height: 1.25),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _playButton(BuildContext context) {
    if (!widget.autoAdvance) {
      return _CardButton(
        label: 'Next episode',
        icon: AppIcons.next,
        progress: 1,
        onPressed: _play,
      );
    }
    // Each tick fills the next fifth, so the bar is full when playback starts.
    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.episode.id),
      tween: Tween(
        begin: 0,
        end: (_countdownSeconds - _remaining + 1) / _countdownSeconds,
      ),
      duration: Motion.of(context, const Duration(seconds: 1)),
      builder: (context, progress, _) => _CardButton(
        label: 'Next episode · ${_remaining}s',
        icon: AppIcons.next,
        progress: progress,
        onPressed: _play,
      ),
    );
  }
}

/// Card action. With [progress] it is the primary (white) button, filled from
/// the left up to that fraction; without, a quiet translucent one.
class _CardButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final double? progress;
  final VoidCallback onPressed;

  const _CardButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    final color = progress == null ? Colors.white : const Color(0xFF111113);
    return Semantics(
      button: true,
      child: Pressable(
        child: Material(
          color: progress == null
              ? const Color(0x2EFFFFFF)
              : const Color(0xFFB4B4BA),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: progress == null
                ? null
                : BoxDecoration(
                    gradient: LinearGradient(
                      colors: const [Colors.white, Colors.transparent],
                      stops: [progress, progress],
                    ),
                  ),
            child: InkWell(
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 16, color: color),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            maxLines: 1,
                            style: TextStyle(
                              color: color,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              // Keeps the label still as the seconds change.
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                        ),
                      ),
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
