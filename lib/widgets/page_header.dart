import 'package:flutter/material.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// Large page title with an optional back button and trailing actions.
class PageHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;

  /// Shows a back button when the route can be popped.
  final bool back;
  final bool padded;

  const PageHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.back = false,
    this.padded = true,
  });

  @override
  Widget build(BuildContext context) {
    final pad = padded ? Responsive.pagePadding(context) : 0.0;
    final short = Responsive.isShortHeight(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, short ? 8 : 16, pad, short ? 8 : 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              if (back && Navigator.of(context).canPop()) ...[
                GlassIconButton(
                  icon: AppIcons.back,
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: short
                        ? 24
                        : Responsive.value(context,
                            compact: 26.0, medium: 28.0, large: 32.0),
                    height: 1.1,
                    letterSpacing: -0.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final action in actions) ...[
                const SizedBox(width: 10),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared empty / error / offline message.
class StatusView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  const StatusView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: FadeInUp(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: compact ? 30 : 40, color: Colors.white54),
                SizedBox(height: compact ? 10 : 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 16 : 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 15, height: 1.4),
                  ),
                ],
                if (action != null) ...[
                  const SizedBox(height: 22),
                  action!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
