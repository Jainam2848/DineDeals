import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../main.dart';

/// Service to handle deep links, especially OAuth callbacks and errors
/// Handles Google and Apple OAuth callbacks
class DeepLinkService {
  static final DeepLinkService _instance = DeepLinkService._internal();
  factory DeepLinkService() => _instance;
  DeepLinkService._internal();

  /// Initialize deep link handling
  /// Should be called after Supabase initialization
  static void initialize() {
    if (kIsWeb) {
      debugPrint('🔗 Deep link handling skipped on web');
      return;
    }

    debugPrint('🔗 Initializing deep link handling...');

    // Listen to auth state changes to detect OAuth completion (for Google and Apple sign-in)
    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      final session = data.session;
      
      debugPrint('🔗 Auth state change: $event');
      
      if (event == AuthChangeEvent.signedIn && session != null) {
        debugPrint('✅ OAuth sign-in successful via deep link');
        debugPrint('   User ID: ${session.user.id}');
        debugPrint('   Email: ${session.user.email}');
      } else if (event == AuthChangeEvent.signedOut) {
        debugPrint('ℹ️ User signed out');
      } else if (event == AuthChangeEvent.tokenRefreshed) {
        debugPrint('ℹ️ Token refreshed');
      }
    });

    // Note: Supabase Flutter SDK automatically handles deep links for /auth/v1/callback
    // The AndroidManifest intent filters ensure the app receives these links
    // This service handles both Google and Apple OAuth callbacks

    debugPrint('✅ Deep link handling initialized');
    debugPrint('   - Google and Apple OAuth callbacks will be handled automatically by Supabase SDK');
  }

  /// Handle a deep link URL
  /// This is called when the app receives a deep link
  static void handleDeepLink(Uri? uri) {
    if (uri == null) {
      debugPrint('🔗 Deep link: null');
      return;
    }

    debugPrint('🔗 Deep link received: $uri');
    debugPrint('   Scheme: ${uri.scheme}');
    debugPrint('   Host: ${uri.host}');
    debugPrint('   Path: ${uri.path}');
    debugPrint('   Query: ${uri.query}');
    debugPrint('   Query parameters: ${uri.queryParameters}');

    // Check if this is an OAuth error callback (for Google and Apple sign-in)
    if (uri.queryParameters.containsKey('error')) {
      _handleOAuthError(uri);
      return;
    }

    // Check if this is an OAuth success callback (for Google and Apple sign-in)
    // Supports both custom scheme (io.supabase.flutter://login-callback) and HTTPS deep links
    if (uri.scheme == 'io.supabase.flutter' && uri.host == 'login-callback') {
      debugPrint('✅ OAuth callback URL detected (custom scheme - Google or Apple sign-in)');
      // Supabase SDK will handle this automatically
      return;
    }
    if (uri.path.contains('/auth/v1/callback')) {
      debugPrint('✅ OAuth callback URL detected (HTTPS deep link - Google or Apple sign-in)');
      // Supabase SDK will handle this automatically
      return;
    }

    debugPrint('ℹ️ Deep link handled (not OAuth related)');
  }

  /// Handle OAuth error from deep link (for Google and Apple sign-in)
  static void _handleOAuthError(Uri uri) {
    final error = uri.queryParameters['error'];
    final errorCode = uri.queryParameters['error_code'];
    final errorDescription = uri.queryParameters['error_description'];

    debugPrint('═══════════════════════════════════════');
    debugPrint('❌ OAUTH ERROR DETECTED IN DEEP LINK');
    debugPrint('═══════════════════════════════════════');
    debugPrint('Error: $error');
    debugPrint('Error Code: $errorCode');
    debugPrint('Description: $errorDescription');
    debugPrint('Full URL: $uri');
    debugPrint('═══════════════════════════════════════');

    // Show error to user
    _showOAuthErrorToUser(error, errorCode, errorDescription);
  }

  /// Show OAuth error to user via SnackBar
  static void _showOAuthErrorToUser(
    String? error,
    String? errorCode,
    String? errorDescription,
  ) {
    final context = MyApp.navigatorKey.currentContext;
    if (context == null) {
      debugPrint('⚠️ Cannot show error - navigator context is null');
      return;
    }

    // Decode URL-encoded error description
    String? decodedDescription = errorDescription;
    if (decodedDescription != null) {
      try {
        decodedDescription = Uri.decodeComponent(decodedDescription);
        // Replace + with spaces
        decodedDescription = decodedDescription.replaceAll('+', ' ');
      } catch (e) {
        debugPrint('⚠️ Failed to decode error description: $e');
      }
    }

    // Create user-friendly error message
    String message;
    if (errorCode == 'bad_oauth_cal' || errorCode == 'bad_oauth_call') {
      message = 'OAuth configuration error. Please check:\n'
          '1. Redirect URL in Supabase Dashboard\n'
          '2. Provider configuration in Supabase';
    } else if (decodedDescription != null && decodedDescription.isNotEmpty) {
      message = decodedDescription;
    } else if (error != null) {
      message = error;
    } else {
      message = 'OAuth sign-in failed. Please try again.';
    }

    // Show error dialog for better visibility
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red),
            SizedBox(width: 8),
            Text('Sign-In Error'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            if (errorCode != null) ...[
              const SizedBox(height: 12),
              Text(
                'Error Code: $errorCode',
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
          if (errorCode == 'bad_oauth_cal' || errorCode == 'bad_oauth_call')
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                // Navigate to login screen
                Navigator.of(context).pushNamedAndRemoveUntil(
                  '/login',
                  (route) => false,
                );
              },
              child: const Text('Go to Login'),
            ),
        ],
      ),
    );

    // Also log to console for debugging
    debugPrint('📱 OAuth error shown to user: $message');
  }

  /// Check if URL is an OAuth callback
  static bool isOAuthCallback(Uri uri) {
    return (uri.scheme == 'io.supabase.flutter' && uri.host == 'login-callback') ||
        uri.path.contains('/auth/v1/callback') ||
        uri.queryParameters.containsKey('error') ||
        uri.queryParameters.containsKey('code');
  }
}

