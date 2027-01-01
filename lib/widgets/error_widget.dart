import 'package:flutter/material.dart';
import 'package:moviedex/services/connectivity_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/error_handlers.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/page_header.dart';

class ContentErrorWidget extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const ContentErrorWidget({
    super.key,
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final offline = ErrorHandlers.isNetworkError(error);
    return StatusView(
      icon: offline ? AppIcons.offline : AppIcons.error,
      title: offline ? "Can't reach the server" : 'Something went wrong',
      message:
          offline ? 'Check your internet connection and try again.' : error,
      action: RetryAction(onRetry: onRetry, watchConnection: offline),
    );
  }
}

/// Retry button that also says when the connection is back.
class RetryAction extends StatelessWidget {
  final VoidCallback onRetry;
  final bool watchConnection;
  const RetryAction(
      {super.key, required this.onRetry, this.watchConnection = true});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GlassButton(
          primary: true,
          icon: AppIcons.refresh,
          label: 'Try again',
          onPressed: onRetry,
        ),
        if (watchConnection)
          StreamBuilder<bool>(
            stream: ConnectivityService.instance.connectionStatus,
            builder: (context, snapshot) => snapshot.data == true
                ? const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Text(
                      'You are back online',
                      style: TextStyle(color: Color(0xFF8BE3A0)),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );
  }
}
