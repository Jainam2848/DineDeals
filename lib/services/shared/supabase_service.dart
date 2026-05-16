import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../models/user_type.dart';
import 'crash_reporting_service.dart';
import 'fcm_service.dart';

/// Custom exception for Supabase initialization errors
class SupabaseNotInitializedException implements Exception {
  final String message;
  SupabaseNotInitializedException(this.message);
  
  @override
  String toString() => message;
}

class SupabaseService {
  static SupabaseClient? _client;
  static bool _isInitialized = false;
  static String? _initializationError;

  static SupabaseClient get client {
    if (_client == null) {
      final errorMessage = _initializationError ?? 
          'Database connection failed. Please restart the app.';
      throw SupabaseNotInitializedException(errorMessage);
    }
    return _client!;
  }
  
  static bool get isInitialized => _isInitialized;

  static Future<void> initialize() async {
    try {
      await Supabase.initialize(
        url: AppConstants.supabaseUrl,
        anonKey: AppConstants.supabaseAnonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
        realtimeClientOptions: const RealtimeClientOptions(
          logLevel: RealtimeLogLevel.info,
        ),
        storageOptions: const StorageClientOptions(retryAttempts: 10),
      );
      _client = Supabase.instance.client;
      _isInitialized = true;
      _initializationError = null;

      // Verify connection
      debugPrint('✅ Supabase initialized successfully');
      debugPrint('URL: ${AppConstants.supabaseUrl}');
      
      // Handle invalid refresh token errors gracefully - run asynchronously to not block startup
      // Don't await - let it run in background to prevent main thread blocking
      _validateSessionAsync();
    } catch (e) {
      _isInitialized = false;
      _initializationError = 'Failed to connect to database: ${e.toString()}';
      debugPrint('❌ Supabase initialization failed: $e');
      debugPrint('Error details: ${e.runtimeType}');
      rethrow;
    }
  }

  // Auth helpers
  static User? get currentUser => client.auth.currentUser;
  static String? get currentUserId => currentUser?.id;
  static bool get isAuthenticated => currentUser != null;

  /// Normalize Supabase URL and construct callback URL
  /// Ensures consistent format matching Supabase configuration
  /// Used for Google and Apple OAuth sign-in
  // Sign up with email
  static Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
    UserType userType = UserType.user,
    Map<String, dynamic>? metadata,
  }) async {
    // Include user_type in metadata so the database trigger can read it
    // This ensures the profile is created with the correct type automatically
    final signupMetadata = {
      ...?metadata,
      'user_type': userType.value, // Add user_type to metadata for trigger
    };
    
    debugPrint(
      '🔐 Signing up user: $email, type: ${userType.value}',
    );
    
    final authResponse = await client.auth.signUp(
      email: email,
      password: password,
      data: signupMetadata, // Pass metadata with user_type
      emailRedirectTo: null, // Disable email confirmation redirect for now
    );

    // Profile is now created automatically by the database trigger with correct user_type
    // We verify/update it as a fallback to ensure correctness
    if (authResponse.user != null) {
      final userId = authResponse.user!.id;
      debugPrint(
        '✅ User created: $userId, verifying profile type: ${userType.value}',
      );

      // Verify profile was created correctly (trigger should handle it, but verify)
      bool profileVerified = false;
      int maxRetries = 2; // Reduced retries since trigger handles creation
      int retryCount = 0;
      
      while (!profileVerified && retryCount < maxRetries) {
        try {
          // Use upsert to ensure correct type (insert or update)
          await client.from('user_profiles').upsert({
            'id': userId,
            'email': email,
            'user_type': userType.value,
            'full_name': metadata?['full_name'],
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'id');

          debugPrint('✅ User profile verified/updated successfully');
          profileVerified = true;
        } catch (e) {
          retryCount++;
          debugPrint('⚠️ Profile verification attempt $retryCount/$maxRetries: $e');
          
          if (retryCount < maxRetries) {
            // Wait before retrying (short delay)
            final delay = Duration(milliseconds: 300 * retryCount);
            debugPrint('⏳ Retrying profile verification in ${delay.inMilliseconds}ms...');
            await Future.delayed(delay);
          } else {
            // Profile should already exist from trigger, so this is just a warning
            debugPrint('⚠️ Profile verification failed, but trigger should have created it');
            debugPrint('   Profile will be checked/created on next profile fetch');
          }
        }
      }
      
      // Set Crashlytics user identifier after successful signup
      try {
        await CrashReportingService.setUser(authResponse.user!.id);
      } catch (e) {
        debugPrint('Failed to set Crashlytics user: $e');
      }
    }

    return authResponse;
  }

  // Sign in with email
  static Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final response = await client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    
    // Set Crashlytics user identifier after successful login
    if (response.user != null) {
      try {
        await CrashReportingService.setUser(response.user!.id);
      } catch (e) {
        debugPrint('Failed to set Crashlytics user: $e');
      }
    }
    
    return response;
  }


  // Sign in with Google
  static Future<bool> signInWithGoogle() async {
    try {
      // Construct redirect URL - must match exactly what's in:
      // 1. Supabase Dashboard → Authentication → URL Configuration → Redirect URLs
      // 2. Google Cloud Console → OAuth Client → Authorized redirect URIs
      // 3. AndroidManifest.xml → intent-filter → custom scheme deep link
      String redirectUrl;
      if (kIsWeb) {
        final currentOrigin = Uri.base.origin;
        redirectUrl = currentOrigin;
        debugPrint('🌐 Web OAuth (Google) - Using current origin as redirect: $redirectUrl');
      } else {
        // Mobile: Use custom deep link scheme for OAuth callback
        // Format: io.supabase.flutter://login-callback
        redirectUrl = 'io.supabase.flutter://login-callback';
        debugPrint('═══════════════════════════════════════');
        debugPrint('🔐 GOOGLE SIGN-IN - SUPABASE OAUTH');
        debugPrint('═══════════════════════════════════════');
        debugPrint('📱 Using Supabase OAuth (NOT Firebase)');
        debugPrint('📱 Supabase URL: ${AppConstants.supabaseUrl}');
        debugPrint('📱 Redirect URL: $redirectUrl');
        debugPrint('');
        debugPrint('⚠️  CRITICAL: This redirect URL MUST match in 3 places:');
        debugPrint('   1. Supabase Dashboard → Auth → URL Config → Redirect URLs');
        debugPrint('   2. Google Cloud Console → OAuth Client → Authorized redirect URIs');
        debugPrint('   3. AndroidManifest.xml → intent-filter → custom scheme');
        debugPrint('');
        debugPrint('📋 Copy this EXACT URL for configuration:');
        debugPrint('   $redirectUrl');
        debugPrint('═══════════════════════════════════════');
      }
      
      debugPrint('🚀 Initiating Supabase OAuth flow with Google...');
      debugPrint('   Redirect URL being sent: $redirectUrl');
      await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectUrl,
        authScreenLaunchMode: kIsWeb 
            ? LaunchMode.platformDefault 
            : LaunchMode.externalApplication,
      );
      debugPrint('✅ OAuth flow initiated - browser should open');
      debugPrint('   After Google authentication, redirect will go to: $redirectUrl');
      return true;
    } catch (e) {
      debugPrint('❌ Google sign-in error: $e');
      debugPrint('❌ Error details: ${e.toString()}');
      return false;
    }
  }

  // Sign in with Apple
  static Future<bool> signInWithApple() async {
    try {
      // Construct redirect URL - must match exactly what's in Supabase URL Configuration
      String redirectUrl;
      if (kIsWeb) {
        final currentOrigin = Uri.base.origin;
        redirectUrl = currentOrigin;
        debugPrint('🌐 Web OAuth (Apple) - Using current origin as redirect: $redirectUrl');
      } else {
        // Mobile: Use custom deep link scheme for OAuth callback (same as Google)
        // Format: io.supabase.flutter://login-callback
        redirectUrl = 'io.supabase.flutter://login-callback';
        debugPrint('═══════════════════════════════════════');
        debugPrint('🔐 APPLE SIGN-IN - SUPABASE OAUTH');
        debugPrint('═══════════════════════════════════════');
        debugPrint('📱 Using Supabase OAuth');
        debugPrint('📱 Supabase URL: ${AppConstants.supabaseUrl}');
        debugPrint('📱 Redirect URL: $redirectUrl');
        debugPrint('');
        debugPrint('⚠️  CRITICAL: This redirect URL MUST match in 3 places:');
        debugPrint('   1. Supabase Dashboard → Auth → URL Config → Redirect URLs');
        debugPrint('   2. Apple Developer Console → Services IDs → Return URLs');
        debugPrint('   3. Info.plist (iOS) / AndroidManifest.xml (Android) → custom scheme');
        debugPrint('');
        debugPrint('📋 Copy this EXACT URL for configuration:');
        debugPrint('   $redirectUrl');
        debugPrint('═══════════════════════════════════════');
      }
      
      await client.auth.signInWithOAuth(
        OAuthProvider.apple,
        redirectTo: redirectUrl,
        authScreenLaunchMode: kIsWeb 
            ? LaunchMode.platformDefault 
            : LaunchMode.externalApplication,
      );
      debugPrint('✅ OAuth flow initiated - browser should open');
      debugPrint('   After Apple authentication, redirect will go to: $redirectUrl');
      return true;
    } catch (e) {
      debugPrint('❌ Apple sign-in error: $e');
      debugPrint('❌ Error details: ${e.toString()}');
      return false;
    }
  }

  // Sign out
  static Future<void> signOut() async {
    // Delete FCM token BEFORE signing out (privacy fix)
    // This prevents the next user on the same device from receiving previous user's notifications
    try {
      await FCMService().deleteToken();
      debugPrint('✅ FCM token deleted on logout');
    } catch (e) {
      debugPrint('⚠️ Error deleting FCM token on logout: $e');
      // Don't fail logout if token deletion fails
    }
    
    // Clear user-specific SharedPreferences before signing out
    try {
      final userId = currentUserId;
      if (userId != null) {
        final prefs = await SharedPreferences.getInstance();
        // Clear search history for this user
        await prefs.remove('search_history_$userId');
        debugPrint('✅ Cleared user-specific SharedPreferences for user: $userId');
      }
    } catch (e) {
      debugPrint('⚠️ Error clearing SharedPreferences on logout: $e');
      // Don't fail logout if cleanup fails
    }
    
    // Clear Crashlytics user identifier
    try {
      await CrashReportingService.clearUser();
    } catch (e) {
      debugPrint('⚠️ Error clearing Crashlytics user: $e');
    }
    
    await client.auth.signOut();
  }

  // Password reset
  static Future<void> resetPassword(String email) async {
    await client.auth.resetPasswordForEmail(email);
  }

  // Delete account (deletes profile and signs out)
  // Uses database function to ensure proper cascade deletion
  // Note: Profile deletion cascades to related data (restaurants, coupons, etc.)
  static Future<void> deleteAccount() async {
    final userId = currentUserId;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    try {
      debugPrint('🗑️ Calling delete_user_account RPC function...');
      // Call database function to delete account
      // This function handles profile deletion which cascades to:
      // - Restaurants (and their coupons)
      // - Saved coupons/restaurants
      // - Notifications
      // - Redemption history
      // - Device tokens
      // - Auth user (prevents re-login)
      await client.rpc('delete_user_account');
      debugPrint('✅ RPC function executed successfully');
    } catch (e) {
      debugPrint('⚠️ RPC function error: $e');
      // If RPC function doesn't exist or fails, try fallback
      try {
        debugPrint('⚠️ Attempting fallback: direct profile deletion');
        await client.from('user_profiles').delete().eq('id', userId);
        debugPrint('⚠️ Fallback deletion completed (auth user may still exist)');
        // Note: Fallback only deletes profile, not auth user
        // This means user can still log in - warn about this
        throw Exception(
          'Account deletion incomplete. RPC function failed: $e. '
          'Please contact support or try again later.',
        );
      } catch (fallbackError) {
        debugPrint('❌ Fallback deletion also failed: $fallbackError');
        throw Exception(
          'Failed to delete account: $e. Fallback also failed: $fallbackError',
        );
      }
    }

    // Delete FCM token before account deletion (extra safety)
    // Even though signOut() will also delete it, we do it here first to ensure
    // the token is deactivated in the database before the user is deleted
    try {
      await FCMService().deleteToken();
      debugPrint('✅ FCM token deleted before account deletion');
    } catch (e) {
      debugPrint('⚠️ Error deleting FCM token before account deletion: $e');
      // Continue with deletion even if token fails
    }

    // Sign out the user (clear local session)
    // Note: Auth user is already deleted, so this just clears local state
    // signOut() will also try to delete token again (idempotent operation)
    try {
      await signOut();
      debugPrint('✅ User signed out successfully');
    } catch (e) {
      // Ignore sign out errors - user is already deleted
      debugPrint('Note: Sign out after deletion (user already removed): $e');
    }
  }

  // Validate session asynchronously without blocking startup
  // This prevents "Skipped frames" errors by not blocking the main thread
  static void _validateSessionAsync() {
    // Run in background - don't block main thread
    Future.microtask(() async {
      try {
        // Listen to auth state changes to catch refresh token errors
        _client?.auth.onAuthStateChange.listen((data) {
          if (data.event == AuthChangeEvent.tokenRefreshed) {
            debugPrint('✅ Token refreshed successfully');
          }
        });
        
        // Check if there's a stored session and validate it
        // This prevents errors from invalid refresh tokens
        final session = _client?.auth.currentSession;
        if (session != null) {
          try {
            // Try to refresh the session to validate the refresh token
            // This will fail silently if the refresh token is invalid
            await _client!.auth.refreshSession();
            debugPrint('✅ Session validated successfully');
          } catch (e) {
            // If refresh fails (invalid refresh token), clear the invalid session
            // This prevents "refresh_token_not_found" errors from appearing
            final errorString = e.toString().toLowerCase();
            if (errorString.contains('refresh_token') || 
                errorString.contains('refresh token not found') ||
                errorString.contains('invalid refresh token')) {
              debugPrint('⚠️ Invalid refresh token detected, clearing session silently');
              try {
                await _client!.auth.signOut();
                debugPrint('✅ Invalid session cleared');
              } catch (signOutError) {
                // Ignore sign out errors - session may already be cleared
                debugPrint('Note: Error during session cleanup (may already be cleared): $signOutError');
              }
            } else {
              // Log other errors but don't rethrow - we're in background
              debugPrint('⚠️ Session validation error (non-critical): $e');
            }
          }
        }
      } catch (e) {
        // Silently handle any errors during async validation
        debugPrint('Note: Error during async session validation (non-critical): $e');
      }
    });
  }

  // Listen to auth state changes
  static Stream<AuthState> get authStateChanges =>
      client.auth.onAuthStateChange;
}
