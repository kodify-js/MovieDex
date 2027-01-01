import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// Plain page background, with a faint wash of [imageUrl] on title pages.
class Ambient extends StatelessWidget {
  final String? imageUrl;
  const Ambient({super.key, this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glass = GlassTheme.of(context);
    final base = theme.colorScheme.surface;
    if (glass.amoled) return ColoredBox(color: base);
    final url = imageUrl;

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: base),
          if (glass.strength != GlassStrength.solid)
            AnimatedSwitcher(
              duration: Motion.of(context, const Duration(milliseconds: 900)),
              child: url == null || url.isEmpty
                  ? const SizedBox.expand(key: ValueKey('none'))
                  : SizedBox.expand(
                      key: ValueKey(url),
                      child: Opacity(
                        opacity: 0.4,
                        // Decoded tiny: cheap, and already soft before blur.
                        child: ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                              sigmaX: 48, sigmaY: 48, tileMode: TileMode.clamp),
                          child: CachedPoster(
                            imageUrl: url,
                            decodeWidth: 48,
                            showPlaceholder: false,
                            showError: false,
                          ),
                        ),
                      ),
                    ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  base.withValues(alpha: 0.5),
                  base.withValues(alpha: 0.88),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scaffold for pages pushed above the shell, lit by [imageUrl].
class AmbientScaffold extends StatelessWidget {
  final String? imageUrl;
  final Widget body;
  const AmbientScaffold({super.key, this.imageUrl, required this.body});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Ambient(imageUrl: imageUrl),
        Scaffold(backgroundColor: Colors.transparent, body: body),
      ],
    );
  }
}
