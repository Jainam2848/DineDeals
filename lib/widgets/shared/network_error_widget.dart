import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../services/shared/network_service.dart';

/// Reusable widget to display network error messages with retry functionality
class NetworkErrorWidget extends ConsumerWidget {
  final String? title;
  final String? message;
  final VoidCallback? onRetry;
  final IconData? icon;
  final Color? iconColor;

  const NetworkErrorWidget({
    super.key,
    this.title,
    this.message,
    this.onRetry,
    this.icon,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final networkStatusAsync = ref.watch(networkStatusProvider);
    final isNetworkError = networkStatusAsync.value == false;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon ?? Icons.wifi_off_rounded,
              size: 64,
              color: iconColor ?? Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 24),
            Text(
              title ?? (isNetworkError 
                  ? 'No Internet Connection' 
                  : 'Connection Error'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              message ?? (isNetworkError
                  ? 'Please check your network connection and try again.'
                  : 'Unable to connect to the server. Please check your internet connection.'),
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Colors.grey.shade600,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRetry ?? () {
                // Retry by checking network again
                ref.invalidate(networkStatusProvider);
                if (onRetry != null) {
                  onRetry!();
                }
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Retry Connecting to Network'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            if (isNetworkError)
              TextButton.icon(
                onPressed: () {
                  // Open device settings (platform-specific)
                  // Note: This requires url_launcher or similar package
                },
                icon: const Icon(Icons.settings),
                label: const Text('Check Network Settings'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Widget that automatically detects network errors and shows appropriate message
class NetworkAwareErrorWidget extends ConsumerWidget {
  final dynamic error;
  final VoidCallback? onRetry;
  final String? customTitle;
  final String? customMessage;

  const NetworkAwareErrorWidget({
    super.key,
    required this.error,
    this.onRetry,
    this.customTitle,
    this.customMessage,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isNetworkError = NetworkService.isNetworkError(error);
    final networkStatusAsync = ref.watch(networkStatusProvider);
    final hasConnection = networkStatusAsync.value ?? false;

    // If it's a network error or no connection, show network-specific message
    if (isNetworkError || !hasConnection) {
      return NetworkErrorWidget(
        title: customTitle,
        message: customMessage,
        onRetry: onRetry,
      );
    }

    // Otherwise, show generic error
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 24),
            Text(
              customTitle ?? 'Error',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              customMessage ?? error.toString(),
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Colors.grey.shade600,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (onRetry != null)
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

