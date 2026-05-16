import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';
import 'logging_service.dart';

/// Service for tracking performance metrics with Firebase Performance Monitoring
class PerformanceService {
  static FirebasePerformance? _performance;
  static bool _initialized = false;
  static bool _isWeb = false;

  /// Initialize Firebase Performance Monitoring
  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Firebase Performance doesn't support web
      if (kIsWeb) {
        _isWeb = true;
        LoggingService.info('Performance monitoring skipped on web platform');
        _initialized = true;
        return;
      }

      _performance = FirebasePerformance.instance;
      
      // Enable performance collection (disabled by default in debug)
      await _performance!.setPerformanceCollectionEnabled(true);
      
      _initialized = true;
      LoggingService.info('✅ Performance monitoring initialized');
    } catch (e) {
      LoggingService.warning('Failed to initialize Performance Monitoring', e);
      _initialized = true; // Mark as initialized to prevent retries
    }
  }

  /// Start tracking a custom trace (for critical operations)
  static Future<Trace?> startTrace(String traceName) async {
    if (_isWeb || _performance == null) return null;

    try {
      final trace = _performance!.newTrace(traceName);
      await trace.start();
      LoggingService.debug('Started performance trace: $traceName');
      return trace;
    } catch (e) {
      LoggingService.warning('Failed to start trace: $traceName', e);
      return null;
    }
  }

  /// Stop tracking a trace
  static Future<void> stopTrace(Trace? trace) async {
    if (_isWeb || trace == null) return;

    try {
      await trace.stop();
      LoggingService.debug('Stopped performance trace');
    } catch (e) {
      LoggingService.warning('Failed to stop trace', e);
    }
  }

  /// Track HTTP request performance
  static Future<HttpMetric?> startHttpMetric(String url, HttpMethod method) async {
    if (_isWeb || _performance == null) return null;

    try {
      final metric = _performance!.newHttpMetric(url, method);
      await metric.start();
      return metric;
    } catch (e) {
      LoggingService.warning('Failed to start HTTP metric: $url', e);
      return null;
    }
  }

  /// Stop HTTP metric tracking
  static Future<void> stopHttpMetric(
    HttpMetric? metric, {
    int? responseCode,
    int? responsePayloadSize,
  }) async {
    if (_isWeb || metric == null) return;

    try {
      if (responseCode != null) {
        metric.httpResponseCode = responseCode;
      }
      if (responsePayloadSize != null) {
        metric.responsePayloadSize = responsePayloadSize;
      }
      await metric.stop();
    } catch (e) {
      LoggingService.warning('Failed to stop HTTP metric', e);
    }
  }

  /// Track operation with automatic timing
  static Future<T> trackOperation<T>(
    String operationName,
    Future<T> Function() operation, {
    Map<String, String>? attributes,
  }) async {
    final stopwatch = Stopwatch()..start();
    Trace? trace;

    try {
      // Start Firebase trace
      trace = await startTrace(operationName);
      
      // Add custom attributes (if supported)
      if (attributes != null && trace != null) {
        try {
          for (final entry in attributes.entries) {
            trace.putAttribute(entry.key, entry.value);
          }
        } catch (e) {
          // Attribute setting may not be supported in all versions
          LoggingService.debug('Could not set trace attributes: $e');
        }
      }

      // Execute operation
      final result = await operation();

      // Log performance
      stopwatch.stop();
      final duration = stopwatch.elapsed;
      LoggingService.performance(operationName, duration);

      return result;
    } catch (e, stackTrace) {
      stopwatch.stop();
      LoggingService.error(
        'Operation failed: $operationName',
        error: e,
        stackTrace: stackTrace,
        context: {'duration_ms': stopwatch.elapsedMilliseconds},
      );
      rethrow;
    } finally {
      await stopTrace(trace);
    }
  }

  /// Track synchronous operation
  static T trackSyncOperation<T>(
    String operationName,
    T Function() operation, {
    Map<String, String>? attributes,
  }) {
    final stopwatch = Stopwatch()..start();

    try {
      final result = operation();
      stopwatch.stop();
      LoggingService.performance(operationName, stopwatch.elapsed);
      return result;
    } catch (e, stackTrace) {
      stopwatch.stop();
      LoggingService.error(
        'Sync operation failed: $operationName',
        error: e,
        stackTrace: stackTrace,
        context: {'duration_ms': stopwatch.elapsedMilliseconds},
      );
      rethrow;
    }
  }
}

