// MovieDex - Liquid glass
//
// Glass is reserved for floating surfaces (navigation, sheets, floating
// buttons, player controls). Content such as posters, cards and settings
// groups stays solid, which keeps text readable and limits live blurs.
//
// Part of MovieDex - MIT Licensed

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:moviedex/widgets/motion.dart';

/// How much glass effect to draw. [solid] does no live blur at all and is
/// the right choice for slow devices.
enum GlassStrength {
  full('full', 'Full'),
  soft('soft', 'Soft'),
  solid('solid', 'Solid');

  final String value;
  final String label;
  const GlassStrength(this.value, this.label);

  static GlassStrength fromValue(Object? value) => GlassStrength.values
      .firstWhere((s) => s.value == value, orElse: () => GlassStrength.full);
}

/// Carries glass settings through the theme so every surface updates live.
@immutable
class GlassTheme extends ThemeExtension<GlassTheme> {
  final GlassStrength strength;
  final bool amoled;
  const GlassTheme({this.strength = GlassStrength.full, this.amoled = false});

  static GlassTheme of(BuildContext context) =>
      Theme.of(context).extension<GlassTheme>() ?? const GlassTheme();

  @override
  GlassTheme copyWith({GlassStrength? strength, bool? amoled}) => GlassTheme(
      strength: strength ?? this.strength, amoled: amoled ?? this.amoled);

  @override
  GlassTheme lerp(GlassTheme? other, double t) =>
      t < 0.5 ? this : (other ?? this);

  @override
  bool operator ==(Object other) =>
      other is GlassTheme &&
      other.strength == strength &&
      other.amoled == amoled;

  @override
  int get hashCode => Object.hash(strength, amoled);
}

/// A floating pane of glass: blurred and saturated backdrop, a tinted body,
/// and a light rim that is brightest at the top-left.
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Extra colour mixed into the body (e.g. the accent for active states).
  final Color? tint;
  final bool shadow;

  const Glass({
    super.key,
    required this.child,
    this.radius = 28,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.shadow = true,
  });

  static ui.ImageFilter _filter(GlassStrength strength) {
    if (strength == GlassStrength.soft) {
      return ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9);
    }
    // Saturation boost (1.6) so colours glow through instead of greying out.
    const s = 1.6, r = 0.2126, g = 0.7152, b = 0.0722;
    return ui.ImageFilter.compose(
      outer: const ColorFilter.matrix(<double>[
        r + (1 - r) * s, g - g * s, b - b * s, 0, 0, //
        r - r * s, g + (1 - g) * s, b - b * s, 0, 0, //
        r - r * s, g - g * s, b + (1 - b) * s, 0, 0, //
        0, 0, 0, 1, 0,
      ]),
      inner: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strength = GlassTheme.of(context).strength;
    final borderRadius = BorderRadius.circular(radius);
    final body = CustomPaint(
      painter: _GlassPainter(radius: radius, strength: strength, tint: tint),
      foregroundPainter: _RimPainter(radius: radius),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: strength == GlassStrength.solid
            ? body
            : BackdropFilter.grouped(filter: _filter(strength), child: body),
      ),
    );
  }
}

class _GlassPainter extends CustomPainter {
  final double radius;
  final GlassStrength strength;
  final Color? tint;
  const _GlassPainter(
      {required this.radius, required this.strength, required this.tint});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // A dark base guarantees contrast for white text over bright artwork.
    final base = switch (strength) {
      GlassStrength.full => const Color(0x99131316),
      GlassStrength.soft => const Color(0xD91C1C20),
      GlassStrength.solid => const Color(0xFF232327),
    };
    canvas.drawRect(rect, Paint()..color = base);
    if (tint != null) canvas.drawRect(rect, Paint()..color = tint!);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x1FFFFFFF), Color(0x0AFFFFFF)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassPainter old) =>
      old.radius != radius || old.strength != strength || old.tint != tint;
}

class _RimPainter extends CustomPainter {
  final double radius;
  const _RimPainter({required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.6);
    final r = Radius.circular((radius - 0.6).clamp(0, size.shortestSide / 2));
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, r),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x4DFFFFFF),
            Color(0x14FFFFFF),
            Color(0x1FFFFFFF),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.radius != radius;
}

/// Springy press feedback shared by every custom button.
class Pressable extends StatefulWidget {
  final Widget child;
  const Pressable({super.key, required this.child});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (mounted && _down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: Motion.of(context, Duration(milliseconds: _down ? 90 : 180)),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Round floating glass icon button (48dp target).
class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double? iconSize;
  final bool active;

  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 48,
    this.iconSize,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Pressable(
      child: Glass(
        radius: size / 2,
        tint: active ? accent.withValues(alpha: 0.45) : null,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          iconSize: iconSize ?? size * 0.44,
          constraints: BoxConstraints.tightFor(width: size, height: size),
          padding: EdgeInsets.zero,
          color: Colors.white,
          icon: Icon(icon),
        ),
      ),
    );
  }
}

/// Flat action button. [primary] is the page's one main action (white, so it
/// stands out on any artwork); the others are a translucent grey.
class GlassButton extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final bool expand;

  /// Square button; [label] becomes the tooltip.
  final bool iconOnly;

  const GlassButton({
    super.key,
    this.icon,
    this.leading,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.expand = false,
  }) : iconOnly = false;

  const GlassButton.icon({
    super.key,
    this.icon,
    this.leading,
    required this.label,
    required this.onPressed,
  })  : primary = false,
        expand = false,
        iconOnly = true;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = (primary ? const Color(0xFF111113) : Colors.white)
        .withValues(alpha: enabled ? 1 : 0.6);
    final content = InkWell(
      onTap: onPressed,
      child: iconOnly
          ? SizedBox.square(
              dimension: 48,
              child:
                  Center(child: leading ?? Icon(icon, size: 20, color: color)),
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Row(
                  mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (leading != null)
                      leading!
                    else if (icon != null)
                      Icon(icon, size: 20, color: color),
                    if (leading != null || icon != null)
                      const SizedBox(width: 10),
                    Flexible(
                      // Shrinks slightly rather than cutting the label.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: color,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
    final button = Semantics(
      button: true,
      enabled: enabled,
      child: Pressable(
        child: Material(
          color: primary
              ? Colors.white.withValues(alpha: enabled ? 1 : 0.5)
              : const Color(0x2EFFFFFF),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: content,
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: button) : button;
  }
}

/// A selection highlight that stretches like liquid between slots: the
/// leading edge moves first and the trailing edge catches up.
class LiquidPill extends StatefulWidget {
  final int index;
  final int count;
  final Axis axis;
  final Color? color;

  const LiquidPill({
    super.key,
    required this.index,
    required this.count,
    this.axis = Axis.horizontal,
    this.color,
  });

  @override
  State<LiquidPill> createState() => _LiquidPillState();
}

class _LiquidPillState extends State<LiquidPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    value: 1,
  );
  late double _fromStart = widget.index.toDouble();
  late double _fromEnd = widget.index + 1.0;
  bool _forward = true;

  (double, double) get _edges {
    final t = _controller.value;
    final lead = Motion.spring.transform((t / 0.7).clamp(0.0, 1.0));
    final trail =
        Curves.easeOutCubic.transform(((t - 0.12) / 0.88).clamp(0.0, 1.0));
    final target = widget.index.toDouble();
    final start = ui.lerpDouble(_fromStart, target, _forward ? trail : lead)!;
    final end = ui.lerpDouble(_fromEnd, target + 1, _forward ? lead : trail)!;
    return (start, end);
  }

  @override
  void didUpdateWidget(LiquidPill old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    // Continue from wherever the pill is right now (interruptible).
    final t = _controller.value;
    if (t >= 1) {
      _fromStart = old.index.toDouble();
      _fromEnd = old.index + 1.0;
    } else {
      final lead = Motion.spring.transform((t / 0.7).clamp(0.0, 1.0));
      final trail =
          Curves.easeOutCubic.transform(((t - 0.12) / 0.88).clamp(0.0, 1.0));
      _fromStart = ui.lerpDouble(
          _fromStart, old.index.toDouble(), _forward ? trail : lead)!;
      _fromEnd =
          ui.lerpDouble(_fromEnd, old.index + 1.0, _forward ? lead : trail)!;
    }
    _forward = widget.index > old.index;
    if (Motion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PillPainter(
          animation: _controller,
          edges: () => _edges,
          count: widget.count,
          axis: widget.axis,
          color: widget.color ?? Colors.white.withValues(alpha: 0.14),
        ),
      ),
    );
  }
}

class _PillPainter extends CustomPainter {
  final (double, double) Function() edges;
  final int count;
  final Axis axis;
  final Color color;

  _PillPainter({
    required Animation<double> animation,
    required this.edges,
    required this.count,
    required this.axis,
    required this.color,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    if (count == 0 || size.isEmpty) return;
    final (start, end) = edges();
    final horizontal = axis == Axis.horizontal;
    final extent = (horizontal ? size.width : size.height) / count;
    final limit = horizontal ? size.width : size.height;
    final a = (start * extent).clamp(0.0, limit);
    final b = (end * extent).clamp(a, limit);
    final rect = horizontal
        ? Rect.fromLTRB(a, 0, b, size.height)
        : Rect.fromLTRB(0, a, size.width, b);
    final rrect =
        RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2));
    canvas.drawRRect(rrect, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PillPainter old) =>
      old.count != count || old.axis != axis || old.color != color;
}

/// Glass segmented control with the liquid highlight.
class GlassSegments extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  const GlassSegments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: labels.length * 128.0 + 8),
      child: Glass(
        radius: 26,
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          height: 44,
          child: Stack(
            fit: StackFit.expand,
            children: [
              LiquidPill(index: index, count: labels.length),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == index,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => onChanged(i),
                          child: Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  labels[i],
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: Colors.white.withValues(
                                        alpha: i == index ? 1 : 0.78),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating glass bottom sheet. Centred and width-limited on large screens.
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  String? title,
  Widget? trailing,
  required Widget Function(BuildContext context) builder,
  double maxHeightFactor = 0.8,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          12, 0, 12, 12 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: Glass(
        radius: 24,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * maxHeightFactor),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 38,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 12, 14, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(title,
                              style: Theme.of(ctx).textTheme.titleLarge),
                        ),
                        if (trailing != null) trailing,
                      ],
                    ),
                  )
                else
                  const SizedBox(height: 8),
                Flexible(child: builder(ctx)),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
