import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/pages/watch_page.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';

/// Kept for backwards compatibility; prefer [DragScrollBehavior].
class CarouselScrollBehavior extends DragScrollBehavior {
  const CarouselScrollBehavior();
}

/// Full-bleed hero carousel for the browse pages.
///
/// Height comes from [Responsive.heroHeight] (aspect-ratio based, clamped
/// for short/landscape windows). Text and buttons parallax/fade with the page
/// offset, page dots show the position and, on wide/pointer screens, arrow
/// buttons appear on hover. Auto-advances every 8s unless reduce motion is on
/// or the user is interacting.
class Carousel extends StatefulWidget {
  const Carousel({super.key, required this.data});

  final List<Contentclass> data;

  @override
  State<Carousel> createState() => _CarouselState();
}

class _CarouselState extends State<Carousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _page = 0;
  bool _hovering = false;

  static const _autoAdvance = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (widget.data.length < 2) return;
    _timer = Timer.periodic(_autoAdvance, (_) {
      if (!mounted || _hovering || !_controller.hasClients) return;
      // No auto-advance with reduce motion, or while the tab is hidden.
      if (Motion.reduced(context) || !TickerMode.valuesOf(context).enabled) {
        return;
      }
      _goTo((_page + 1) % widget.data.length);
    });
  }

  void _goTo(int page) {
    if (!_controller.hasClients) return;
    if (Motion.reduced(context)) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(page,
          duration: const Duration(milliseconds: 600),
          curve: Motion.emphasized);
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = Responsive.heroHeight(context);
    final showArrows = widget.data.length > 1 &&
        Responsive.isTabletOrLarger(context) &&
        (Responsive.hasPointer || Responsive.isDesktop(context));

    return SizedBox(
      height: height,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: Stack(
          children: [
            Positioned.fill(
              child: ScrollConfiguration(
                behavior: const DragScrollBehavior(),
                child: NotificationListener<ScrollStartNotification>(
                  onNotification: (n) {
                    // User drag: restart the auto-advance countdown.
                    if (n.dragDetails != null) _restartTimer();
                    return false;
                  },
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: widget.data.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, index) => _CarouselItem(
                      content: widget.data[index],
                      index: index,
                      controller: _controller,
                      height: height,
                    ),
                  ),
                ),
              ),
            ),
            if (widget.data.length > 1)
              Positioned(
                right: Responsive.pagePadding(context),
                bottom: 14,
                child: _Dots(count: widget.data.length, current: _page),
              ),
            if (showArrows) ...[
              _arrow(left: true),
              _arrow(left: false),
            ],
          ],
        ),
      ),
    );
  }

  Widget _arrow({required bool left}) {
    final visible =
        _hovering && (left ? _page > 0 : _page < widget.data.length - 1);
    return Positioned(
      left: left ? 8 : null,
      right: left ? null : 8,
      top: 0,
      bottom: 0,
      child: Center(
        child: IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: Motion.of(context, Motion.short),
            child: IconButton.filledTonal(
              tooltip: left ? 'Previous' : 'Next',
              iconSize: 28,
              onPressed: () {
                _restartTimer();
                _goTo(_page + (left ? -1 : 1));
              },
              icon: Icon(left
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded),
            ),
          ),
        ),
      ),
    );
  }
}

class _CarouselItem extends StatelessWidget {
  final Contentclass content;
  final int index;
  final PageController controller;
  final double height;

  const _CarouselItem({
    required this.content,
    required this.index,
    required this.controller,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final width = MediaQuery.sizeOf(context).width;
    final pad = Responsive.pagePadding(context);
    final compact = Responsive.isCompact(context);
    final short = height < 340;

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTitle(context, width, compact),
        SizedBox(height: short ? 12 : (compact ? 18 : 28)),
        _buildButtons(context, compact),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        CachedPoster(
          imageUrl: content.backdrop,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          decodeWidth: width,
        ),
        // Bottom-up fade into the page background.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              stops: const [0.0, 0.3, 0.7, 1.0],
              colors: [
                surface,
                surface.withValues(alpha: 0.85),
                surface.withValues(alpha: 0.25),
                Colors.transparent,
              ],
            ),
          ),
        ),
        // Side scrim so text stays readable on wide screens.
        if (!compact)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.55],
                colors: [
                  surface.withValues(alpha: 0.7),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        Positioned(
          left: pad,
          right: pad,
          bottom: short ? 24 : (compact ? 32 : 48),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: compact ? double.infinity : 560,
              ),
              child: _Parallax(
                controller: controller,
                index: index,
                child: info,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTitle(BuildContext context, double width, bool compact) {
    final titleSize = Responsive.value(context,
        compact: 26.0, medium: 32.0, expanded: 38.0, large: 44.0);
    final fallback = Text(
      content.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.white,
        fontSize: titleSize,
        fontWeight: FontWeight.bold,
        height: 1.15,
        shadows: [
          Shadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 4),
        ],
      ),
    );
    final logo = content.logoPath;
    if (logo == null || logo.isEmpty) return fallback;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: compact ? width * 0.6 : 360,
        maxHeight: (height * 0.28).clamp(48.0, 140.0),
      ),
      child: Image.network(
        logo,
        fit: BoxFit.contain,
        alignment: Alignment.bottomLeft,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }

  Widget _buildButtons(BuildContext context, bool compact) {
    final watch = _ActionButton(
      onPressed: () => _navigateToWatch(context),
      icon: Icons.play_arrow_rounded,
      label: 'Watch Now',
      isPrimary: true,
      large: !compact,
    );
    final info = _ActionButton(
      onPressed: () => _navigateToInfo(context),
      icon: Icons.info_outline_rounded,
      label: 'More Info',
      isPrimary: false,
      large: !compact,
    );
    if (compact) {
      // Two equal buttons that always fit (down to 320dp / large text).
      return Row(
        children: [
          Expanded(child: watch),
          const SizedBox(width: 12),
          Expanded(child: info),
        ],
      );
    }
    return Wrap(spacing: 16, runSpacing: 12, children: [watch, info]);
  }

  void _navigateToWatch(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WatchPage(data: content, title: content.title),
      ),
    );
  }

  void _navigateToInfo(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Infopage(
          id: content.id,
          title: content.title,
          type: content.type,
          posterUrl: content.poster,
        ),
      ),
    );
  }
}

/// Fades/slides the foreground content with the page offset.
class _Parallax extends StatelessWidget {
  final PageController controller;
  final int index;
  final Widget child;

  const _Parallax({
    required this.controller,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        double offset = 0;
        if (controller.hasClients &&
            controller.position.hasContentDimensions &&
            controller.page != null) {
          offset = (controller.page! - index).clamp(-1.0, 1.0);
        }
        return Opacity(
          opacity: (1 - offset.abs() * 1.4).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(-offset * 60, 0),
            child: child,
          ),
        );
      },
    );
  }
}

class _Dots extends StatelessWidget {
  final int count;
  final int current;
  const _Dots({required this.count, required this.current});

  @override
  Widget build(BuildContext context) {
    // Too many dots look noisy on phones; show a compact counter instead.
    if (count > 12 && Responsive.isCompact(context)) {
      return Text(
        '${current + 1} / $count',
        style: const TextStyle(color: Colors.white70, fontSize: 12),
      );
    }
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.emphasized,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == current ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(
              color:
                  i == current ? primary : Colors.white.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final VoidCallback onPressed;
  final IconData icon;
  final String label;
  final bool isPrimary;
  final bool large;

  const _ActionButton({
    required this.onPressed,
    required this.icon,
    required this.label,
    required this.isPrimary,
    required this.large,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.all(
          isPrimary
              ? Theme.of(context).colorScheme.primary
              : Colors.black.withValues(alpha: 0.7),
        ),
        overlayColor:
            WidgetStateProperty.all(Colors.white.withValues(alpha: 0.12)),
        padding: WidgetStateProperty.all(
          EdgeInsets.symmetric(
            horizontal: large ? 24 : 12,
            vertical: large ? 16 : 12,
          ),
        ),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: large ? 28 : 22, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 16,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
