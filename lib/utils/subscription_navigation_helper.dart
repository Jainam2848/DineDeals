import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../features/restaurant/subscription/subscription_plans_screen.dart';

/// Helper utility for consistent subscription navigation throughout the app
class SubscriptionNavigationHelper {
  /// Navigate to subscription plans screen
  /// Automatically gets restaurant ID from provider
  static Future<void> navigateToSubscriptionPlans(
    BuildContext context,
    WidgetRef ref, {
    String? restaurantId,
  }) async {
    // Get restaurant ID if not provided
    String? finalRestaurantId = restaurantId;
    if (finalRestaurantId == null) {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      finalRestaurantId = restaurant?.id;
    }

    if (finalRestaurantId == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please create a restaurant first before subscribing.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => SubscriptionPlansScreen(
            restaurantId: finalRestaurantId,
          ),
        ),
      );
    }
  }

  /// Show subscription required dialog with navigation to plans
  static void showSubscriptionRequiredDialog(
    BuildContext context,
    WidgetRef ref, {
    String? message,
    String? restaurantId,
  }) {
    final defaultMessage = message ??
        'You need an active subscription to access this feature. Please subscribe to a plan.';

    ref.read(restaurantByOwnerProvider.future).then((restaurant) {
      final finalRestaurantId = restaurantId ?? restaurant?.id;

      if (finalRestaurantId == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please create a restaurant first before subscribing.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      if (context.mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.lock, color: Colors.orange),
                SizedBox(width: 8),
                Text('Subscription Required'),
              ],
            ),
            content: Text(defaultMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  navigateToSubscriptionPlans(context, ref, restaurantId: finalRestaurantId);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                ),
                child: const Text('View Plans'),
              ),
            ],
          ),
        );
      }
    });
  }
}

