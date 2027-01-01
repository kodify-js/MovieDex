import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moviedex/services/media_platform.dart';
import 'package:moviedex/utils/orientation.dart';

enum _Phase {
  /// Fading to black; the player is not shown yet.
  entering,

  /// The player is on screen.
  open,

  /// Popped: fading to black, then turning the phone back.
  leaving,

  /// Fading from black to the page below.
  revealing,
}

/// Opens a full-screen player.
///
/// The phone turns only while the screen is black, both on the way in and on
/// the way out. The page below is laid out again, in its own orientation,
/// before it is revealed, so neither the turn nor that work is visible.
class PlayerRoute<T> extends PageRoute<T> {
  PlayerRoute({required this.builder, this.landscape = true});

  final WidgetBuilder builder;

  /// Turns phones sideways. When false the player picks an orientation itself.
  final bool landscape;

  /// How long to wait for the phone to turn. Some never do, such as tablets
  /// that ignore the request.
  static const _turnTimeout = Duration(milliseconds: 700);

  /// Lets the system's own rotation animation end.
  static const _settle = Duration(milliseconds: 80);

  /// Player routes alive; two while one player replaces another.
  static int _alive = 0;

  /// A player has changed the system UI and it has not been restored.
  static bool _uiEntered = false;

  /// Whether the app was upright before the first player opened.
  static bool _appPortrait = true;

  late final AnimationController _cover;
  _Phase _phase = _Phase.entering;
  bool _disposed = false;

  /// False once the player showing [context] has been closed, although it
  /// stays mounted until the transition ends.
  static bool isOpen(BuildContext context) =>
      context.mounted && (ModalRoute.of(context)?.isActive ?? true);

  static bool get _portrait {
    final size =
        WidgetsBinding.instance.platformDispatcher.implicitView?.physicalSize;
    return size == null || size.height >= size.width;
  }

  @override
  bool get opaque => true;
  @override
  bool get maintainState => true;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  /// The page below stays still: it is hidden while the phone turns.
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  void install() {
    if (_alive++ == 0) {
      _appPortrait = _portrait;
      _uiEntered = false;
    }
    _cover = AnimationController(
      vsync: navigator!,
      duration: const Duration(milliseconds: 140),
      reverseDuration: const Duration(milliseconds: 220),
      value: 1,
    );
    super.install();
    // Not [animation], which a HeroController makes report completion for the
    // first frame.
    controller!.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status.isCompleted && _phase == _Phase.entering) unawaited(_enter());
  }

  Future<void> _enter() async {
    _uiEntered = true;
    _setPhase(_Phase.open);
    unawaited(MediaPlatform.setInstantTurn(true));
    unawaited(enterPlayerUi(landscape: landscape));
    if (landscape && locksPlayerOrientation) await _turned(portrait: false);
    if (_disposed || _phase != _Phase.open) return;
    unawaited(_cover.reverse());
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    final transition = controller!;
    if (_uiEntered && !transition.isDismissed) {
      // Hold the transition, and keep the page below from being laid out
      // sideways, until the phone is upright again.
      transition.stop();
      overlayEntries.first.opaque = true;
      _phase = _Phase.leaving;
      unawaited(_leave());
    } else {
      _phase = _Phase.revealing;
    }
    return popped;
  }

  Future<void> _leave() async {
    await _cover.forward();
    if (_disposed) return;
    // Unless another player has opened meanwhile.
    if (_alive == 1) {
      _uiEntered = false;
      unawaited(restoreUiAfterPlayer());
      if (locksPlayerOrientation && _portrait != _appPortrait) {
        await _turned(portrait: _appPortrait);
      }
    }
    if (_disposed) return;
    _setPhase(_Phase.revealing);
    overlayEntries.first.opaque = false;
    // The first frame lays out and paints the page below, still covered.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (_disposed) return;
    unawaited(controller!.reverse());
  }

  Future<void> _turned({required bool portrait}) async {
    if (_portrait == portrait) return;
    final watcher = _TurnWatcher(() => _portrait == portrait);
    WidgetsBinding.instance.addObserver(watcher);
    try {
      await watcher.done.future.timeout(_turnTimeout);
      await Future<void>.delayed(_settle);
    } on TimeoutException {
      // Shown as it is.
    } finally {
      WidgetsBinding.instance.removeObserver(watcher);
    }
  }

  void _setPhase(_Phase phase) {
    _phase = phase;
    changedInternalState();
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation) =>
      builder(context);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    return AnimatedBuilder(
      animation: Listenable.merge([animation, _cover]),
      child: child,
      builder: (context, child) {
        final black = switch (_phase) {
          _Phase.open || _Phase.leaving => _cover.value,
          _Phase.entering ||
          _Phase.revealing =>
            Curves.easeInOut.transform(animation.value),
        };
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: _phase == _Phase.entering || _phase == _Phase.revealing,
              child: child,
            ),
            if (black > 0)
              IgnorePointer(
                child: ColoredBox(color: Colors.black.withValues(alpha: black)),
              ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _cover.dispose();
    // Removed without a pop.
    if (--_alive == 0) {
      if (_uiEntered) {
        _uiEntered = false;
        unawaited(restoreUiAfterPlayer());
      }
      unawaited(MediaPlatform.setInstantTurn(false));
    }
    super.dispose();
  }
}

class _TurnWatcher with WidgetsBindingObserver {
  _TurnWatcher(this.reached);

  final bool Function() reached;
  final done = Completer<void>();

  @override
  void didChangeMetrics() {
    if (!done.isCompleted && reached()) done.complete();
  }
}
