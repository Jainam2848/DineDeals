import 'package:logger/logger.dart';
import 'package:flutter/foundation.dart';
import 'crash_reporting_service.dart';

/// Centralized logging service with structured logging
class LoggingService {
  static Logger? _logger;
  static bool _initialized = false;

  /// Initialize the logging service
  static void initialize() {
    if (_initialized) return;

    _logger = Logger(
      printer: PrettyPrinter(
        methodCount: 2, // Number of method calls to be displayed
        errorMethodCount: 8, // Number of method calls if stacktrace is provided
        lineLength: 120, // Width of the output
        colors: true, // Colorful log messages
        printEmojis: true, // Print an emoji for each log message
        printTime: true, // Should each log print contain a timestamp
      ),
      level: kDebugMode ? Level.debug : Level.warning, // Only show warnings+ in release
    );

    _initialized = true;
  }

  /// Log debug messages (only in debug mode)
  static void debug(String message, [dynamic error, StackTrace? stackTrace]) {
    _logger?.d(message, error: error, stackTrace: stackTrace);
    if (kDebugMode) {
      debugPrint('🐛 DEBUG: $message');
    }
  }

  /// Log info messages
  static void info(String message, [Map<String, dynamic>? context]) {
    _logger?.i(message, error: null, stackTrace: null);
    if (kDebugMode) {
      final contextStr = context != null ? ' | Context: $context' : '';
      debugPrint('ℹ️ INFO: $message$contextStr');
    }
  }

  /// Log warning messages
  static void warning(String message, [dynamic error, StackTrace? stackTrace]) {
    _logger?.w(message, error: error, stackTrace: stackTrace);
    debugPrint('⚠️ WARNING: $message');
    
    // Send warnings to Crashlytics as non-fatal errors
    if (error != null) {
      CrashReportingService.recordError(
        error ?? message,
        stackTrace,
        reason: 'Warning: $message',
        fatal: false,
      );
    }
  }

  /// Log error messages
  static void error(
    String message, {
    dynamic error,
    StackTrace? stackTrace,
    Map<String, dynamic>? context,
    bool fatal = false,
  }) {
    _logger?.e(message, error: error, stackTrace: stackTrace);
    debugPrint('❌ ERROR: $message');
    if (error != null) {
      debugPrint('Error details: $error');
    }
    if (context != null) {
      debugPrint('Context: $context');
    }

    // Send errors to Crashlytics
    CrashReportingService.recordError(
      error ?? message,
      stackTrace,
      reason: message,
      fatal: fatal,
    );
  }

  /// Log performance metrics
  static void performance(String operation, Duration duration, {Map<String, dynamic>? metadata}) {
    final durationMs = duration.inMilliseconds;
    final metadataStr = metadata != null ? ' | Metadata: $metadata' : '';
    _logger?.i('⏱️ PERFORMANCE: $operation took ${durationMs}ms$metadataStr');
    
    if (kDebugMode) {
      debugPrint('⏱️ PERFORMANCE: $operation took ${durationMs}ms$metadataStr');
    }
  }

  /// Log user actions (for analytics)
  static void userAction(String action, {Map<String, dynamic>? properties}) {
    final propsStr = properties != null ? ' | Properties: $properties' : '';
    _logger?.i('👤 USER ACTION: $action$propsStr');
    
    if (kDebugMode) {
      debugPrint('👤 USER ACTION: $action$propsStr');
    }
  }

  /// Log network requests
  static void network(String method, String url, {
    int? statusCode,
    Duration? duration,
    int? responseSize,
    Map<String, dynamic>? requestData,
  }) {
    final durationStr = duration != null ? ' (${duration.inMilliseconds}ms)' : '';
    final statusStr = statusCode != null ? ' | Status: $statusCode' : '';
    final sizeStr = responseSize != null ? ' | Size: ${responseSize}B' : '';
    final requestStr = requestData != null ? ' | Request: $requestData' : '';
    
    _logger?.i('🌐 NETWORK: $method $url$durationStr$statusStr$sizeStr$requestStr');
    
    if (kDebugMode) {
      debugPrint('🌐 NETWORK: $method $url$durationStr$statusStr$sizeStr$requestStr');
    }
  }
}

