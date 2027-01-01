import 'package:flutter/material.dart';
import 'package:moviedex/services/connectivity_service.dart';
import 'package:moviedex/widgets/motion.dart';

class OfflinePage extends StatelessWidget {
  final VoidCallback onRetry;

  const OfflinePage({
    super.key,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 480;
    return Scaffold(
      body: SafeArea(
        child: Center(
          // Scrollable so it never overflows in landscape / large text.
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: FadeInUp(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.signal_wifi_off,
                      size: short ? 56 : 80,
                      color: Colors.grey,
                    ),
                    SizedBox(height: short ? 12 : 24),
                    const Text(
                      'You\'re Offline',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Check your internet connection and try again',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                    SizedBox(height: short ? 16 : 32),
                    ElevatedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 32, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    StreamBuilder<bool>(
                      stream: ConnectivityService.instance.connectionStatus,
                      builder: (context, snapshot) {
                        final restored =
                            snapshot.hasData && snapshot.data == true;
                        return AnimatedSwitcher(
                          duration: Motion.of(context, Motion.medium),
                          child: restored
                              ? const Text(
                                  'Connection restored! Try again.',
                                  key: ValueKey('restored'),
                                  style: TextStyle(color: Colors.green),
                                )
                              : const SizedBox.shrink(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
