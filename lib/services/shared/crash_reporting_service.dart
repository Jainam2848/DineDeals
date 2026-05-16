import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import '../../services/shared/supabase_service.dart';

class CrashReportingService {
  static bool _initialized = false;

  /// Initialize Firebase Crashlytics
  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Pass all uncaught Flutter framework errors to Crashlytics
      FlutterError.onError = (errorDetails) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
      };

      // Pass uncaught async errors to Crashlytics
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };

      // Set user identifier if logged in (only if Supabase is initialized)
      if (SupabaseService.isInitialized) {
        try {
          final user = SupabaseService.currentUser;
          if (user != null) {
            await setUser(user.id);
          }
        } catch (e) {
          debugPrint('⚠️ Could not set Crashlytics user during initialization: $e');
          // Continue initialization even if user setting fails
        }
      } else {
        debugPrint('ℹ️ Supabase not initialized yet, skipping Crashlytics user setup');
      }

      _initialized = true;
      debugPrint('✅ Crashlytics initialized');
    } catch (e) {
      debugPrint('❌ Failed to initialize Crashlytics: $e');
    }
  }

  /// Set user identifier for crash reports
  static Future<void> setUser(String userId) async {
    try {
      await FirebaseCrashlytics.instance.setUserIdentifier(userId);
      debugPrint('✅ Crashlytics user set: $userId');
    } catch (e) {
      debugPrint('Failed to set Crashlytics user: $e');
    }
  }

  /// Clear user identifier (on logout)
  static Future<void> clearUser() async {
    try {
      await FirebaseCrashlytics.instance.setUserIdentifier('');
      debugPrint('✅ Crashlytics user cleared');
    } catch (e) {
      debugPrint('Failed to clear Crashlytics user: $e');
    }
  }

  /// Log a non-fatal error
  static Future<void> recordError(
    dynamic error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    try {
      await FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        fatal: fatal,
      );
    } catch (e) {
      debugPrint('Failed to record error to Crashlytics: $e');
    }
  }

  /// Log a custom message
  static Future<void> log(String message) async {
    try {
      await FirebaseCrashlytics.instance.log(message);
    } catch (e) {
      debugPrint('Failed to log to Crashlytics: $e');
    }
  }

  /// Set custom key-value pairs for debugging
  static Future<void> setCustomKey(String key, dynamic value) async {
    try {
      await FirebaseCrashlytics.instance.setCustomKey(key, value);
    } catch (e) {
      debugPrint('Failed to set custom key: $e');
    }
  }
}

