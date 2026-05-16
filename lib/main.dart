import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'services/shared/crash_reporting_service.dart';
import 'services/shared/logging_service.dart';
import 'services/shared/performance_service.dart';
import 'core/theme/app_theme.dart';
import 'core/providers.dart';
import 'services/shared/supabase_service.dart';
import 'services/shared/fcm_service.dart';
import 'widgets/shared/network_error_widget.dart';
import 'widgets/shared/service_unavailable_screen.dart';
import 'widgets/shared/error_boundary.dart';
import 'services/shared/terms_service.dart';
import 'widgets/shared/terms_approval_dialog.dart';
import 'services/shared/deep_link_service.dart';
import 'services/subscription/stripe_service.dart';
import 'core/constants/app_constants.dart';
import 'models/user_type.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/signup_screen.dart';
import 'features/user/home/home_screen.dart';
import 'features/user/coupons/coupon_details_screen.dart';
import 'models/coupon_display_item.dart';
import 'utils/error_message_helper.dart';
import 'features/user/restaurants/restaurant_details_screen.dart';
import 'features/restaurant/dashboard/restaurant_dashboard_screen.dart';
import 'features/user/saved/saved_providers.dart';
import 'features/user/settings/privacy_policy_screen.dart';
import 'features/user/settings/terms_of_service_screen.dart';
import 'features/user/settings/help_support_screen.dart';

void main() async {
  // Wrap everything in runZonedGuarded to catch async errors and ensure same zone
  runZonedGuarded(
    () async {
      // Ensure Flutter bindings are initialized in the same zone as runApp
      WidgetsFlutterBinding.ensureInitialized();
      
      // Initialize logging FIRST (needed by other services)
      LoggingService.initialize();
      LoggingService.info('🚀 Starting Restaurant Coupons App...');
      
      // Initialize Firebase FIRST (required for FCM, Crashlytics, and Performance)
      // iOS/Android only - Firebase fully supported
        try {
          await Firebase.initializeApp();
          LoggingService.info('✅ Firebase initialized successfully');
          
          // Initialize Crashlytics
          await CrashReportingService.initialize();
          
          // Initialize Performance Monitoring
          await PerformanceService.initialize();
          
          // Register background message handler (must be done before runApp)
          FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
          LoggingService.info('✅ FCM background handler registered');
          
          // Initialize FCM Service
          await FCMService().initialize();
          LoggingService.info('✅ FCM Service initialized');
        } catch (e, stackTrace) {
          LoggingService.error(
            'Firebase initialization error',
            error: e,
            stackTrace: stackTrace,
          );
          // App will continue to run but notifications won't work
      }
      // Load environment variables
      try {
        await dotenv.load(fileName: ".env");
        LoggingService.info('✅ Environment variables loaded');
      } catch (e) {
        LoggingService.warning('.env file not found. Using fallback values.', e);
      }
      
      // Initialize Supabase
      try {
        await SupabaseService.initialize();
        LoggingService.info('✅ Supabase initialized');
        
        // Initialize Stripe
        try {
          await StripeService.initialize();
          LoggingService.info('✅ Stripe initialized');
          
          // Fix #5: Validate all required Stripe price IDs are configured
          // This prevents runtime errors when users try to subscribe
          final missingPriceIds = <String>[];
          if (AppConstants.stripeBasicPlanPriceId.isEmpty) {
            missingPriceIds.add('STRIPE_BASIC_PLAN_PRICE_ID');
          }
          if (AppConstants.stripePremiumPlanPriceId.isEmpty) {
            missingPriceIds.add('STRIPE_PREMIUM_PLAN_PRICE_ID');
          }
          if (AppConstants.stripeRecurringCouponsAddonPriceId.isEmpty) {
            missingPriceIds.add('STRIPE_RECURRING_COUPONS_ADDON_PRICE_ID');
          }
          
          if (missingPriceIds.isNotEmpty) {
            final errorMessage = 'Missing required Stripe configuration in .env file:\n'
                '${missingPriceIds.join('\n')}\n\n'
                'Please add these values to your .env file. Subscription features will not work until configured.';
            LoggingService.error('Stripe configuration incomplete', error: errorMessage);
            // Throw exception to make the issue visible during initialization
            // This will be caught by the error handler and logged, but app can still start
            throw Exception(errorMessage);
          } else {
            LoggingService.info('✅ All Stripe price IDs configured');
          }
        } catch (e) {
          LoggingService.warning('Stripe initialization failed', e);
          // App will continue but payment features won't work
        }
        
          // Initialize deep link handling for Google and Apple OAuth callbacks
          DeepLinkService.initialize();
          LoggingService.info('✅ Deep link handling initialized');
        
        // Retry saving FCM token if it was obtained before Supabase was ready
          try {
            await FCMService().retrySaveToken();
          } catch (e) {
            LoggingService.warning('Failed to retry saving FCM token', e);
        }
      } catch (e, stackTrace) {
        LoggingService.error(
          'Supabase initialization error',
          error: e,
          stackTrace: stackTrace,
        );
        // App will continue to run but with limited functionality
      }
      
      // Now run the app in the same zone
      runApp(
        ProviderScope(
          child: ErrorBoundary(
            child: const MyApp(),
          ),
        ),
      );
    },
    (error, stack) {
      // Handle refresh token errors gracefully - don't show to users
      // These occur when Supabase tries to recover a session with an invalid refresh token
      if (error is AuthException) {
        final errorMessage = error.message.toLowerCase();
        if (errorMessage.contains('refresh_token_not_found') ||
            errorMessage.contains('refresh token not found') ||
            errorMessage.contains('invalid refresh token')) {
          // Silently clear invalid session - this is expected behavior
          LoggingService.info('Invalid refresh token detected, clearing session silently');
          try {
            if (SupabaseService.isInitialized) {
              SupabaseService.client.auth.signOut();
              LoggingService.info('✅ Invalid session cleared');
            }
          } catch (e) {
            // Ignore errors during cleanup - session may already be cleared
            LoggingService.info('Note: Session cleanup (may already be cleared): $e');
          }
          // Don't report to Crashlytics or show to user - this is expected
          return;
        }
      }
      
      // Report other async errors to Crashlytics
        CrashReportingService.recordError(error, stack, fatal: true);
        LoggingService.error(
          'Unhandled async error',
          error: error,
          stackTrace: stack,
          fatal: true,
        );
    },
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  // Global navigator key for navigation from anywhere
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Restaurant Coupons',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      
      // Initial route depends on auth state
      home: const AuthChecker(),
      
      // Routes
      routes: {
        '/login': (context) => const LoginScreen(),
        '/signup': (context) => const SignupScreen(),
        '/home': (context) => const HomeScreen(),
        '/privacy-policy': (context) => const PrivacyPolicyScreen(),
        '/terms-of-service': (context) => const TermsOfServiceScreen(),
        '/help-support': (context) => const HelpSupportScreen(),
      },
      
      // Handle dynamic routes with arguments
      onGenerateRoute: (settings) {
        if (settings.name == '/coupon-details') {
          // Accept both String (coupon ID) and CouponDisplayItem
          final args = settings.arguments;
          if (args is String) {
            return MaterialPageRoute(
              builder: (context) => CouponDetailsScreen(couponId: args),
            );
          } else if (args is CouponDisplayItem) {
            // For CouponDisplayItem, pass it to the screen
            return MaterialPageRoute(
              builder: (context) => CouponDetailsScreen.fromDisplayItem(displayItem: args),
            );
          }
        } else if (settings.name == '/restaurant-details') {
          final restaurantId = settings.arguments as String;
          return MaterialPageRoute(
            builder: (context) => RestaurantDetailsScreen(restaurantId: restaurantId),
          );
        }
        return null;
      },
    );
  }
}

class AuthChecker extends ConsumerWidget {
  const AuthChecker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Check if Supabase is initialized first - show service unavailable screen if not
    if (!SupabaseService.isInitialized) {
      debugPrint('❌ [AUTH_CHECKER] Supabase not initialized - showing ServiceUnavailableScreen');
      return const ServiceUnavailableScreen();
    }

    final authState = ref.watch(authStateProvider);
    final userProfileAsync = ref.watch(currentUserProfileProvider);

    debugPrint('🔄 [AUTH_CHECKER] Rebuilding - authState.hasValue: ${authState.hasValue}, hasError: ${authState.hasError}');

    // Listen to auth state changes and invalidate saved providers when user signs out/in
    ref.listen(authStateProvider, (previous, next) {
      next.whenData((currentState) {
        final previousUserId = previous?.value?.session?.user.id;
        final currentUserId = currentState.session?.user.id;
        
        // Update Crashlytics user identifier when auth state changes
        if (currentUserId != null) {
          // User signed in
          CrashReportingService.setUser(currentUserId);
        } else if (previousUserId != null && currentUserId == null) {
          // User signed out
          CrashReportingService.clearUser();
        }
        
        // If user signed out (session became null) or user ID changed (different user signed in)
        if (currentState.session == null || 
            (previousUserId != null && currentUserId != null && previousUserId != currentUserId)) {
          debugPrint('🔄 [AUTH_CHECKER] User changed - clearing saved providers cache');
          debugPrint('   Previous user: ${previousUserId ?? "null"}');
          debugPrint('   Current user: ${currentUserId ?? "null"}');
          
          // Invalidate saved providers to clear cached bookmark states
          ref.invalidate(savedCouponsProvider);
          ref.invalidate(savedRestaurantsProvider);
          // Invalidate family providers to clear all cached bookmark states for individual coupons/restaurants
          ref.invalidate(isCouponSavedProvider);
          ref.invalidate(isRestaurantSavedProvider);
          debugPrint('✅ [AUTH_CHECKER] Saved providers cache cleared (including family providers)');
        }
      });
    });

    return authState.when(
      data: (state) {
        debugPrint('🔄 [AUTH_CHECKER] Data state - session: ${state.session?.user.id ?? "null"}');
        
        // Fallback: Check current session directly if stream state is null but user might be signed in
        // This handles cases where OAuth completes but stream hasn't updated yet
        final currentSession = state.session ?? SupabaseService.client.auth.currentSession;
        
        // Check if user is authenticated
        if (currentSession != null) {
          debugPrint('🔐 User authenticated: ${currentSession.user.id}');
          
          // Check user type and route accordingly
          return userProfileAsync.when(
            data: (profile) {
              if (profile == null) {
                // Profile doesn't exist - show error with retry
                debugPrint('❌ Profile is null for user: ${currentSession.user.id}');
                return Scaffold(
                  body: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.person_off, size: 64, color: Colors.orange),
                          const SizedBox(height: 24),
                          Text(
                            'Profile Not Found',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Your user profile could not be loaded. This may happen if the profile was not created during signup.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: () async {
                              // Sign out and redirect to login
                              await SupabaseService.signOut();
                            },
                            icon: const Icon(Icons.logout),
                            label: const Text('Sign Out'),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () {
                              // Refresh profile
                              ref.invalidate(currentUserProfileProvider);
                            },
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              
              debugPrint('✅ Profile loaded successfully');
              debugPrint('   - Email: ${profile.email}');
              debugPrint('   - User Type: ${profile.userType.value}');
              debugPrint('   - UserType enum: ${profile.userType}');
              debugPrint('   - Is Restaurant? ${profile.userType == UserType.restaurant}');
              debugPrint('   - Terms Version: ${profile.termsVersion ?? "null"}');
              debugPrint('   - Current Terms Version: ${TermsService.currentVersion}');
              
              // Check if user has approved the current version of terms
              final hasApprovedCurrentTerms = profile.termsVersion == TermsService.currentVersion && 
                                              profile.termsApprovedAt != null;
              
              if (!hasApprovedCurrentTerms) {
                debugPrint('⚠️ User has not approved current terms version');
                debugPrint('   Stored version: ${profile.termsVersion ?? "null"}');
                debugPrint('   Current version: ${TermsService.currentVersion}');
                
                // Show Terms approval screen - this will be handled by a separate widget
                return TermsCheckScreen(
                  profile: profile,
                  onTermsApproved: () {
                    // Invalidate profile to refresh and check again
                    ref.invalidate(currentUserProfileProvider);
                  },
                );
              }
              
              // Route based on user type
              if (profile.userType == UserType.restaurant) {
                debugPrint('🏢 ✅ ROUTING TO RESTAURANT DASHBOARD');
                return const RestaurantDashboardScreen();
              } else {
                debugPrint('🏠 ✅ ROUTING TO HOME SCREEN (User Account)');
                return const HomeScreen();
              }
            },
            loading: () {
              debugPrint('⏳ Loading user profile...');
              return const Scaffold(
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Loading your profile...'),
                    ],
                  ),
                ),
              );
            },
            error: (error, stack) {
              // If profile fetch fails, show error
              debugPrint('❌ Error loading user profile: $error');
              debugPrint('Stack trace: $stack');
              return Scaffold(
                body: NetworkAwareErrorWidget(
                  error: error,
                  customTitle: 'Error Loading Profile',
                  onRetry: () {
                    ref.invalidate(currentUserProfileProvider);
                  },
                ),
              );
            },
          );
        } else {
          debugPrint('🔓 [AUTH_CHECKER] User not authenticated, showing login');
          return const LoginScreen();
        }
      },
      loading: () {
        debugPrint('⏳ [AUTH_CHECKER] Loading state - showing CircularProgressIndicator');
        return const Scaffold(
          body: Center(
            child: CircularProgressIndicator(),
          ),
        );
      },
      error: (error, stack) {
        debugPrint('❌ Auth state error: $error');
        
        // Handle refresh token errors gracefully - don't show to users
        if (error is AuthException) {
          final errorMessage = error.message.toLowerCase();
          if (errorMessage.contains('refresh_token_not_found') ||
              errorMessage.contains('refresh token not found') ||
              errorMessage.contains('invalid refresh token')) {
            // Silently clear invalid session and redirect to login
            debugPrint('⚠️ Invalid refresh token in auth state, redirecting to login');
            try {
              if (SupabaseService.isInitialized) {
                SupabaseService.client.auth.signOut();
              }
            } catch (e) {
              // Ignore cleanup errors
              debugPrint('Note: Error during session cleanup: $e');
            }
            // Redirect to login without showing error
            return const LoginScreen();
          }
        }
        
        // For other errors, show user-friendly message
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.orange),
                const SizedBox(height: 16),
                  Text(
                    ErrorMessageHelper.getUserFriendlyMessage(error, 'loading authentication'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                  onPressed: () {
                    // Retry initialization or go to login
                    Navigator.pushReplacementNamed(context, '/login');
                  },
                    icon: const Icon(Icons.login),
                    label: const Text('Go to Login'),
                ),
              ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Screen that checks and enforces Terms of Service acceptance
/// Shown when user's stored terms version doesn't match current app version
class TermsCheckScreen extends ConsumerStatefulWidget {
  final dynamic profile; // UserProfile
  final VoidCallback onTermsApproved;

  const TermsCheckScreen({
    super.key,
    required this.profile,
    required this.onTermsApproved,
  });

  @override
  ConsumerState<TermsCheckScreen> createState() => _TermsCheckScreenState();
}

class _TermsCheckScreenState extends ConsumerState<TermsCheckScreen> {
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    // Automatically show terms dialog when screen loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showTermsDialog();
    });
  }

  Future<void> _showTermsDialog() async {
    if (_isChecking) return;
    
    setState(() => _isChecking = true);
    
    try {
      final approved = await TermsApprovalDialog.show(
        context,
        isRequired: true,
        title: widget.profile.termsVersion == null
            ? 'Accept Terms of Service'
            : 'Terms of Service Updated',
        message: widget.profile.termsVersion == null
            ? 'Please accept our Terms of Service to continue using the app.'
            : 'Our Terms of Service have been updated. Please review and accept the new terms to continue.',
      );
      
      if (approved) {
        // Terms approved - callback will trigger profile refresh
        if (mounted) {
          widget.onTermsApproved();
        }
      } else {
        // User didn't approve - sign them out
        if (mounted) {
          await SupabaseService.signOut();
          if (mounted) {
            Navigator.of(context).pushReplacementNamed('/login');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'initializing app');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.description_outlined,
                  size: 80,
                  color: Colors.blue,
                ),
                const SizedBox(height: 32),
                Text(
                  widget.profile.termsVersion == null
                      ? 'Terms of Service Required'
                      : 'Terms of Service Updated',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  widget.profile.termsVersion == null
                      ? 'Please accept our Terms of Service to continue using the app.'
                      : 'Our Terms of Service have been updated. Please review and accept the new terms to continue using the app.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Colors.grey.shade600,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                if (_isChecking)
                  const CircularProgressIndicator()
                else
                  FilledButton.icon(
                    onPressed: _showTermsDialog,
                    icon: const Icon(Icons.description),
                    label: const Text('Review Terms of Service'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

