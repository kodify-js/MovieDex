import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';

/// Bottom navigation bar on phones, navigation rail from 600dp up (extended
/// with labels from 1200dp). Both use Material 3's animated pill indicator.
class ResponsiveNavigation extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;
  final List<NavigationDestination> items;

  const ResponsiveNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    if (Responsive.useNavigationRail(context)) return _buildRail(context);
    return _buildBar(context);
  }

  Widget _buildRail(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final extended = width >= Responsive.expandedMax;
    final short = Responsive.isShortHeight(context);

    final rail = NavigationRail(
      extended: extended,
      backgroundColor: Colors.transparent,
      selectedIndex: currentIndex,
      onDestinationSelected: onTap,
      labelType: extended
          ? NavigationRailLabelType.none
          : (short
              ? NavigationRailLabelType.selected
              : NavigationRailLabelType.all),
      groupAlignment: short ? -1.0 : -0.85,
      minWidth: 72,
      minExtendedWidth: 220,
      leading: extended
          ? Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
              child: Text(
                'MovieDex',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            )
          : null,
      destinations: items
          .map(
            (item) => NavigationRailDestination(
              padding: EdgeInsets.symmetric(vertical: short ? 2 : 6),
              icon: item.icon,
              selectedIcon: item.selectedIcon ?? item.icon,
              label: Text(item.label),
            ),
          )
          .toList(),
    );

    // Scrollable so a rail never overflows in short (landscape) windows.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.navigationRailTheme.backgroundColor ??
            theme.colorScheme.surface,
        border: Border(
          right: BorderSide(
            color: Colors.white.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(child: rail),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBar(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.8),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: NavigationBar(
            selectedIndex: currentIndex,
            onDestinationSelected: onTap,
            backgroundColor: Colors.transparent,
            elevation: 0,
            height: Responsive.isShortHeight(context) ? 64 : 72,
            animationDuration: Motion.of(context, Motion.long),
            destinations: items,
          ),
        ),
      ),
    );
  }
}
