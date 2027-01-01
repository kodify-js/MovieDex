import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

class ThemeProvider extends ChangeNotifier {
  /// Coral accent used until the user picks their own.
  static const Color defaultAccent = Color(0xFFFF6A4D);

  Box? _settingsBox;
  bool _amoledMode = false;
  Color _accentColor = defaultAccent;
  String _fontFamily = 'Inter';

  ThemeProvider() {
    _initSettings();
  }

  bool get amoledMode => _amoledMode;
  Color get accentColor => _accentColor;
  String get fontFamily => _fontFamily;

  /// Named colors that older versions (or manual edits) may have stored
  /// instead of an ARGB int.
  static final Map<String, Color> _namedColors = {
    'blue': Colors.blue,
    'red': Colors.red,
    'green': Colors.green,
    'purple': Colors.purple,
    'deeppurple': Colors.deepPurple,
    'orange': Colors.orange,
    'deeporange': Colors.deepOrange,
    'pink': Colors.pink,
    'teal': Colors.teal,
    'cyan': Colors.cyan,
    'amber': Colors.amber,
    'yellow': Colors.yellow,
    'indigo': Colors.indigo,
    'lightblue': Colors.lightBlue,
    'lime': Colors.lime,
  };

  /// Parses whatever is stored under `accentColor`; falls back to the
  /// default accent.
  static Color _parseColor(dynamic raw) {
    if (raw is int) return Color(raw);
    if (raw is Color) return raw;
    if (raw is String) {
      final s = raw.trim().toLowerCase();
      final named = _namedColors[s.replaceAll(RegExp(r'[\s_-]'), '')];
      if (named != null) return named;
      final hex = s.replaceFirst(RegExp(r'^(#|0x)'), '');
      if (RegExp(r'^[0-9a-f]{6}$').hasMatch(hex)) {
        return Color(0xFF000000 | int.parse(hex, radix: 16));
      }
      if (RegExp(r'^[0-9a-f]{8}$').hasMatch(hex)) {
        return Color(int.parse(hex, radix: 16));
      }
      final decimal = int.tryParse(s);
      if (decimal != null) return Color(decimal);
    }
    return defaultAccent;
  }

  Future<void> _initSettings() async {
    try {
      final box = await Hive.openBox('settings');
      _settingsBox = box;
      final amoled = box.get('amoledMode', defaultValue: false);
      _amoledMode = amoled is bool ? amoled : false;
      _accentColor = _parseColor(box.get('accentColor'));
      final font = box.get('fontFamily', defaultValue: 'Inter');
      _fontFamily = font is String && font.isNotEmpty ? font : 'Inter';
    } catch (e) {
      debugPrint('ThemeProvider: failed to load settings: $e');
      _accentColor = defaultAccent;
    }
    notifyListeners();
  }

  ThemeData getTheme(BuildContext context,
      {GlassStrength glass = GlassStrength.full}) {
    // Neutral near-black; pure black for OLED screens.
    final surface = _amoledMode ? Colors.black : const Color(0xFF0D0D0F);
    final container =
        _amoledMode ? const Color(0xFF101010) : const Color(0xFF18181B);
    // Dark or light label, whichever is easier to read on the accent.
    final onAccent = _accentColor.computeLuminance() > 0.3
        ? const Color(0xFF1A0D0A)
        : Colors.white;
    final scheme = ColorScheme.fromSeed(
      seedColor: _accentColor,
      brightness: Brightness.dark,
    ).copyWith(
      primary: _accentColor,
      onPrimary: onAccent,
      surface: surface,
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFABABB3),
      surfaceContainerLowest: surface,
      surfaceContainerLow: container,
      surfaceContainer: container,
      surfaceContainerHigh: const Color(0xFF212125),
      surfaceContainerHighest: const Color(0xFF2B2B30),
      outlineVariant: const Color(0xFF45454C),
      surfaceTint: Colors.transparent,
    );

    TextStyle text(double size, FontWeight weight,
            {Color color = Colors.white, double spacing = 0}) =>
        TextStyle(
          fontFamily: _fontFamily,
          color: color,
          fontSize: size,
          fontWeight: weight,
          letterSpacing: spacing,
        );
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    const buttonPadding = EdgeInsets.symmetric(horizontal: 22, vertical: 14);
    final buttonText = text(15, FontWeight.w600);
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: surface,
      fontFamily: _fontFamily,
      extensions: [GlassTheme(strength: glass, amoled: _amoledMode)],
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android:
              _MotionAwareTransitionsBuilder(_FadeForwardsTransitions()),
          TargetPlatform.fuchsia:
              _MotionAwareTransitionsBuilder(_FadeForwardsTransitions()),
          TargetPlatform.linux:
              _MotionAwareTransitionsBuilder(_FadeForwardsTransitions()),
          TargetPlatform.windows:
              _MotionAwareTransitionsBuilder(_FadeForwardsTransitions()),
          TargetPlatform.iOS:
              _MotionAwareTransitionsBuilder(CupertinoPageTransitionsBuilder()),
          TargetPlatform.macOS:
              _MotionAwareTransitionsBuilder(CupertinoPageTransitionsBuilder()),
        },
      ),
      textTheme: TextTheme(
        headlineMedium: text(28, FontWeight.w700, spacing: -0.5),
        titleLarge: text(21, FontWeight.w700, spacing: -0.3),
        titleMedium: text(17, FontWeight.w600),
        titleSmall: text(14, FontWeight.w600),
        bodyLarge: text(16, FontWeight.w400),
        bodyMedium: text(14, FontWeight.w400, color: const Color(0xFFE0E0E4)),
        bodySmall: text(13, FontWeight.w400, color: const Color(0xFFABABB3)),
        labelLarge: text(15, FontWeight.w600),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            shape: shape, padding: buttonPadding, textStyle: buttonText),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: shape,
          elevation: 0,
          padding: buttonPadding,
          textStyle: buttonText,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape,
          padding: buttonPadding,
          textStyle: buttonText,
          foregroundColor: Colors.white,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: shape, textStyle: buttonText),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStatePropertyAll(
              BorderSide(color: Colors.white.withValues(alpha: 0.16))),
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? scheme.primary
                  : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? scheme.onPrimary
                  : Colors.white),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.outlineVariant),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
        thumbColor: Colors.white,
        overlayColor: Colors.white.withValues(alpha: 0.12),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.black.withValues(alpha: 0.3),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        labelStyle: const TextStyle(color: Colors.white70),
        hintStyle: const TextStyle(color: Colors.white60),
        prefixIconColor: Colors.white70,
        suffixIconColor: Colors.white70,
        border: field(Colors.white.withValues(alpha: 0.2)),
        enabledBorder: field(Colors.white.withValues(alpha: 0.2)),
        focusedBorder: field(scheme.primary, 1.8),
        errorBorder: field(scheme.error),
        focusedErrorBorder: field(scheme.error, 1.8),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text(21, FontWeight.w700, spacing: -0.3),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        elevation: 0,
        titleTextStyle: text(21, FontWeight.w700, spacing: -0.3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        dragHandleColor: Colors.white38,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerHighest,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.surfaceContainerHighest,
        contentTextStyle: text(15, FontWeight.w500),
        actionTextColor: scheme.primary,
        width: null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        textStyle: text(13, FontWeight.w500),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      cardColor: scheme.surfaceContainer,
      listTileTheme: const ListTileThemeData(
        textColor: Colors.white,
        iconColor: Colors.white,
      ),
      dividerTheme:
          DividerThemeData(color: Colors.white.withValues(alpha: 0.08)),
    );
  }

  void setAmoledMode(bool value) {
    _amoledMode = value;
    _settingsBox?.put('amoledMode', value);
    notifyListeners();
  }

  void setAccentColor(Color color) {
    _accentColor = color;
    _settingsBox?.put('accentColor', color.toARGB32());
    notifyListeners();
  }

  void setFontFamily(String fontFamily) {
    _fontFamily = fontFamily;
    _settingsBox?.put('fontFamily', fontFamily);
    notifyListeners();
  }
}

/// Android "fade forwards" transition, shortened to 350ms.
class _FadeForwardsTransitions extends FadeForwardsPageTransitionsBuilder {
  const _FadeForwardsTransitions();

  @override
  Duration get transitionDuration => Motion.long;
}

/// Delegates to [inner] unless animations are disabled (reduce motion), in
/// which case pages appear without any transition.
class _MotionAwareTransitionsBuilder extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;
  const _MotionAwareTransitionsBuilder(this.inner);

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final delegated = inner.delegatedTransition;
    if (delegated == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) {
      if (Motion.reduced(context)) return child;
      return delegated(
          context, animation, secondaryAnimation, allowSnapshotting, child);
    };
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Motion.reduced(context)) return child;
    return inner.buildTransitions(
        route, context, animation, secondaryAnimation, child);
  }
}
