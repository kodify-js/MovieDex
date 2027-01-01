import 'package:flutter/material.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/brand.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// One destination of the main navigation.
class NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badge;
  const NavItem(this.icon, this.selectedIcon, this.label, {this.badge = 0});
}

enum NavStyle { bar, rail, sidebar }

/// Floating glass navigation: bottom bar on phones, rail from 600dp,
/// labelled sidebar from 1200dp.
class ResponsiveNavigation extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<NavItem> items;
  final NavStyle style;

  const ResponsiveNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
    required this.style,
  });

  static const double barHeight = 62;
  static const double margin = 14;

  static NavStyle styleFor(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < Responsive.compactMax) return NavStyle.bar;
    return width < Responsive.expandedMax ? NavStyle.rail : NavStyle.sidebar;
  }

  static double widthOf(NavStyle style) => switch (style) {
        NavStyle.bar => 0,
        NavStyle.rail => 84,
        NavStyle.sidebar => 216,
      };

  @override
  Widget build(BuildContext context) {
    final short = Responsive.isShortHeight(context);
    if (style == NavStyle.bar) {
      return SizedBox(
        height: barHeight,
        child: Glass(
          radius: barHeight / 2,
          padding: const EdgeInsets.all(6),
          child: _items(Axis.horizontal, null),
        ),
      );
    }

    final sidebar = style == NavStyle.sidebar;
    final extent = short ? 52.0 : (sidebar ? 54.0 : 66.0);
    return SizedBox(
      width: widthOf(style),
      child: Glass(
        radius: 22,
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
              horizontal: sidebar ? 12 : 8, vertical: short ? 8 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!short)
                Padding(
                  padding: EdgeInsets.fromLTRB(sidebar ? 10 : 0, 4, 0, 20),
                  child: _Brand(extended: sidebar),
                ),
              SizedBox(
                height: extent * items.length,
                child: _items(Axis.vertical, extent),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _items(Axis axis, double? extent) {
    final children = [
      for (var i = 0; i < items.length; i++)
        Expanded(
          child: _NavButton(
            item: items[i],
            selected: i == currentIndex,
            inline: style == NavStyle.sidebar,
            onTap: () => onTap(i),
          ),
        ),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        LiquidPill(index: currentIndex, count: items.length, axis: axis),
        Flex(
          direction: axis,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ],
    );
  }
}

class _Brand extends StatelessWidget {
  final bool extended;
  const _Brand({required this.extended});

  @override
  Widget build(BuildContext context) {
    const logo = BrandMark(size: 28);
    if (!extended) return const Center(child: logo);
    return Row(
      children: [
        logo,
        const SizedBox(width: 10),
        const Flexible(
          child: Text(
            'MovieDex',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _NavButton extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final bool inline;
  final VoidCallback onTap;

  const _NavButton({
    required this.item,
    required this.selected,
    required this.inline,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = Colors.white.withValues(alpha: selected ? 1 : 0.76);
    final icon = Badge(
      isLabelVisible: item.badge > 0,
      label: Text('${item.badge}'),
      child: AnimatedScale(
        scale: 1,
        duration: Motion.of(context, const Duration(milliseconds: 450)),
        curve: Motion.spring,
        child: AnimatedSwitcher(
          duration: Motion.of(context, Motion.medium),
          child: Icon(
            selected ? item.selectedIcon : item.icon,
            key: ValueKey(selected),
            size: 23,
            color: color,
          ),
        ),
      ),
    );
    final label = Text(
      item.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color,
        fontSize: inline ? 15 : 11,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: inline
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  icon,
                  const SizedBox(width: 14),
                  Expanded(child: label),
                ]),
              )
            : Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [icon, const SizedBox(height: 3), label],
                  ),
                ),
              ),
      ),
    );
  }
}
