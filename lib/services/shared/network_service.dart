import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Service to check network connectivity status
class NetworkService {
  static final NetworkService _instance = NetworkService._internal();
  factory NetworkService() => _instance;
  NetworkService._internal();

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  /// Check if device has internet connectivity
  /// This checks both connectivity status and actual internet access
  Future<bool> hasInternetConnection() async {
    try {
      // Check connectivity status first
      final connectivityResults = await _connectivity.checkConnectivity();
      
      // If no connectivity at all, return false
      if (connectivityResults.isEmpty || 
          connectivityResults.every((result) => result == ConnectivityResult.none)) {
        return false;
      }

      // Check actual internet access by trying to reach a reliable server
      // Using Google's DNS (8.8.8.8) as it's highly available
      try {
        final result = await InternetAddress.lookup('google.com')
            .timeout(const Duration(seconds: 3));
        return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
      } catch (e) {
        // If lookup fails, try a simpler check
        try {
          final result = await InternetAddress.lookup('8.8.8.8')
              .timeout(const Duration(seconds: 2));
          return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
        } catch (e2) {
          if (kDebugMode) {
            debugPrint('❌ Network check failed: $e2');
          }
          return false;
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Network service error: $e');
      }
      return false;
    }
  }

  /// Check connectivity status (doesn't verify actual internet access)
  Future<List<ConnectivityResult>> getConnectivityStatus() async {
    try {
      return await _connectivity.checkConnectivity();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Connectivity check error: $e');
      }
      return [ConnectivityResult.none];
    }
  }

  /// Stream of connectivity changes
  Stream<List<ConnectivityResult>> get connectivityStream => 
      _connectivity.onConnectivityChanged;

  /// Check if error is network-related
  static bool isNetworkError(dynamic error) {
    if (error == null) return false;
    
    final errorString = error.toString().toLowerCase();
    final errorType = error.runtimeType.toString().toLowerCase();
    
    // Check for common network error patterns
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
      'no address associated with hostname',
    ];

    // Check error type
    if (errorType.contains('socket') || 
        errorType.contains('timeout') || 
        errorType.contains('network')) {
      return true;
    }

    // Check error message
    for (final pattern in networkErrorPatterns) {
      if (errorString.contains(pattern)) {
        return true;
      }
    }

    // Check for DioException network errors
    if (errorString.contains('dioexception')) {
      if (errorString.contains('connection') || 
          errorString.contains('timeout') ||
          errorString.contains('network')) {
        return true;
      }
    }

    return false;
  }

  /// Dispose resources
  void dispose() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
  }
}

