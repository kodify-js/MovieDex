import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Screen size classes (Material 3 window size classes).
enum ScreenSize { compact, medium, expanded, large }

/// Responsive helpers shared by all pages.
///
///  * compact  : < 600dp   (phones)
///  * medium   : 600-839dp (small tablets, foldables, phones in landscape)
///  * expanded : 840-1199dp (tablets, small laptops)
///  * large    : >= 1200dp (desktop)
///
/// Independently of the width class, a window shorter than [shortHeightMax]
/// (typically a phone in landscape) is considered "short": hero sections and
/// headers shrink so content stays reachable.
class Responsive {
  Responsive._();

  static const double compactMax = 600;
  static const double mediumMax = 840;
  static const double expandedMax = 1200;

  /// Heights below this are treated as "short" (landscape phones).
  static const double shortHeightMax = 500;

  /// Max width for reading-width content (settings, dialogs...).
  static const double maxContentWidth = 1100;

  /// Max width for browse pages (rows, grids, info page) on huge windows.
  static const double maxPageWidth = 1600;

  static ScreenSize sizeOf(BuildContext context) =>
      sizeForWidth(MediaQuery.sizeOf(context).width);

  static ScreenSize sizeForWidth(double width) {
    if (width < compactMax) return ScreenSize.compact;
    if (width < mediumMax) return ScreenSize.medium;
    if (width < expandedMax) return ScreenSize.expanded;
    return ScreenSize.large;
  }

  static bool isCompact(BuildContext context) =>
      sizeOf(context) == ScreenSize.compact;

  static bool isTabletOrLarger(BuildContext context) =>
      sizeOf(context) != ScreenSize.compact;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= mediumMax;

  /// True when the window is short (phones in landscape, small desktop
  /// windows).
  static bool isShortHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height < shortHeightMax;

  /// True for phones held sideways: short and wider than tall.
  static bool isLandscapePhone(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.height < shortHeightMax && size.width > size.height;
  }

  /// Whether the platform usually has a mouse/trackpad (desktop or web).
  /// Used to show hover affordances such as scroll arrows.
  static bool get hasPointer =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows;

  /// Rail navigation from medium size up (also landscape phones).
  static bool useNavigationRail(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= compactMax;

  /// Picks a value for the current size class.
  static T value<T>(
    BuildContext context, {
    required T compact,
    T? medium,
    T? expanded,
    T? large,
  }) =>
      valueForWidth(
        MediaQuery.sizeOf(context).width,
        compact: compact,
        medium: medium,
        expanded: expanded,
        large: large,
      );

  /// Like [value] but for an arbitrary width (e.g. from a LayoutBuilder).
  static T valueForWidth<T>(
    double width, {
    required T compact,
    T? medium,
    T? expanded,
    T? large,
  }) {
    switch (sizeForWidth(width)) {
      case ScreenSize.compact:
        return compact;
      case ScreenSize.medium:
        return medium ?? compact;
      case ScreenSize.expanded:
        return expanded ?? medium ?? compact;
      case ScreenSize.large:
        return large ?? expanded ?? medium ?? compact;
    }
  }

  /// Horizontal page padding.
  static double pagePadding(BuildContext context) =>
      value(context, compact: 16.0, medium: 24.0, expanded: 32.0, large: 48.0);

  /// Number of grid columns for poster grids given a target tile width.
  static int gridColumns(BuildContext context,
          {double minTileWidth = 130, int min = 2, int max = 10}) =>
      gridColumnsForWidth(MediaQuery.sizeOf(context).width,
          minTileWidth: minTileWidth, min: min, max: max);

  static int gridColumnsForWidth(double width,
          {double minTileWidth = 130, int min = 2, int max = 10}) =>
      (width / minTileWidth).floor().clamp(min, max);

  /// Poster width used in horizontal rows. On phones it scales with the
  /// screen so ~3 posters are visible (100dp on a 320dp phone).
  static double posterWidth(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return value(
      context,
      compact: (width / 3.4).clamp(100.0, 140.0),
      medium: 140.0,
      expanded: 160.0,
      large: 180.0,
    );
  }

  /// Poster height for [posterWidth] (2:3 poster ratio).
  static double posterHeight(BuildContext context) =>
      posterWidth(context) * 1.5;

  /// Max tile width for poster grids (search results, my list, history).
  static double gridMaxExtent(BuildContext context) => value(context,
      compact: 150.0, medium: 170.0, expanded: 190.0, large: 210.0);

  /// Grid delegate for poster grids. The column count follows the available
  /// width (works inside rails, split views...).
  static SliverGridDelegate posterGridDelegate(
    BuildContext context, {
    double childAspectRatio = 2 / 3,
    double? maxCrossAxisExtent,
  }) {
    final spacing = value(context, compact: 12.0, medium: 16.0, large: 20.0);
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: maxCrossAxisExtent ?? gridMaxExtent(context),
      childAspectRatio: childAspectRatio,
      mainAxisSpacing: spacing,
      crossAxisSpacing: spacing,
    );
  }

  /// Height of the home carousel / hero banners. Aspect-ratio based per size
  /// class, clamped so it never takes the whole screen on short windows and
  /// never becomes a thin strip on very wide ones.
  static double heroHeight(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final aspect =
        value(context, compact: 0.85, medium: 1.45, expanded: 1.75, large: 2.1);
    final maxHeight = size.height < shortHeightMax
        ? size.height * 0.8
        : (size.height * 0.7).clamp(260.0, 760.0);
    final minHeight = size.height < shortHeightMax ? 220.0 : 320.0;
    return (size.width / aspect)
        .clamp(minHeight.clamp(0.0, maxHeight), maxHeight);
  }

  /// Font size for section titles ("Trending", genre rows...).
  static double sectionTitleSize(BuildContext context) =>
      value(context, compact: 17.0, medium: 18.0, expanded: 19.0, large: 20.0);
}

/// Centers [child] and limits its width on large screens.
class MaxWidthBox extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final AlignmentGeometry alignment;
  const MaxWidthBox({
    super.key,
    required this.child,
    this.maxWidth = Responsive.maxContentWidth,
    this.alignment = Alignment.topCenter,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Sliver version of [MaxWidthBox]: centers a sliver and pads it so its
/// content never gets wider than [maxWidth], plus [Responsive.pagePadding]
/// on each side (unless [padHorizontally] is false).
class SliverMaxWidth extends StatelessWidget {
  final Widget sliver;
  final double maxWidth;
  final bool padHorizontally;
  final double top;
  final double bottom;

  const SliverMaxWidth({
    super.key,
    required this.sliver,
    this.maxWidth = Responsive.maxPageWidth,
    this.padHorizontally = true,
    this.top = 0,
    this.bottom = 0,
  });

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final pad = padHorizontally ? Responsive.pagePadding(context) : 0.0;
        final available = constraints.crossAxisExtent;
        final extra = ((available - maxWidth) / 2).clamp(0.0, double.infinity);
        return SliverPadding(
          padding: EdgeInsets.fromLTRB(pad + extra, top, pad + extra, bottom),
          sliver: sliver,
        );
      },
    );
  }
}

/// Scroll behavior that also lets mouse and trackpad drag horizontal lists
/// (desktop / web).
class DragScrollBehavior extends MaterialScrollBehavior {
  const DragScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      };
}
