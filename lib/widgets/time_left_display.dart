import 'package:flutter/material.dart';
import 'dart:async';

class TimeLeftDisplay extends StatefulWidget {
  final DateTime endTime;
  final VoidCallback? onComplete;

  const TimeLeftDisplay({
    super.key,
    required this.endTime,
    this.onComplete,
  });

  @override
  State<TimeLeftDisplay> createState() => _TimeLeftDisplayState();
}

class _TimeLeftDisplayState extends State<TimeLeftDisplay> {
  Timer? _timer;
  String _timeLeft = '';

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    // Compute immediately (no setState: we're still in initState).
    _timeLeft = _format(widget.endTime.difference(DateTime.now()));
    if (widget.endTime.isBefore(DateTime.now())) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onComplete?.call();
      });
      return;
    }

    // Then update every second
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateTimeLeft();
    });
  }

  static String _format(Duration difference) {
    if (difference.isNegative) return '0s';
    final hours = difference.inHours;
    final minutes = difference.inMinutes.remainder(60);
    final seconds = difference.inSeconds.remainder(60);
    if (hours > 0) return '${hours}h ${minutes}m ${seconds}s';
    if (minutes > 0) return '${minutes}m ${seconds}s';
    return '${seconds}s';
  }

  void _updateTimeLeft() {
    if (!mounted) {
      _timer?.cancel();
      return;
    }
    final difference = widget.endTime.difference(DateTime.now());
    setState(() => _timeLeft = _format(difference));
    if (difference.isNegative) {
      _timer?.cancel();
      widget.onComplete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Text(_timeLeft);
  }
}
