import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// What a key does in the video players.
enum PlayerShortcut {
  playPause('Space / K', 'Play or pause'),
  seekBack('←', 'Skip back', repeats: true),
  seekForward('→', 'Skip forward', repeats: true),
  seekPercent('0 – 9', 'Jump to 0% – 90%'),
  volumeUp('↑', 'Volume up', repeats: true),
  volumeDown('↓', 'Volume down', repeats: true),
  mute('M', 'Mute'),
  fullscreen('F', 'Fullscreen'),
  subtitles('C', 'Subtitles on or off'),
  slower('<', 'Slower'),
  faster('>', 'Faster'),
  previous('P', 'Previous'),
  next('N', 'Next'),
  queue('E', 'Episodes or queue'),
  lock('L', 'Lock or unlock controls'),
  back('Esc', 'Close menu, exit fullscreen'),
  help('?', 'Show shortcuts');

  final String keys;
  final String label;

  /// Whether holding the key repeats the action.
  final bool repeats;
  const PlayerShortcut(this.keys, this.label, {this.repeats = false});

  static final _keys = {
    LogicalKeyboardKey.space: playPause,
    LogicalKeyboardKey.keyK: playPause,
    LogicalKeyboardKey.mediaPlayPause: playPause,
    LogicalKeyboardKey.arrowLeft: seekBack,
    LogicalKeyboardKey.arrowRight: seekForward,
    LogicalKeyboardKey.arrowUp: volumeUp,
    LogicalKeyboardKey.arrowDown: volumeDown,
    LogicalKeyboardKey.keyM: mute,
    LogicalKeyboardKey.keyF: fullscreen,
    LogicalKeyboardKey.keyC: subtitles,
    LogicalKeyboardKey.keyP: previous,
    LogicalKeyboardKey.keyN: next,
    LogicalKeyboardKey.keyE: queue,
    LogicalKeyboardKey.keyL: lock,
    LogicalKeyboardKey.escape: back,
  };

  /// The shortcut for [event] and, for [seekPercent], its digit.
  static (PlayerShortcut, int)? of(KeyEvent event) {
    // Symbols and digits depend on the keyboard layout, so go by what was
    // typed. This covers the number pad too.
    final typed = event.character;
    if (typed == '?') return (help, 0);
    if (typed == '<') return (slower, 0);
    if (typed == '>') return (faster, 0);
    if (typed != null && RegExp(r'^[0-9]$').hasMatch(typed)) {
      return (seekPercent, int.parse(typed));
    }
    final shortcut = _keys[event.logicalKey];
    return shortcut == null ? null : (shortcut, 0);
  }
}

/// Takes keyboard focus and reports player shortcuts to [onShortcut], which
/// returns false to leave the key to the focused button or menu.
class PlayerKeyboard extends StatelessWidget {
  final FocusNode focusNode;
  final bool Function(PlayerShortcut shortcut, int digit) onShortcut;
  final Widget child;
  const PlayerKeyboard({
    super.key,
    required this.focusNode,
    required this.onShortcut,
    required this.child,
  });

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final match = PlayerShortcut.of(event);
    if (match == null) return KeyEventResult.ignored;
    final (shortcut, digit) = match;
    // A held key must not flip play, mute or fullscreen back and forth.
    if (event is KeyRepeatEvent && !shortcut.repeats) {
      return KeyEventResult.handled;
    }
    return onShortcut(shortcut, digit)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: focusNode,
        autofocus: true,
        onKeyEvent: _onKey,
        child: child,
      );
}

/// The speed after [current] in [speeds] (ascending), or before it.
double stepSpeed(List<double> speeds, double current, {required bool faster}) =>
    faster
        ? speeds.firstWhere((s) => s > current, orElse: () => speeds.last)
        : speeds.lastWhere((s) => s < current, orElse: () => speeds.first);

Future<void> showPlayerShortcuts(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keyboard shortcuts'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in PlayerShortcut.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      SizedBox(
                        width: 100,
                        child: Text(s.keys,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      Expanded(child: Text(s.label)),
                    ]),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
