import 'package:flutter/material.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/error_widget.dart';
import 'package:moviedex/widgets/page_header.dart';

class OfflinePage extends StatelessWidget {
  final VoidCallback onRetry;

  const OfflinePage({
    super.key,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return AmbientScaffold(
      body: SafeArea(
        child: StatusView(
          icon: AppIcons.offline,
          title: "You're offline",
          message: 'Check your internet connection and try again.',
          action: RetryAction(onRetry: onRetry),
        ),
      ),
    );
  }
}
