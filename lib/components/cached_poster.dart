import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/skeletons.dart';

/// Network poster/backdrop with disk cache, a shimmer placeholder and a short
/// fade-in (disabled with reduce motion).
class CachedPoster extends StatelessWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final BoxFit fit;
  final Alignment alignment;

  /// Logical width the image is displayed at; when set the image is decoded
  /// at that size (saves memory in long rows/grids).
  final double? decodeWidth;

  /// Whether to show the shimmer while loading. Disable when something is
  /// already painted underneath (e.g. a low-res preview) so the image simply
  /// fades in over it.
  final bool showPlaceholder;

  /// Whether to draw the broken-image box on failure.
  final bool showError;

  const CachedPoster({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.borderRadius,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.decodeWidth,
    this.showPlaceholder = true,
    this.showError = true,
  });

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final targetWidth = decodeWidth ?? width;
    final Widget image = imageUrl.isEmpty
        ? _error()
        : CachedNetworkImage(
            imageUrl: imageUrl,
            width: width,
            height: height,
            fit: fit,
            alignment: alignment,
            // Same singleton cache as CachedImageService.
            cacheManager: DefaultCacheManager(),
            memCacheWidth: targetWidth != null && targetWidth.isFinite
                ? (targetWidth * dpr).round()
                : null,
            fadeInDuration: Motion.of(context, Motion.medium),
            fadeOutDuration: Motion.of(context, Motion.short),
            placeholder: (context, url) => showPlaceholder
                ? Skeleton(
                    child: SkeletonBox(width: width, height: height, radius: 0),
                  )
                : const SizedBox.shrink(),
            errorWidget: (context, url, error) => _error(),
          );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: image);
    }
    return image;
  }

  Widget _error() => !showError
      ? const SizedBox.shrink()
      : Container(
          width: width,
          height: height,
          color: const Color(0xFF212125),
          alignment: Alignment.center,
          child: const Icon(AppIcons.brokenImage, color: Colors.white38),
        );
}
