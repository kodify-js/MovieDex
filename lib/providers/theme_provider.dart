import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/widgets/motion.dart';

class ThemeProvider extends ChangeNotifier {
  Box? _settingsBox;
  bool _amoledMode = false;
  Color _accentColor = Colors.blue;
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

  /// Parses whatever is stored under `accentColor`; falls back to blue.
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
    return Colors.blue;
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
      _accentColor = Colors.blue;
    }
    notifyListeners();
  }

  ThemeData getTheme(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _accentColor,
      brightness: Brightness.dark,
      primary: _accentColor,
      surface: _amoledMode ? Colors.black : null,
      // ignore: deprecated_member_use
      background: _amoledMode ? Colors.black : const Color(0xFF0A0A0A),
      // ignore: deprecated_member_use
      onBackground: Colors.white,
      // ignore: deprecated_member_use
      surfaceVariant:
          _amoledMode ? Colors.black : Colors.black.withValues(alpha: 0.3),
    );

    final navLabel = WidgetStateProperty.resolveWith<TextStyle>((states) {
      final selected = states.contains(WidgetState.selected);
      return TextStyle(
        fontFamily: _fontFamily,
        color: selected
            ? colorScheme.primary
            : Colors.white.withValues(alpha: 0.7),
        fontSize: 13,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      );
    });
    final navIcon = WidgetStateProperty.resolveWith<IconThemeData>((states) {
      final selected = states.contains(WidgetState.selected);
      return IconThemeData(
        color: selected
            ? colorScheme.primary
            : Colors.white.withValues(alpha: 0.7),
        size: 24,
      );
    });

    return ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      scaffoldBackgroundColor: colorScheme.surface,
      fontFamily: _fontFamily,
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
      cardTheme: CardThemeData(
        color: colorScheme.surfaceContainerHighest,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: colorScheme.onSurface.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
      ),
      textTheme: TextTheme(
        bodyLarge: TextStyle(color: Colors.white, fontFamily: _fontFamily),
        bodyMedium: TextStyle(color: Colors.white70, fontFamily: _fontFamily),
        titleLarge: TextStyle(color: Colors.white, fontFamily: _fontFamily),
      ).apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
        fontFamily: _fontFamily,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: _amoledMode ? Colors.black : null,
        selectedItemColor: _accentColor,
        unselectedItemColor: Colors.white60,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        indicatorColor: colorScheme.primary.withValues(alpha: 0.2),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        labelTextStyle: navLabel,
        iconTheme: navIcon,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: _amoledMode
            ? Colors.black
            : colorScheme.surface.withValues(alpha: 0.8),
        useIndicator: true,
        indicatorColor: colorScheme.primary.withValues(alpha: 0.2),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        selectedIconTheme: IconThemeData(color: colorScheme.primary, size: 24),
        unselectedIconTheme:
            IconThemeData(color: Colors.white.withValues(alpha: 0.7), size: 24),
        selectedLabelTextStyle: TextStyle(
          fontFamily: _fontFamily,
          color: colorScheme.primary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: _fontFamily,
          color: Colors.white.withValues(alpha: 0.7),
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: _amoledMode ? Colors.black : null,
        foregroundColor: Colors.white,
        scrolledUnderElevation: 2,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: _amoledMode ? Colors.black : null,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: _amoledMode ? Colors.black : const Color(0xFF1E1E1E),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 500),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
      ),
      cardColor: const Color(0xFF1E1E1E),
      listTileTheme: const ListTileThemeData(
        textColor: Colors.white,
        iconColor: Colors.white,
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.onSurface.withValues(alpha: 0.1),
      ),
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
