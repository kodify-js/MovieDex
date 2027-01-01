import 'dart:async';

import 'package:flutter/material.dart';

/// Tap layer over the video: one tap calls [onTap], a double tap on the left
/// or right half seeks. While seeking, each further tap on the same half seeks
/// again.
///
/// Taps are counted here rather than with a double-tap recognizer, which would
/// need two taps for every extra seek.
class PlayerTapArea extends StatefulWidget {
  static const doubleTapWindow = Duration(milliseconds: 280);
  static const seekWindow = Duration(milliseconds: 700);

  final VoidCallback onTap;
  final void Function(bool forward) onSeek;
  final bool seekEnabled;

  const PlayerTapArea({
    super.key,
    required this.onTap,
    required this.onSeek,
    this.seekEnabled = true,
  });

  @override
  State<PlayerTapArea> createState() => _PlayerTapAreaState();
}

class _PlayerTapAreaState extends State<PlayerTapArea> {
  Timer? _tapTimer;
  Timer? _seekTimer;
  bool _forward = false;

  void _handleTapUp(TapUpDetails details) {
    final tapPending = _tapTimer?.isActive ?? false;
    final seeking = _seekTimer?.isActive ?? false;
    _tapTimer?.cancel();
    _seekTimer?.cancel();

    if (!widget.seekEnabled) {
      widget.onTap();
      return;
    }

    final forward = details.localPosition.dx >= context.size!.width / 2;
    final sameSide = forward == _forward;
    _forward = forward;
    if (sameSide && (tapPending || seeking)) {
      _seekTimer = Timer(PlayerTapArea.seekWindow, () {});
      widget.onSeek(forward);
    } else {
      _tapTimer = Timer(PlayerTapArea.doubleTapWindow, () => widget.onTap());
    }
  }

  @override
  void dispose() {
    _tapTimer?.cancel();
    _seekTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Lets pinches reach the zoomable video underneath.
      behavior: HitTestBehavior.translucent,
      onTapUp: _handleTapUp,
    );
  }
}
