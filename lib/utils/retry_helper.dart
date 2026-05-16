import 'dart:async';
import 'package:flutter/foundation.dart';

/// Simple cancellation token for async operations
class CancellationToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
  void reset() => _cancelled = false;
}

/// Exception thrown when an operation is cancelled
class CancellationException implements Exception {
  final String message;
  CancellationException(this.message);
  @override
  String toString() => message;
}

/// Helper class for retrying operations with exponential backoff
class RetryHelper {
  /// Retry an operation with exponential backoff
  /// 
  /// [operation] - The async operation to retry
  /// [maxRetries] - Maximum number of retry attempts (default: 3)
  /// [initialDelay] - Initial delay before first retry in seconds (default: 1)
  /// [maxDelay] - Maximum delay between retries in seconds (default: 16)
  /// [shouldRetry] - Optional function to determine if error should be retried
  /// [cancelToken] - Optional cancellation token to cancel the retry operation
  static Future<T> retry<T>({
    required Future<T> Function() operation,
    int maxRetries = 3,
    int initialDelay = 1,
    int maxDelay = 16,
    bool Function(dynamic error)? shouldRetry,
    CancellationToken? cancelToken,
  }) async {
    int attempt = 0;
    
    while (attempt <= maxRetries) {
      // Check for cancellation before each attempt
      if (cancelToken?.isCancelled ?? false) {
        throw CancellationException('Retry operation cancelled');
      }
      
      try {
        return await operation();
      } catch (e) {
        // Don't retry if operation was cancelled
        if (e is CancellationException) {
          rethrow;
        }
        
        // Check if we should retry this error
        if (shouldRetry != null && !shouldRetry(e)) {
          rethrow;
        }
        
        // If this was the last attempt, rethrow the error
        if (attempt >= maxRetries) {
          if (kDebugMode) {
            debugPrint('RetryHelper: Max retries ($maxRetries) reached. Error: $e');
          }
          rethrow;
        }
        
        // Calculate delay with exponential backoff
        final delay = (initialDelay * (1 << attempt)).clamp(initialDelay, maxDelay);
        
        if (kDebugMode) {
          debugPrint('RetryHelper: Attempt ${attempt + 1} failed. Retrying in ${delay}s... Error: $e');
        }
        
        // Use Timer instead of Future.delayed for cancellation support
        final completer = Completer<void>();
        Timer? timer;
        timer = Timer(Duration(seconds: delay), () {
          if (!completer.isCompleted) {
            completer.complete();
          }
        });
        
        // Cancel timer if cancellation requested
        if (cancelToken?.isCancelled ?? false) {
          timer.cancel();
          throw CancellationException('Retry operation cancelled');
        }
        
        await completer.future;
        
        // Cancel the timer after delay completes
        timer.cancel();
        
        // Check for cancellation after delay
        if (cancelToken?.isCancelled ?? false) {
          throw CancellationException('Retry operation cancelled');
        }
        
        attempt++;
      }
    }
    
    // This should never be reached, but Dart requires it
    throw Exception('RetryHelper: Unexpected error');
  }
  
  /// Check if an error is a network-related error that should be retried
  static bool isNetworkError(dynamic error) {
    if (error == null) return false;
    
    final errorString = error.toString().toLowerCase();
    final networkErrorPatterns = [
      'socketexception',
      'timeoutexception',
      'networkexception',
      'connection refused',
      'connection timed out',
      'network is unreachable',
      'no internet connection',
      'failed host lookup',
      'connection closed',
      'connection reset',
      'connection aborted',
      'network unreachable',
      'host not found',
      'dioexception',
    ];
    
    return networkErrorPatterns.any((pattern) => errorString.contains(pattern));
  }
  
  /// Retry operation only for network errors
  static Future<T> retryOnNetworkError<T>({
    required Future<T> Function() operation,
    int maxRetries = 3,
    int initialDelay = 1,
    int maxDelay = 16,
    CancellationToken? cancelToken,
  }) {
    return retry(
      operation: operation,
      maxRetries: maxRetries,
      initialDelay: initialDelay,
      maxDelay: maxDelay,
      shouldRetry: isNetworkError,
      cancelToken: cancelToken,
    );
  }
}

