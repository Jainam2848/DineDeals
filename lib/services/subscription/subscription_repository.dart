import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/subscription.dart';
import '../shared/supabase_service.dart';
import '../shared/logging_service.dart';
import '../../utils/error_message_helper.dart';

class SubscriptionRepository {
  final SupabaseClient _client = SupabaseService.client;

  // Get active subscription for a restaurant
  Future<Subscription?> getActiveSubscription(String restaurantId) async {
    try {
      final response = await _client.rpc(
        'get_active_subscription',
        params: {'p_restaurant_id': restaurantId},
      ).maybeSingle();

      if (response == null) return null;

      return Subscription.fromJson(response);
    } catch (e, stackTrace) {
      // Handle PGRST116 error (no rows found) - this is expected when no subscription exists
      final errorString = e.toString();
      if (errorString.contains('PGRST116') || 
          errorString.contains('The result contains 0 rows') ||
          errorString.contains('Cannot coerce the result to a single JSON object')) {
        // No subscription exists - this is normal, return null
        return null;
      }
      
      LoggingService.error(
        'Failed to get active subscription',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading subscription',
      ));
    }
  }

  // Create subscription record
  Future<Subscription> createSubscription(Map<String, dynamic> data) async {
    try {
      final response = await _client
          .from('subscriptions')
          .insert(data)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Failed to create subscription: No data returned from database');
      }

      return Subscription.fromJson(response);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create subscription',
        error: e,
        stackTrace: stackTrace,
      );
      
      // Check for duplicate subscription constraint violation (Fix #1.5)
      final errorString = e.toString().toLowerCase();
      if (errorString.contains('duplicate key') || 
          errorString.contains('23505') ||
          errorString.contains('idx_subscriptions_unique_active_restaurant')) {
        throw Exception(
          'You already have an active subscription. Please manage your existing subscription instead.',
        );
      }
      
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'creating subscription',
      ));
    }
  }

  // Update subscription
  Future<Subscription> updateSubscription(
    String subscriptionId,
    Map<String, dynamic> updates,
  ) async {
    try {
      final response = await _client
          .from('subscriptions')
          .update(updates)
          .eq('id', subscriptionId)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
          Exception('Subscription not found'),
          'updating subscription',
        ));
      }

      return Subscription.fromJson(response);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to update subscription',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'updating subscription',
      ));
    }
  }

  // Get subscription by Stripe subscription ID
  Future<Subscription?> getSubscriptionByStripeId(
    String stripeSubscriptionId,
  ) async {
    try {
      final response = await _client
          .from('subscriptions')
          .select()
          .eq('stripe_subscription_id', stripeSubscriptionId)
          .maybeSingle();

      if (response == null) return null;

      return Subscription.fromJson(response);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to get subscription by Stripe ID',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading subscription',
      ));
    }
  }

  // Check coupon creation limit
  Future<CouponLimitInfo> checkCouponCreationLimit(String restaurantId) async {
    try {
      final response = await _client.rpc(
        'check_coupon_creation_limit',
        params: {'p_restaurant_id': restaurantId},
      );

      return CouponLimitInfo.fromJson(response as Map<String, dynamic>);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to check coupon creation limit',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'checking coupon limit',
      ));
    }
  }

  // Check recurring coupon creation limit
  Future<RecurringCouponLimitInfo> checkRecurringCouponLimit(
    String restaurantId,
  ) async {
    try {
      final response = await _client.rpc(
        'can_create_recurring_coupon',
        params: {'p_restaurant_id': restaurantId},
      );

      return RecurringCouponLimitInfo.fromJson(
        response as Map<String, dynamic>,
      );
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to check recurring coupon limit',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'checking recurring coupon limit',
      ));
    }
  }

  // Get subscription addons
  Future<List<SubscriptionAddon>> getSubscriptionAddons(
    String subscriptionId,
  ) async {
    try {
      final response = await _client
          .from('subscription_addons')
          .select()
          .eq('subscription_id', subscriptionId);

      return (response as List)
          .map((json) => SubscriptionAddon.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to get subscription addons',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading addons',
      ));
    }
  }

  // Create subscription addon
  Future<SubscriptionAddon> createSubscriptionAddon(
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _client
          .from('subscription_addons')
          .insert(data)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Failed to create subscription addon: No data returned from database');
      }

      return SubscriptionAddon.fromJson(response);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create subscription addon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'creating addon',
      ));
    }
  }

  // Update subscription addon
  Future<SubscriptionAddon> updateSubscriptionAddon(
    String addonId,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _client
          .from('subscription_addons')
          .update(data)
          .eq('id', addonId)
          .select()
          .single();

      return SubscriptionAddon.fromJson(response);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to update subscription addon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'updating addon',
      ));
    }
  }

  // Delete subscription addon
  Future<void> deleteSubscriptionAddon(String addonId) async {
    try {
      await _client.from('subscription_addons').delete().eq('id', addonId);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to delete subscription addon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'deleting addon',
      ));
    }
  }
}

