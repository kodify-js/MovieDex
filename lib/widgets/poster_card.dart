import 'package:flutter/material.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/motion.dart';

/// Interactive poster: scales up + lifts on hover/focus (desktop), scales
/// down while pressed (touch). Optional title overlay, badge and Hero.
class PosterCard extends StatefulWidget {
  final String imageUrl;
  final VoidCallback? onTap;

  /// Shows a "more" button in the corner; a long press does the same.
  final VoidCallback? onMore;
  final Object? heroTag;
  final String? title;
  final String? subtitle;
  final Widget? badge;
  final double radius;
  final String? semanticLabel;
  final double? watchProgress;

  /// Approximate rendered width; used to decode a smaller image.
  final double? width;

  const PosterCard({
    super.key,
    required this.imageUrl,
    this.onTap,
    this.onMore,
    this.heroTag,
    this.title,
    this.subtitle,
    this.badge,
    this.radius = 10,
    this.semanticLabel,
    this.width,
    this.watchProgress,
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
    final scale = _pressed ? 0.97 : (lifted ? 1.03 : 1.0);
    final radius = BorderRadius.circular(widget.radius);

    return Semantics(
      label: widget.semanticLabel ?? widget.title,
      button: widget.onTap != null,
      child: AnimatedScale(
        scale: scale,
        duration: Motion.of(context, Motion.medium),
        curve: Curves.easeOut,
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
              if (lifted)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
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
                if (widget.watchProgress case final progress?)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      color: Colors.redAccent,
                      backgroundColor: Colors.black54,
                      semanticsLabel: 'Watched',
                    ),
                  ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: radius,
                      splashColor: Colors.white.withValues(alpha: 0.1),
                      highlightColor: Colors.white.withValues(alpha: 0.05),
                      onTap: widget.onTap,
                      onLongPress: widget.onMore,
                      onHover: (v) => _set(() => _hovered = v),
                      onFocusChange: (v) => _set(() => _focused = v),
                      onHighlightChanged: (v) => _set(() => _pressed = v),
                    ),
                  ),
                ),
                if (widget.onMore != null)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Material(
                      type: MaterialType.transparency,
                      child: IconButton(
                        tooltip: 'More options',
                        onPressed: widget.onMore,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                            width: 42, height: 42),
                        icon: const DecoratedBox(
                          decoration: BoxDecoration(
                              color: Color(0x99000000), shape: BoxShape.circle),
                          child: Padding(
                            padding: EdgeInsets.all(5),
                            child: Icon(AppIcons.more,
                                size: 16, color: Colors.white),
                          ),
                        ),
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

/// Large chart position drawn beside a poster.
class RankNumber extends StatelessWidget {
  final int rank;
  final double height;
  const RankNumber({super.key, required this.rank, required this.height});

  /// Space the number needs to the left of its poster.
  static double widthFor(int rank, double height) =>
      height * (rank < 10 ? 0.24 : 0.46);

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Text(
        '$rank',
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: 'Inter',
          color: const Color(0xFF55555E),
          fontSize: height * 0.56,
          height: 0.8,
          fontWeight: FontWeight.w700,
          letterSpacing: -height * 0.05,
        ),
      ),
    );
  }
}
