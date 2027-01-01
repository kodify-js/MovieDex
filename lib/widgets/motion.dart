import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';

/// Motion tokens shared by the UI. Every animation goes through these so the
/// "reduce motion" setting (MediaQuery.disableAnimations) turns them off.
abstract final class Motion {
  static const Duration short = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration long = Duration(milliseconds: 350);

  /// Standard emphasized curve (enter + exit).
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;

  /// Emphasized decelerate: elements entering the screen.
  static const Curve enter = Easing.emphasizedDecelerate;

  /// Emphasized accelerate: elements leaving the screen.
  static const Curve exit = Easing.emphasizedAccelerate;

  /// Lively overshoot for glass surfaces and press feedback.
  static const Curve spring = Cubic(0.3, 1.45, 0.45, 1);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or zero when animations are disabled.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// Staggered fade + slide entrance for list/grid items. Must be used below an
/// [AnimationLimiter] (so items only animate on first appearance). Does
/// nothing when animations are disabled.
class StaggeredEntrance extends StatelessWidget {
  final int index;
  final Widget child;

  /// Grid column count; 1 for lists.
  final int columnCount;

  /// Slide horizontally (for horizontal rows) instead of vertically.
  final bool horizontal;

  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.columnCount = 1,
    this.horizontal = false,
  });

  static const Duration _duration = Duration(milliseconds: 320);
  static const Duration _delay = Duration(milliseconds: 20);

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;

    // Cap the delay so items far down a long list don't wait seconds.
    final position = index.clamp(0, 12);
    final animated = SlideAnimation(
      curve: Motion.enter,
      verticalOffset: horizontal ? 0 : 10,
      horizontalOffset: horizontal ? 12 : 0,
      child: FadeInAnimation(curve: Motion.enter, child: child),
    );

    if (columnCount > 1) {
      return AnimationConfiguration.staggeredGrid(
        position: position,
        columnCount: columnCount,
        duration: _duration,
        delay: _delay,
        child: animated,
      );
    }
    return AnimationConfiguration.staggeredList(
      position: position,
      duration: _duration,
      delay: _delay,
      child: animated,
    );
  }
}

/// Simple one-shot fade + slight upward slide when first built.
class FadeInUp extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final Duration delay;
  final double offset;

  const FadeInUp({
    super.key,
    required this.child,
    this.duration = Motion.long,
    this.delay = Duration.zero,
    this.offset = 8,
  });

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    final total = duration + delay;
    final start = total.inMicroseconds == 0
        ? 0.0
        : delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Motion.enter),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * offset),
          child: child,
        ),
      ),
    );
  }
}

/// Wraps [child] in a [Hero] when [tag] is set and animations are enabled.
class MaybeHero extends StatelessWidget {
  final Object? tag;
  final Widget child;
  const MaybeHero({super.key, required this.tag, required this.child});

  @override
  Widget build(BuildContext context) {
    if (tag == null || Motion.reduced(context)) return child;
    return Hero(tag: tag!, child: child);
  }
}
