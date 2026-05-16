import 'package:flutter_stripe/flutter_stripe.dart';
import '../../core/constants/app_constants.dart';
import '../shared/logging_service.dart';
import '../shared/supabase_service.dart';

/// StripeService - Handles Stripe operations via Supabase Edge Functions
/// All operations requiring secret key are handled server-side for security
class StripeService {
  static String get publishableKey => AppConstants.stripePublishableKey;
  static bool _isInitialized = false;

  // Initialize Stripe (call this in main.dart)
  // Non-blocking: errors are logged but don't prevent app startup
  static Future<void> initialize() async {
    if (_isInitialized) {
      return; // Already initialized
    }
    
    try {
      Stripe.publishableKey = publishableKey;
      await Stripe.instance.applySettings();
      _isInitialized = true;
      LoggingService.info('Stripe initialized successfully');
    } catch (e) {
      // Log error but don't block - app can continue without Stripe
      // Payment features will simply be unavailable
      LoggingService.warning(
        'Stripe initialization failed - payment features will be unavailable',
        e,
      );
      // Don't rethrow - let app continue without blocking main thread
      // Payment features will be unavailable but app will still work
    }
  }

  // Ensure Stripe is initialized before use (lazy initialization)
  // This allows the app to start even if Stripe fails initially
  static Future<void> ensureInitialized() async {
    if (!_isInitialized) {
      await initialize();
    }
  }

  // Create Payment Intent for subscription (via Edge Function)
  // Note: This is not currently used, subscriptions are created directly
  static Future<Map<String, dynamic>> createPaymentIntentForSubscription({
    required String customerId,
    required String priceId,
    Map<String, String>? metadata,
  }) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'create_payment_intent',
          'data': {
            'customerId': customerId,
            'priceId': priceId,
            'metadata': metadata,
          },
        },
      );

      if (response.status != 200) {
        throw Exception('Failed to create payment intent: ${response.data}');
      }

      return response.data as Map<String, dynamic>;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create payment intent',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Present Payment Sheet for subscription
  // Note: Payment sheet must be initialized with initPaymentSheet first
  static Future<void> presentPaymentSheet() async {
    try {
      await Stripe.instance.presentPaymentSheet();
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to present payment sheet',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Create Setup Intent for saving payment method (for subscriptions)
  static Future<Map<String, dynamic>> createSetupIntent({
    required String customerId,
    Map<String, String>? metadata,
  }) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'create_setup_intent',
          'data': {
            'customerId': customerId,
            'metadata': metadata,
          },
        },
      );

      if (response.status != 200) {
        throw Exception('Failed to create setup intent: ${response.data}');
      }

      return response.data as Map<String, dynamic>;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create setup intent',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Create a Stripe customer (via Edge Function)
  static Future<Map<String, dynamic>> createCustomer({
    required String email,
    String? name,
    String? phone,
    Map<String, String>? metadata,
  }) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'create_customer',
          'data': {
        'email': email,
            'name': name,
            'phone': phone,
            'metadata': metadata,
          },
        },
      );

      if (response.status != 200) {
        final errorData = response.data as Map<String, dynamic>?;
        throw Exception(errorData?['error'] ?? 'Failed to create customer');
      }

      return response.data as Map<String, dynamic>;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create Stripe customer',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Create a subscription (via Edge Function)
  static Future<Map<String, dynamic>> createSubscription({
    required String customerId,
    required String priceId,
    Map<String, String>? metadata,
  }) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'create_subscription',
          'data': {
            'customerId': customerId,
            'priceId': priceId,
            'metadata': metadata,
          },
        },
      );

      if (response.status != 200) {
        final errorData = response.data as Map<String, dynamic>?;
        throw Exception(errorData?['error'] ?? 'Failed to create subscription');
      }

      return response.data as Map<String, dynamic>;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create Stripe subscription',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Add an addon to a subscription (via Edge Function)
  // Note: This requires adding 'add_subscription_item' action to stripe-operations Edge Function
  static Future<Map<String, dynamic>> addSubscriptionItem({
    required String subscriptionId,
    required String priceId,
    int? quantity,
    String? prorationBehavior,
  }) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'add_subscription_item',
          'data': {
            'subscriptionId': subscriptionId,
            'priceId': priceId,
            'quantity': quantity,
            'prorationBehavior': prorationBehavior ?? 'always_invoice',
          },
        },
      );

      if (response.status != 200) {
        final errorData = response.data as Map<String, dynamic>?;
        final errorMessage = errorData?['error'] ?? 'Failed to add subscription item';
        LoggingService.error('Stripe operations function returned error', error: Exception(errorMessage));
        throw Exception(errorMessage);
      }

      final result = response.data as Map<String, dynamic>?;
      if (result == null || result.isEmpty) {
        throw Exception('Invalid response from Stripe operations');
      }

      return result;
    } catch (e) {
      LoggingService.error('Failed to add subscription item', error: e);
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> removeSubscriptionItem({
    required String itemId,
    required String subscriptionId,
    bool cancelAtPeriodEnd = true,
  }) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'remove_subscription_item',
          'data': {
            'itemId': itemId,
            'subscriptionId': subscriptionId,
            'cancelAtPeriodEnd': cancelAtPeriodEnd,
          },
        },
      );

      if (response.status != 200) {
        final errorData = response.data as Map<String, dynamic>?;
        final errorMessage = errorData?['error'] ?? 'Failed to remove subscription item';
        LoggingService.error('Stripe operations function returned error', error: Exception(errorMessage));
        throw Exception(errorMessage);
      }

      final result = response.data as Map<String, dynamic>?;
      if (result == null || result.isEmpty) {
        throw Exception('Invalid response from Stripe operations');
      }

      return result;
    } catch (e) {
      LoggingService.error('Failed to remove subscription item', error: e);
      rethrow;
    }
  }

  // Update subscription (upgrade/downgrade) (via Edge Function)
  static Future<Map<String, dynamic>> updateSubscription({
    required String subscriptionId,
    String? newPriceId,
    bool? cancelAtPeriodEnd,
    Map<String, String>? metadata,
    bool? isDowngrade,
    bool? scheduleAtPeriodEnd,
    String? prorationBehavior,
  }) async {
    try {
      // Get current subscription to find item ID if needed
      String? itemId;
      if (newPriceId != null) {
        try {
          final subscription = await getSubscription(subscriptionId);
          if (subscription['items'] != null) {
            final items = subscription['items']['data'] as List;
            if (items.isNotEmpty) {
              itemId = items[0]['id'] as String;
            } else {
              throw Exception('Subscription has no items');
            }
          } else {
            throw Exception('Subscription items not found');
          }
        } catch (e) {
          LoggingService.error(
            'Failed to get subscription items for update',
            error: e,
          );
          rethrow;
        }
      }

      if (newPriceId != null && itemId == null) {
        throw Exception('Could not find subscription item ID. Please try again.');
      }

      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'update_subscription',
          'data': {
            'subscriptionId': subscriptionId,
            'newPriceId': newPriceId,
            'itemId': itemId,
            'cancelAtPeriodEnd': cancelAtPeriodEnd,
            'metadata': metadata,
            'isDowngrade': isDowngrade,
            'scheduleAtPeriodEnd': scheduleAtPeriodEnd,
            'prorationBehavior': prorationBehavior,
          },
        },
      );

      if (response.status != 200) {
        final errorData = response.data as Map<String, dynamic>?;
        final errorMessage = errorData?['error'] ?? 'Failed to update subscription';
        LoggingService.error(
          'Stripe operations function returned error',
          error: Exception(errorMessage),
        );
        throw Exception(errorMessage);
      }

      final result = response.data as Map<String, dynamic>?;
      if (result == null || result.isEmpty) {
        throw Exception('Invalid response from Stripe operations');
      }

      return result;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to update Stripe subscription',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Cancel subscription (via Edge Function)
  static Future<Map<String, dynamic>> cancelSubscription({
    required String subscriptionId,
    bool cancelAtPeriodEnd = true,
  }) async {
    try {
      // Cancel by updating subscription with cancel_at_period_end
      return await updateSubscription(
        subscriptionId: subscriptionId,
        cancelAtPeriodEnd: cancelAtPeriodEnd,
      );
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to cancel Stripe subscription',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Retrieve subscription (via Edge Function)
  static Future<Map<String, dynamic>> getSubscription(String subscriptionId) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'stripe-operations',
        body: {
          'action': 'get_subscription',
          'data': {
            'subscriptionId': subscriptionId,
          },
        },
      );

      if (response.status != 200) {
        final errorData = response.data as Map<String, dynamic>?;
        throw Exception(errorData?['error'] ?? 'Failed to get subscription');
      }

      return response.data as Map<String, dynamic>;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to retrieve Stripe subscription',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

}

