import 'package:flutter/material.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:shimmer/shimmer.dart';

/// Shimmer wrapper; static (no sweep) when animations are disabled.
class Skeleton extends StatelessWidget {
  final Widget child;
  const Skeleton({super.key, required this.child});

  static final Color base = const Color(0xFF18181B);
  static final Color highlight = const Color(0xFF26262A);

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      enabled: !Motion.reduced(context),
      period: const Duration(milliseconds: 1400),
      child: child,
    );
  }
}

/// A rounded placeholder block. Use inside a [Skeleton].
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double? height;
  final double radius;
  const SkeletonBox({super.key, this.width, this.height, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Placeholder for a horizontal poster row (title + posters).
class PosterRowSkeleton extends StatelessWidget {
  final bool showTitle;
  const PosterRowSkeleton({super.key, this.showTitle = true});

  @override
  Widget build(BuildContext context) {
    final w = Responsive.posterWidth(context);
    final h = Responsive.posterHeight(context);
    final pad = Responsive.pagePadding(context);
    return Skeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showTitle)
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 24, pad, 12),
              child: const SkeletonBox(width: 160, height: 20, radius: 6),
            ),
          SizedBox(
            height: h + 12,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final count = (constraints.maxWidth / (w + 12)).ceil() + 1;
                return ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: pad, vertical: 6),
                  itemCount: count,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, __) => SkeletonBox(width: w, height: h),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder for the home carousel / hero banner.
class HeroSkeleton extends StatelessWidget {
  final double height;
  final bool fullBleed;
  const HeroSkeleton(
      {super.key, required this.height, this.fullBleed = false});

  @override
  Widget build(BuildContext context) {
    final pad = Responsive.pagePadding(context);
    return Container(
      height: height,
      margin: EdgeInsets.symmetric(horizontal: fullBleed ? 0 : pad),
      clipBehavior: Clip.antiAlias,
      decoration:
          BoxDecoration(borderRadius: BorderRadius.circular(fullBleed ? 0 : 14)),
      child: Skeleton(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black),
            Positioned(
              left: pad,
              bottom: 32,
              right: pad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FractionallySizedBox(
                    widthFactor: 0.5,
                    alignment: Alignment.centerLeft,
                    child: SkeletonBox(height: 36, radius: 8),
                  ),
                  const SizedBox(height: 20),
                  const Row(
                    children: [
                      Flexible(
                        child: SkeletonBox(width: 130, height: 44, radius: 8),
                      ),
                      SizedBox(width: 12),
                      Flexible(
                        child: SkeletonBox(width: 130, height: 44, radius: 8),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sliver grid of poster placeholders matching [Responsive.posterGridDelegate].
class SliverPosterGridSkeleton extends StatelessWidget {
  final int count;
  final double childAspectRatio;
  const SliverPosterGridSkeleton({
    super.key,
    this.count = 12,
    this.childAspectRatio = 2 / 3,
  });

  @override
  Widget build(BuildContext context) {
    return SliverGrid(
      gridDelegate: Responsive.posterGridDelegate(context,
          childAspectRatio: childAspectRatio),
      delegate: SliverChildBuilderDelegate(
        (context, index) => const Skeleton(child: SkeletonBox(radius: 16)),
        childCount: count,
      ),
    );
  }
}
