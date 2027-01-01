import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/components/cached_poster.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/services/playback_launcher.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/utils/utils.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// Kept for backwards compatibility; prefer [DragScrollBehavior].
class CarouselScrollBehavior extends DragScrollBehavior {
  const CarouselScrollBehavior();
}

/// Featured titles for the browse pages.
///
/// With [fullBleed] the artwork runs edge to edge behind the status bar and
/// fades into the page. Arrow buttons appear on hover. Auto-advances every 8s
/// unless reduce motion is on or the user is interacting.
class Carousel extends StatefulWidget {
  const Carousel({
    super.key,
    required this.data,
    required this.height,
    this.fullBleed = false,
  });

  final List<Contentclass> data;
  final double height;
  final bool fullBleed;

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
    if (widget.data.isEmpty) return const SizedBox.shrink();
    final height = widget.height;
    final pad = Responsive.pagePadding(context);
    final showArrows = widget.data.length > 1 &&
        Responsive.isTabletOrLarger(context) &&
        (Responsive.hasPointer || Responsive.isDesktop(context));

    return Container(
      height: height,
      margin: EdgeInsets.symmetric(horizontal: widget.fullBleed ? 0 : pad),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.fullBleed ? 0 : 14),
      ),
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
                    onPageChanged: (i) {
                      setState(() => _page = i);
                    },
                    itemBuilder: (context, index) => _CarouselItem(
                      content: widget.data[index],
                      index: index,
                      controller: _controller,
                      height: height,
                      centered: widget.fullBleed,
                    ),
                  ),
                ),
              ),
            ),
            if (widget.data.length > 1)
              Positioned(
                left: widget.fullBleed ? 0 : null,
                right: widget.fullBleed ? 0 : 20,
                bottom: widget.fullBleed ? 6 : 18,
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
      left: left ? 16 : null,
      right: left ? null : 16,
      top: 0,
      bottom: 0,
      child: Center(
        child: IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: Motion.of(context, Motion.short),
            child: GlassIconButton(
              tooltip: left ? 'Previous' : 'Next',
              onPressed: () {
                _restartTimer();
                _goTo(_page + (left ? -1 : 1));
              },
              icon: left ? AppIcons.chevronLeft : AppIcons.chevronRight,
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
  final bool centered;

  const _CarouselItem({
    required this.content,
    required this.index,
    required this.controller,
    required this.height,
    required this.centered,
  });

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).colorScheme.surface;
    final width = MediaQuery.sizeOf(context).width;
    final pad =
        Responsive.value(context, compact: 16.0, medium: 28.0, large: 40.0);
    final compact = Responsive.isCompact(context);
    final short = height < 340;

    final info = Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTitle(context, width, compact),
        SizedBox(height: short ? 8 : 12),
        _buildMeta(),
        SizedBox(height: short ? 12 : 16),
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
          // Wide artwork cropped into a tall frame needs its full size.
          decodeWidth: centered ? height * 16 / 9 : width,
        ),
        // Ends in the page colour, so the artwork runs into the page.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              stops: const [0.0, 0.32, 0.62, 0.8, 1.0],
              colors: [
                page.withValues(alpha: centered ? 1 : 0.92),
                page.withValues(alpha: 0.72),
                page.withValues(alpha: 0.04),
                page.withValues(alpha: 0),
                page.withValues(alpha: centered ? 0.55 : 0),
              ],
            ),
          ),
        ),
        if (!compact)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                stops: const [0.0, 0.55],
                colors: [
                  page.withValues(alpha: 0.6),
                  page.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        Positioned(
          left: pad,
          right: pad,
          bottom: centered ? 26 : (short ? 20 : (compact ? 32 : 40)),
          child: Align(
            alignment:
                centered ? Alignment.bottomCenter : Alignment.bottomLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: compact ? 440 : 560,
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
    final fallback = Text(
      content.title,
      maxLines: 2,
      textAlign: centered ? TextAlign.center : TextAlign.start,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.white,
        fontSize: Responsive.value(context,
            compact: 30.0, medium: 34.0, expanded: 40.0, large: 46.0),
        fontWeight: FontWeight.w700,
        height: 1.08,
        letterSpacing: -0.8,
      ),
    );
    final logo = content.logoPath;
    if (logo == null || logo.isEmpty) return fallback;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: compact ? width * 0.66 : 360,
        maxHeight: (height * 0.24).clamp(44.0, 120.0),
      ),
      child: CachedNetworkImage(
        imageUrl: logo,
        fit: BoxFit.contain,
        alignment: centered ? Alignment.bottomCenter : Alignment.bottomLeft,
        fadeInDuration: Motion.of(context, Motion.medium),
        errorWidget: (_, __, ___) => fallback,
      ),
    );
  }

  Widget _buildMeta() {
    final date = content.releaseDate ?? '';
    final rating = content.rating ?? 0;
    return Text(
      [
        if (date.length >= 4) date.substring(0, 4),
        content.type == ContentType.tv.value ? 'Series' : 'Movie',
        if (rating > 0) '★ ${rating.toStringAsFixed(1)}',
      ].join('   '),
      maxLines: 1,
      style: const TextStyle(color: Color(0xFFD0D0D6), fontSize: 13),
    );
  }

  Widget _buildButtons(BuildContext context, bool compact) {
    // A series needs a season and episode first, so it opens its page.
    final series = content.type == ContentType.tv.value;
    final main = GlassButton(
      onPressed: () =>
          series ? _navigateToInfo(context) : _navigateToWatch(context),
      icon: series ? AppIcons.queue : AppIcons.play,
      label: series ? 'Episodes' : 'Play',
      primary: true,
      expand: compact,
    );
    final list = _MyListButton(content: content, expand: compact);
    final info = GlassButton(
      onPressed: () => _navigateToInfo(context),
      icon: AppIcons.info,
      label: 'Details',
      expand: compact,
    );
    if (compact) {
      return Row(
        children: [
          Expanded(child: main),
          const SizedBox(width: 10),
          Expanded(child: series ? list : info),
          if (!series) ...[
            const SizedBox(width: 10),
            _MyListButton(content: content, iconOnly: true),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [main, if (!series) info, list],
    );
  }

  void _navigateToWatch(BuildContext context) {
    PlaybackLauncher.play(context, data: content);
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

/// Adds the title to My List, or takes it out.
class _MyListButton extends StatelessWidget {
  final Contentclass content;
  final bool expand;
  final bool iconOnly;
  const _MyListButton(
      {required this.content, this.expand = false, this.iconOnly = false});

  Future<void> _toggle(BuildContext context, bool saved) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      saved
          ? await ListService.instance.removeFromList(content.id)
          : await ListService.instance.addToList(content);
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('Could not update My List: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        HiveHelper.boxIfOpen<ListItem>(ListService.boxName)?.listenable(),
      ]),
      builder: (context, _) {
        final saved = ListService.instance.isInList(content.id);
        final icon = saved ? AppIcons.check : AppIcons.add;
        final tip = saved ? 'Remove from My List' : 'Add to My List';
        if (!iconOnly) {
          return GlassButton(
            icon: icon,
            label: 'My List',
            expand: expand,
            onPressed: () => _toggle(context, saved),
          );
        }
        return IconButton.filled(
          tooltip: tip,
          onPressed: () => _toggle(context, saved),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(48),
            backgroundColor: const Color(0x2EFFFFFF),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
          icon: Icon(icon, size: 20),
        );
      },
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: Motion.of(context, Motion.medium),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: i == current ? 1 : 0.3),
            ),
          ),
      ],
    );
  }
}
