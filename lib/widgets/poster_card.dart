import 'package:flutter/material.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/widgets/motion.dart';

/// Interactive poster: scales up + lifts on hover/focus (desktop), scales
/// down while pressed (touch). Optional title overlay, badge and Hero.
class PosterCard extends StatefulWidget {
  final String imageUrl;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Object? heroTag;
  final String? title;
  final String? subtitle;
  final Widget? badge;
  final double radius;
  final String? semanticLabel;

  /// Approximate rendered width; used to decode a smaller image.
  final double? width;

  const PosterCard({
    super.key,
    required this.imageUrl,
    this.onTap,
    this.onLongPress,
    this.heroTag,
    this.title,
    this.subtitle,
    this.badge,
    this.radius = 12,
    this.semanticLabel,
    this.width,
  });

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  void _set(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lifted = _hovered || _focused;
    final scale = _pressed ? 0.96 : (lifted ? 1.05 : 1.0);
    final radius = BorderRadius.circular(widget.radius);

    return Semantics(
      label: widget.semanticLabel ?? widget.title,
      button: widget.onTap != null,
      child: AnimatedScale(
        scale: scale,
        duration: Motion.of(context, Motion.medium),
        curve: Motion.emphasized,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.emphasized,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: _focused ? theme.colorScheme.primary : Colors.transparent,
              width: 2,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: lifted ? 0.55 : 0.25),
                blurRadius: lifted ? 18 : 6,
                offset: Offset(0, lifted ? 8 : 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MaybeHero(
                  tag: widget.heroTag,
                  child: CachedPoster(
                    imageUrl: widget.imageUrl,
                    decodeWidth: widget.width,
                  ),
                ),
                if (widget.title != null) _buildTitle(),
                if (widget.badge != null)
                  Positioned(top: 8, left: 8, child: widget.badge!),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: radius,
                      splashColor: Colors.white.withValues(alpha: 0.1),
                      highlightColor: Colors.white.withValues(alpha: 0.05),
                      onTap: widget.onTap,
                      onLongPress: widget.onLongPress,
                      onHover: (v) => _set(() => _hovered = v),
                      onFocusChange: (v) => _set(() => _focused = v),
                      onHighlightChanged: (v) => _set(() => _pressed = v),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitle() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 24, 10, 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.75),
              Colors.black.withValues(alpha: 0.95),
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                height: 1.2,
              ),
            ),
            if (widget.subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                widget.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small frosted "#1" style badge for ranked rows.
class RankBadge extends StatelessWidget {
  final int rank;
  const RankBadge({super.key, required this.rank});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.5),
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(8),
        color: Colors.black.withValues(alpha: 0.55),
      ),
      child: Text(
        '#$rank',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
