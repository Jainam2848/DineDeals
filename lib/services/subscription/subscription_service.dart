import '../../models/subscription.dart';
import '../../core/constants/app_constants.dart';
import 'stripe_service.dart';
import 'subscription_repository.dart';
import '../shared/logging_service.dart';
import '../../utils/error_message_helper.dart';

class SubscriptionService {
  final SubscriptionRepository _repository = SubscriptionRepository();

  // Create a new subscription
  Future<Subscription> createSubscription({
    required String restaurantId,
    required String planType, // 'basic' or 'premium'
    required String customerEmail,
    String? customerName,
    String? customerPhone,
  }) async {
    try {
      // Get price ID based on plan type
      final priceId = planType == 'premium'
          ? AppConstants.stripePremiumPlanPriceId
          : AppConstants.stripeBasicPlanPriceId;

      if (priceId.isEmpty) {
        throw Exception('Stripe price ID not configured for $planType plan');
      }

      // Create or get Stripe customer
      String customerId;
      try {
        final customer = await StripeService.createCustomer(
          email: customerEmail,
          name: customerName,
          phone: customerPhone,
        );
        customerId = customer['id'] as String;
      } catch (e) {
        LoggingService.error(
          'Failed to create Stripe customer',
          error: e,
        );
        rethrow;
      }

      // Create Stripe subscription
      final stripeSubscription = await StripeService.createSubscription(
        customerId: customerId,
        priceId: priceId,
        metadata: {
          'restaurant_id': restaurantId,
          'plan_type': planType,
        },
      );

      // Save subscription to database
      final subscription = await _repository.createSubscription({
        'restaurant_id': restaurantId,
        'stripe_subscription_id': stripeSubscription['id'] as String,
        'stripe_customer_id': customerId,
        'plan_type': planType,
        'status': stripeSubscription['status'] as String,
        'current_period_start': DateTime.fromMillisecondsSinceEpoch(
          (stripeSubscription['current_period_start'] as int) * 1000,
        ).toIso8601String(),
        'current_period_end': DateTime.fromMillisecondsSinceEpoch(
          (stripeSubscription['current_period_end'] as int) * 1000,
        ).toIso8601String(),
        'cancel_at_period_end': stripeSubscription['cancel_at_period_end'] as bool? ?? false,
      });

      return subscription;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create subscription',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'creating subscription',
      ));
    }
  }

  // Upgrade or downgrade subscription
  Future<Subscription> changePlan({
    required String subscriptionId,
    required String newPlanType,
  }) async {
    try {
      // Get current subscription
      final currentSubscription = await _repository.getSubscriptionByStripeId(
        subscriptionId,
      );

      if (currentSubscription == null) {
        throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
          Exception('Subscription not found'),
          'changing subscription plan',
        ));
      }

      // Get latest subscription status from Stripe to ensure we have the most up-to-date status
      // This handles cases where the database might be out of sync
      String subscriptionStatus = currentSubscription.status;
      bool subscriptionExistsInStripe = true;
      try {
        final stripeSubscription = await StripeService.getSubscription(subscriptionId);
        subscriptionStatus = stripeSubscription['status'] as String? ?? currentSubscription.status;
      } catch (e) {
        // Check if subscription was deleted from Stripe
        final errorString = e.toString().toLowerCase();
        if (errorString.contains('no such subscription') || 
            errorString.contains('resource_missing') ||
            errorString.contains('subscription does not exist') ||
            errorString.contains('404')) {
          subscriptionExistsInStripe = false;
          LoggingService.warning('Subscription not found in Stripe (may have been deleted)', {
            'subscription_id': subscriptionId,
            'database_status': subscriptionStatus,
          });
        } else {
          // Other error - use database status
          LoggingService.warning('Could not fetch latest subscription status from Stripe, using database status', e);
        }
      }

      // Determine if this is a downgrade
      final isDowngrade = currentSubscription.planType == 'premium' && 
                          newPlanType == 'basic';
      final isUpgrade = currentSubscription.planType == 'basic' && 
                        newPlanType == 'premium';

      // Check if subscription is in a state that allows plan changes
      // For upgrades: require active subscription (can't upgrade with incomplete payment)
      // For downgrades: allow even with incomplete payment (scheduled at period end, no immediate payment needed)
      if (isUpgrade && (subscriptionStatus == 'incomplete' || subscriptionStatus == 'incomplete_expired')) {
        throw Exception(
          'Your subscription payment is incomplete. Please complete your payment setup before upgrading. '
          'You may need to update your payment method in your subscription settings.'
        );
      }
      
      // Handle case where subscription was deleted from Stripe but exists in database
      if (!subscriptionExistsInStripe) {
        // Subscription was deleted from Stripe - update database only
        LoggingService.info(
          'Subscription deleted from Stripe - updating database only',
          {
            'subscription_id': subscriptionId,
            'current_plan': currentSubscription.planType,
            'new_plan': newPlanType,
            'note': 'Stripe subscription was deleted. Updating database to reflect plan change.',
          },
        );
        
        final updateData = <String, dynamic>{
          'plan_type': newPlanType,
          'status': 'canceled', // Mark as canceled since it was deleted from Stripe
          'updated_at': DateTime.now().toIso8601String(),
        };
        
        try {
          final updatedSubscription = await _repository.updateSubscription(
            currentSubscription.id,
            updateData,
          );
          
          LoggingService.info('Database updated for deleted Stripe subscription', {
            'subscription_id': subscriptionId,
            'new_plan_type': newPlanType,
          });
          
          return updatedSubscription;
        } catch (e) {
          LoggingService.error(
            'Failed to update database for deleted Stripe subscription',
            error: e,
          );
          throw Exception('Failed to update subscription. Please try again.');
        }
      }
      
      // For downgrades with incomplete_expired status:
      // Stripe does NOT allow updating these subscriptions
      // Solution: Update database only, skip Stripe update
      // When user completes payment, they'll get the downgraded plan
      if (isDowngrade && subscriptionStatus == 'incomplete_expired') {
        LoggingService.info(
          'Downgrading incomplete_expired subscription - updating database only',
          {
            'subscription_id': subscriptionId,
            'current_plan': currentSubscription.planType,
            'new_plan': newPlanType,
            'note': 'Stripe update skipped. Database updated. When payment is completed, user will have basic plan.',
          },
        );
        
        // Update database directly without calling Stripe
        // Use actual subscription data, not metadata
        final updateData = <String, dynamic>{
          'plan_type': newPlanType,
          'status': subscriptionStatus, // Keep current status
          'updated_at': DateTime.now().toIso8601String(),
        };
        
        try {
          final updatedSubscription = await _repository.updateSubscription(
            currentSubscription.id,
            updateData,
          );
          
          LoggingService.info('Database updated for incomplete_expired downgrade', {
            'subscription_id': subscriptionId,
            'new_plan_type': newPlanType,
          });
          
          return updatedSubscription;
        } catch (e) {
          LoggingService.error(
            'Failed to update database for incomplete_expired downgrade',
            error: e,
          );
          throw Exception('Failed to update subscription. Please try again.');
        }
      }
      
      // For incomplete (not expired), log a warning but allow attempt
      // Backend will handle the actual Stripe validation
      if (isDowngrade && subscriptionStatus == 'incomplete') {
        LoggingService.warning(
          'Attempting downgrade with incomplete payment status',
          {
            'subscription_id': subscriptionId,
            'status': subscriptionStatus,
            'note': 'Stripe may reject this update. User should complete payment first.'
          },
        );
      }

      // Get new price ID
      final newPriceId = newPlanType == 'premium'
          ? AppConstants.stripePremiumPlanPriceId
          : AppConstants.stripeBasicPlanPriceId;

      if (newPriceId.isEmpty) {
        throw Exception('Stripe price ID not configured for $newPlanType plan');
      }

      LoggingService.info('Changing subscription plan', {
        'subscription_id': subscriptionId,
        'current_plan': currentSubscription.planType,
        'new_plan': newPlanType,
        'is_downgrade': isDowngrade.toString(),
        'is_upgrade': isUpgrade.toString(),
      });

      // Update Stripe subscription
      // For downgrades: schedule at period end
      // For upgrades: change immediately with proration
      Map<String, dynamic> stripeSubscription;
      try {
        stripeSubscription = await StripeService.updateSubscription(
          subscriptionId: subscriptionId,
          newPriceId: newPriceId,
          isDowngrade: isDowngrade,
          // Downgrades: always schedule at period end.
          scheduleAtPeriodEnd: isDowngrade,
          // Upgrades: we now schedule for next billing cycle as well, so no proration.
          prorationBehavior: null,
          metadata: {
            'restaurant_id': currentSubscription.restaurantId,
            'plan_type': newPlanType,
            if (isDowngrade) 'pending_downgrade': 'true',
          },
        );
      } catch (e) {
        LoggingService.error(
          'Failed to update Stripe subscription',
          error: e,
        );
        
        // Provide more specific error messages based on backend response
        String errorMessage = 'Failed to update subscription in Stripe.';
        final errorString = e.toString();
        
        if (errorString.contains('incomplete_expired') || 
            errorString.contains('You cannot update a subscription that is')) {
          errorMessage = 'Your subscription payment is incomplete and expired. Please complete your payment setup first by updating your payment method.';
        } else if (errorString.contains('incomplete') && 
                   errorString.contains('cannot update')) {
          errorMessage = 'Your subscription payment is incomplete. Please complete your payment setup first by updating your payment method.';
        } else if (errorString.contains('no attached payment source') || 
                   errorString.contains('no default payment method') ||
                   errorString.contains('default payment method')) {
          // This happens when upgrading but customer has no default payment method
          // The payment method wasn't saved when subscription was created
          errorMessage = 'Payment method not found. Please update your payment method in subscription settings, or contact support for assistance.';
        } else if (errorString.contains('unknown parameter: subscription')) {
          errorMessage = 'Subscription is being processed. Please wait a moment and try again.';
        } else if (errorString.contains('already has a schedule')) {
          errorMessage = 'Subscription change is already scheduled. Please wait for it to complete.';
        } else if (errorString.contains('incomplete')) {
          errorMessage = 'Your subscription payment needs to be completed first. Please update your payment method.';
        }
        
        throw Exception(errorMessage);
      }

      // Verify Stripe response
      if (stripeSubscription.isEmpty) {
        throw Exception('Invalid response from Stripe. Please try again.');
      }

      // For downgrades, verify schedule was created
      if (isDowngrade) {
        final scheduleId = stripeSubscription['schedule_id'];
        if (scheduleId == null) {
          LoggingService.warning(
            'Subscription schedule ID not returned from Stripe',
            null,
          );
          // Don't fail - schedule might still be created, webhook will handle it
        } else {
          LoggingService.info('Subscription schedule created', {
            'schedule_id': scheduleId,
            'schedule_status': stripeSubscription['schedule_status'],
          });
        }
      }

      // Update database
      // For downgrades scheduled at period end, don't change plan_type yet
      // The plan_type will be updated by webhook when the subscription schedule takes effect
      final updateData = <String, dynamic>{
          'status': stripeSubscription['status'] as String? ?? currentSubscription.status,
          'current_period_start': DateTime.fromMillisecondsSinceEpoch(
            (stripeSubscription['current_period_start'] as int? ?? 
             DateTime.now().millisecondsSinceEpoch ~/ 1000) * 1000,
          ).toIso8601String(),
          'current_period_end': DateTime.fromMillisecondsSinceEpoch(
            (stripeSubscription['current_period_end'] as int? ?? 
             DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch ~/ 1000) * 1000,
          ).toIso8601String(),
      };

      if (isDowngrade) {
        // Check if the downgrade was applied immediately (fallback approach)
        final scheduleStatus = stripeSubscription['schedule_status'] as String?;
        final wasAppliedImmediately = scheduleStatus == 'immediate_change';
        
        if (wasAppliedImmediately) {
          // Downgrade was applied immediately (fallback), update plan_type now
          // The price was changed in Stripe, so we update the database to match
          // User keeps current billing period, but features will downgrade now
          updateData['plan_type'] = newPlanType;
          LoggingService.info('Downgrade applied immediately (fallback)', {
            'subscription_id': subscriptionId,
            'new_plan': newPlanType,
            'note': stripeSubscription['note'],
          });
        } else {
          // For scheduled downgrades, keep current plan_type in database
          // This ensures premium features remain active until period end
          // Stripe subscription schedule will change the plan at period end
          // Webhook will update plan_type when subscription.updated fires at period end
          // Database triggers will then deactivate premium features (recurring coupons, featured status)
          // IMPORTANT: Features stay active until current_period_end, then downgrade takes effect
          LoggingService.info('Downgrade scheduled at period end', {
            'subscription_id': subscriptionId,
            'current_plan': currentSubscription.planType,
            'scheduled_plan': newPlanType,
            'period_end': updateData['current_period_end'],
            'schedule_id': stripeSubscription['schedule_id'],
            'note': 'Premium features will remain active until period end',
          });
        }
      } else {
        // For upgrades, change immediately
        updateData['plan_type'] = newPlanType;
        LoggingService.info('Upgrade applied immediately', {
          'subscription_id': subscriptionId,
          'new_plan': newPlanType,
        });
      }

      try {
        final updatedSubscription = await _repository.updateSubscription(
          currentSubscription.id,
          updateData,
        );

        return updatedSubscription;
      } catch (e) {
        LoggingService.error(
          'Failed to update subscription in database',
          error: e,
        );
        // Even if database update fails, Stripe was updated
        // Return the subscription with updated data from Stripe
        throw Exception(
          'Subscription was updated in Stripe but failed to update in database. '
          'The change will be synced automatically. Please refresh the page.'
        );
      }
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to change subscription plan',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'changing subscription plan',
      ));
    }
  }

  // Cancel subscription
  Future<Subscription> cancelSubscription({
    required String subscriptionId,
    bool cancelAtPeriodEnd = true,
  }) async {
    try {
      // Get current subscription
      final currentSubscription = await _repository.getSubscriptionByStripeId(
        subscriptionId,
      );

      if (currentSubscription == null) {
        throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
          Exception('Subscription not found'),
          'changing subscription plan',
        ));
      }

      // Get latest subscription status from Stripe
      String subscriptionStatus = currentSubscription.status;
      bool subscriptionExistsInStripe = true;
      try {
        final stripeSubscription = await StripeService.getSubscription(subscriptionId);
        subscriptionStatus = stripeSubscription['status'] as String? ?? currentSubscription.status;
      } catch (e) {
        // Check if subscription was deleted from Stripe
        final errorString = e.toString().toLowerCase();
        if (errorString.contains('no such subscription') || 
            errorString.contains('resource_missing') ||
            errorString.contains('subscription does not exist') ||
            errorString.contains('404')) {
          subscriptionExistsInStripe = false;
          LoggingService.warning('Subscription not found in Stripe (may have been deleted)', {
            'subscription_id': subscriptionId,
          });
        } else {
          // Other error - use database status
          LoggingService.warning('Could not fetch latest subscription status from Stripe, using database status', e);
        }
      }

      // Handle incomplete_expired or deleted subscriptions - update database only
      if (subscriptionStatus == 'incomplete_expired' || !subscriptionExistsInStripe) {
        LoggingService.info(
          'Canceling incomplete_expired or deleted subscription - updating database only',
          {
            'subscription_id': subscriptionId,
            'status': subscriptionStatus,
            'exists_in_stripe': subscriptionExistsInStripe,
          },
        );
        
        // Update database directly without calling Stripe
        final updatedSubscription = await _repository.updateSubscription(
          currentSubscription.id,
          {
            'status': 'canceled',
            'cancel_at_period_end': false,
            'canceled_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          },
        );
        
        return updatedSubscription;
      }

      // For active subscriptions, cancel in Stripe
      final stripeSubscription = await StripeService.cancelSubscription(
        subscriptionId: subscriptionId,
        cancelAtPeriodEnd: cancelAtPeriodEnd,
      );

      // CRITICAL FIX: When cancelAtPeriodEnd is true, keep status as 'active'
      // Premium features should remain available until period end
      // Stripe keeps the subscription as 'active' until period end when cancel_at_period_end is true
      final stripeStatus = stripeSubscription['status'] as String?;
      String finalStatus;
      
      if (cancelAtPeriodEnd) {
        // Keep status as 'active' to ensure premium features remain available
        // The subscription will be marked as 'canceled' by webhook when period actually ends
        finalStatus = 'active';
        LoggingService.info('Subscription canceled at period end - keeping status as active until period end', {
          'subscription_id': subscriptionId,
          'stripe_status': stripeStatus,
          'database_status': finalStatus,
          'current_period_end': currentSubscription.currentPeriodEnd.toIso8601String(),
        });
      } else {
        // Immediate cancellation - use Stripe's status
        finalStatus = stripeStatus ?? 'canceled';
        LoggingService.info('Subscription canceled immediately', {
          'subscription_id': subscriptionId,
          'stripe_status': stripeStatus,
          'database_status': finalStatus,
        });
      }

      // Update database
      final updatedSubscription = await _repository.updateSubscription(
        currentSubscription.id,
        {
          'status': finalStatus,
          'cancel_at_period_end': cancelAtPeriodEnd,
          if (cancelAtPeriodEnd == false)
            'canceled_at': DateTime.now().toIso8601String(),
        },
      );

      return updatedSubscription;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to cancel subscription',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'canceling subscription',
      ));
    }
  }

  // Add recurring coupons addon
  Future<SubscriptionAddon> addRecurringCouponsAddon({
    required String subscriptionId,
  }) async {
    try {
      // Get current subscription
      final currentSubscription = await _repository.getSubscriptionByStripeId(
        subscriptionId,
      );

      if (currentSubscription == null) {
        throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
          Exception('Subscription not found'),
          'adding recurring coupons addon',
        ));
      }

      // Validate subscription status - must be active or trialing
      if (currentSubscription.status != 'active' && 
          currentSubscription.status != 'trialing') {
        throw Exception(
          'Cannot add addon: Subscription must be active or trialing. '
          'Current status: ${currentSubscription.status}',
        );
      }

      // Verify subscription exists in Stripe
      try {
        final stripeSubscription = await StripeService.getSubscription(subscriptionId);
        final stripeStatus = stripeSubscription['status'] as String?;
        if (stripeStatus != 'active' && stripeStatus != 'trialing') {
          throw Exception(
            'Cannot add addon: Subscription status in Stripe is $stripeStatus. '
            'Subscription must be active or trialing.',
          );
        }
      } catch (e) {
        final errorString = e.toString().toLowerCase();
        if (errorString.contains('not found') || 
            errorString.contains('no such subscription') ||
            errorString.contains('resource_missing')) {
          throw Exception('Subscription not found in Stripe. Please contact support.');
        }
        rethrow;
      }

      // Check if addon already exists (excluding those scheduled for cancellation)
      final existingAddons = await _repository.getSubscriptionAddons(
        currentSubscription.id,
      );
      final hasActiveAddon = existingAddons.any(
        (addon) => addon.addonType == 'recurring_coupons' && 
                   !addon.cancelAtPeriodEnd,
      );

      if (hasActiveAddon) {
        throw Exception(
          'You already have an active recurring coupons addon. '
          'Please cancel the existing addon before adding a new one.',
        );
      }

      // Get addon price ID
      final addonPriceId = AppConstants.stripeRecurringCouponsAddonPriceId;
      if (addonPriceId.isEmpty) {
        throw Exception('Stripe addon price ID not configured');
      }

      // Add to Stripe subscription
      Map<String, dynamic> stripeItem;
      try {
        stripeItem = await StripeService.addSubscriptionItem(
          subscriptionId: subscriptionId,
          priceId: addonPriceId,
          quantity: 2,
        );
      } catch (e) {
        // If Stripe operation fails, don't create database record
        LoggingService.error(
          'Failed to add subscription item to Stripe',
          error: e,
        );
        rethrow;
      }

      // Save to database
      SubscriptionAddon addon;
      try {
        addon = await _repository.createSubscriptionAddon({
          'subscription_id': currentSubscription.id,
          'addon_type': 'recurring_coupons',
          'quantity': 2,
          'stripe_subscription_item_id': stripeItem['id'] as String,
        });
      } catch (e) {
        // If database save fails, try to remove from Stripe to keep in sync
        LoggingService.error(
          'Failed to save addon to database, attempting to remove from Stripe',
          error: e,
        );
        try {
          await StripeService.removeSubscriptionItem(
            itemId: stripeItem['id'] as String,
            subscriptionId: subscriptionId,
            cancelAtPeriodEnd: false, // Remove immediately since DB save failed
          );
        } catch (rollbackError) {
          LoggingService.error(
            'Failed to rollback Stripe item after database error',
            error: rollbackError,
          );
        }
        rethrow;
      }

      return addon;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to add recurring coupons addon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'adding addon',
      ));
    }
  }

  // Remove recurring coupons addon (cancel at period end, similar to subscription cancellation)
  Future<void> removeRecurringCouponsAddon({
    required String addonId,
    required String stripeItemId,
    required String subscriptionId,
    bool cancelAtPeriodEnd = true,
  }) async {
    try {
      // Get current subscription to verify it exists
      final currentSubscription = await _repository.getSubscriptionByStripeId(
        subscriptionId,
      );

      if (currentSubscription == null) {
        throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
          Exception('Subscription not found'),
          'removing addon',
        ));
      }

      // Remove from Stripe (schedule deletion at period end or delete immediately)
      await StripeService.removeSubscriptionItem(
        itemId: stripeItemId,
        subscriptionId: subscriptionId,
        cancelAtPeriodEnd: cancelAtPeriodEnd,
      );

      if (cancelAtPeriodEnd) {
        // Mark addon as scheduled for cancellation in database
        // Don't delete yet - webhook will handle it at period end
        await _repository.updateSubscriptionAddon(addonId, {
          'cancel_at_period_end': true,
          'updated_at': DateTime.now().toIso8601String(),
        });
        
        LoggingService.info('Addon scheduled for removal at period end', {
          'addon_id': addonId,
          'stripe_item_id': stripeItemId,
          'subscription_id': subscriptionId,
        });
      } else {
        // Delete immediately
        await _repository.deleteSubscriptionAddon(addonId);
        
        LoggingService.info('Addon removed immediately', {
          'addon_id': addonId,
          'stripe_item_id': stripeItemId,
        });
      }
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to remove recurring coupons addon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'removing addon',
      ));
    }
  }

  // Get subscription with limits info
  Future<Map<String, dynamic>> getSubscriptionWithLimits(
    String restaurantId,
  ) async {
    try {
      final subscription = await _repository.getActiveSubscription(restaurantId);
      final couponLimit = await _repository.checkCouponCreationLimit(restaurantId);
      final recurringLimit = await _repository.checkRecurringCouponLimit(restaurantId);

      return {
        'subscription': subscription,
        'coupon_limit': couponLimit,
        'recurring_limit': recurringLimit,
      };
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to get subscription with limits',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading subscription info',
      ));
    }
  }
}

