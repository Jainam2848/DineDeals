import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/subscription/subscription_repository.dart';
import '../../models/subscription.dart';
import '../../core/providers.dart';
import '../../services/shared/logging_service.dart';
import '../../services/shared/supabase_service.dart';

// Subscription Repository Provider
final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  return SubscriptionRepository();
});

// Active subscription for current user's restaurant
final activeSubscriptionProvider = FutureProvider.autoDispose<Subscription?>((ref) async {
  final restaurantAsync = ref.watch(restaurantByOwnerProvider);
  
  return restaurantAsync.when(
    data: (restaurant) async {
      if (restaurant == null) return null;
      
      final repository = ref.watch(subscriptionRepositoryProvider);
      try {
        return await repository.getActiveSubscription(restaurant.id);
      } catch (e) {
        LoggingService.error(
          'Failed to get active subscription',
          error: e,
        );
        return null;
      }
    },
    loading: () => null,
    error: (error, stack) {
      LoggingService.error(
        'Error loading restaurant for subscription check',
        error: error,
      );
      return null;
    },
  );
});

// Subscription status info (includes grace period, expiry, etc.)
final subscriptionStatusProvider = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  final restaurantAsync = ref.watch(restaurantByOwnerProvider);
  
  return restaurantAsync.when(
    data: (restaurant) async {
      if (restaurant == null) {
        // Fix #10: Include all expected fields
        return {
          'has_active_subscription': false,
          'reason': 'no_restaurant',
          'can_perform_actions': false,
          'plan_type': null,
          'status': null,
          'expires_soon': false,
          'current_period_end': null,
          'is_past_due': false,
          'is_expired': false,
        };
      }
      
      final repository = ref.watch(subscriptionRepositoryProvider);
      try {
        // Use database function to get comprehensive status
        final response = await SupabaseService.client.rpc(
          'can_restaurant_perform_actions',
          params: {'p_restaurant_id': restaurant.id},
        );
        
        return response as Map<String, dynamic>?;
      } catch (e) {
        LoggingService.error(
          'Failed to get subscription status',
          error: e,
        );
        // Fix #10: Fallback with all expected fields to prevent null pointer exceptions
        // Check active subscription and populate all expected fields
        final subscription = await repository.getActiveSubscription(restaurant.id);
        if (subscription != null) {
          // currentPeriodEnd is required (non-nullable) in Subscription model
          final periodEnd = subscription.currentPeriodEnd;
          final now = DateTime.now();
          return {
            'has_active_subscription': true,
            'can_perform_actions': true,
            'reason': 'active',
            'plan_type': subscription.planType,
            'status': subscription.status,
            'expires_soon': periodEnd.isBefore(now.add(const Duration(days: 7))),
            'current_period_end': periodEnd.toIso8601String(),
            'is_past_due': subscription.status == 'past_due',
            'is_expired': periodEnd.isBefore(now),
          };
        } else {
          return {
            'has_active_subscription': false,
            'can_perform_actions': false,
            'reason': 'no_subscription',
            'plan_type': null,
            'status': null,
            'expires_soon': false,
            'current_period_end': null,
            'is_past_due': false,
            'is_expired': false,
          };
        }
      }
    },
    loading: () => null,
    error: (error, stack) {
      LoggingService.error(
        'Error loading restaurant for subscription status',
        error: error,
      );
      // Fix #10: Include all expected fields in error fallback
      return {
        'has_active_subscription': false,
        'can_perform_actions': false,
        'reason': 'error',
        'plan_type': null,
        'status': null,
        'expires_soon': false,
        'current_period_end': null,
        'is_past_due': false,
        'is_expired': false,
      };
    },
  );
});

// Can perform actions (simplified boolean check)
final canPerformActionsProvider = Provider.autoDispose<bool>((ref) {
  final statusAsync = ref.watch(subscriptionStatusProvider);
  
  return statusAsync.when(
    data: (status) {
      if (status == null) return false;
      return status['can_perform_actions'] as bool? ?? false;
    },
    loading: () => false,
    error: (_, __) => false,
  );
});

// Coupon creation limit info
final couponLimitInfoProvider = FutureProvider.autoDispose<CouponLimitInfo?>((ref) async {
  final restaurantAsync = ref.watch(restaurantByOwnerProvider);
  
  return restaurantAsync.when(
    data: (restaurant) async {
      if (restaurant == null) return null;
      
      final repository = ref.watch(subscriptionRepositoryProvider);
      try {
        return await repository.checkCouponCreationLimit(restaurant.id);
      } catch (e) {
        LoggingService.error(
          'Failed to get coupon limit info',
          error: e,
        );
        return null;
      }
    },
    loading: () => null,
    error: (error, stack) {
      LoggingService.error(
        'Error loading restaurant for coupon limit check',
        error: error,
      );
      return null;
    },
  );
});

// Recurring coupon limit info
final recurringCouponLimitInfoProvider = FutureProvider.autoDispose<RecurringCouponLimitInfo?>((ref) async {
  final restaurantAsync = ref.watch(restaurantByOwnerProvider);
  
  return restaurantAsync.when(
    data: (restaurant) async {
      if (restaurant == null) return null;
      
      final repository = ref.watch(subscriptionRepositoryProvider);
      try {
        return await repository.checkRecurringCouponLimit(restaurant.id);
      } catch (e) {
        LoggingService.error(
          'Failed to get recurring coupon limit info',
          error: e,
        );
        return null;
      }
    },
    loading: () => null,
    error: (error, stack) {
      LoggingService.error(
        'Error loading restaurant for recurring coupon limit check',
        error: error,
      );
      return null;
    },
  );
});

// Stream provider for real-time subscription status updates
// Fix #23: Added cancellation mechanism to prevent memory leaks
// Note: This is a simplified version - for production, consider using Supabase realtime
final subscriptionStatusStreamProvider = StreamProvider.autoDispose<Map<String, dynamic>?>((ref) async* {
  // Watch restaurant changes
  final restaurantAsync = ref.watch(restaurantByOwnerProvider);
  
  // Handle restaurant state
  if (!restaurantAsync.hasValue) {
    yield null;
    return;
  }
  
  final restaurant = restaurantAsync.value;
  if (restaurant == null) {
    // Fix #10: Include all expected fields
    yield {
      'has_active_subscription': false,
      'reason': 'no_restaurant',
      'can_perform_actions': false,
      'plan_type': null,
      'status': null,
      'expires_soon': false,
      'current_period_end': null,
      'is_past_due': false,
      'is_expired': false,
    };
    return;
  }
  
  // Fix #23: Create cancellation flag for polling loop
  bool isCancelled = false;
  
  // Fix #23: Register cleanup handler to stop polling when provider is disposed
  ref.onDispose(() {
    isCancelled = true;
  });
  
  try {
    // Poll subscription status every 30 seconds
    // Fix #23: Check cancellation flag to break loop when provider is disposed
    while (!isCancelled) {
      final response = await SupabaseService.client.rpc(
        'can_restaurant_perform_actions',
        params: {'p_restaurant_id': restaurant.id},
      );
      
      yield response as Map<String, dynamic>?;
      
      // Fix #23: Check cancellation before waiting
      if (isCancelled) break;
      
      // Wait 30 seconds before next check, but check cancellation periodically
      for (int i = 0; i < 30 && !isCancelled; i++) {
        await Future.delayed(const Duration(seconds: 1));
      }
    }
  } catch (e) {
    // Only log error if not cancelled (cancellation is expected)
    if (!isCancelled) {
    LoggingService.error(
      'Error in subscription status stream',
      error: e,
    );
    // Fix #10: Include all expected fields in error fallback
    yield {
      'has_active_subscription': false,
      'can_perform_actions': false,
      'reason': 'error',
      'plan_type': null,
      'status': null,
      'expires_soon': false,
      'current_period_end': null,
      'is_past_due': false,
      'is_expired': false,
    };
    }
  }
});

