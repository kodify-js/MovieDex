import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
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
                      child: _BlurredArt(url),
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

/// Artwork blurred once into a tiny image. A live blur of the whole screen
/// would be drawn again for every frame of scrolling.
class _BlurredArt extends StatefulWidget {
  final String url;
  const _BlurredArt(this.url);

  @override
  State<_BlurredArt> createState() => _BlurredArtState();
}

class _BlurredArtState extends State<_BlurredArt>
    with SingleTickerProviderStateMixin {
  static const _opacity = 0.4;
  static const _sigma = 48.0;
  static const _width = 64;

  late final AnimationController _fade = AnimationController(
      vsync: this, upperBound: _opacity, duration: Motion.medium);
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_bake, onError: (_, __) {});
  ui.Image? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream != null) return;
    _stream = ResizeImage(
      CachedNetworkImageProvider(widget.url,
          cacheManager: DefaultCacheManager()),
      width: _width,
    ).resolve(createLocalImageConfiguration(context))
      ..addListener(_listener);
  }

  Future<void> _bake(ImageInfo info, bool _) async {
    final source = info.image;
    final bounds =
        Offset.zero & Size(source.width.toDouble(), source.height.toDouble());
    // The image will cover the screen, and the blur grows with it.
    final screen = MediaQuery.sizeOf(context);
    final scale =
        math.max(screen.width / bounds.width, screen.height / bounds.height);
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..clipRect(bounds)
      ..drawImage(
          source,
          Offset.zero,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
                sigmaX: _sigma / scale,
                sigmaY: _sigma / scale,
                tileMode: TileMode.clamp));
    final picture = recorder.endRecording();
    try {
      final baked = await picture.toImage(source.width, source.height);
      if (!mounted) {
        baked.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = baked;
      });
      if (Motion.reduced(context)) {
        _fade.value = _opacity;
      } else {
        _fade.forward();
      }
    } catch (e) {
      debugPrint('Could not blur artwork: $e');
    } finally {
      picture.dispose();
      info.dispose();
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _fade.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawImage(
        image: _image,
        fit: BoxFit.cover,
        opacity: _fade,
        filterQuality: FilterQuality.medium,
      );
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
