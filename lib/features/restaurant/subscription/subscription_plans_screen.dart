import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/shared/supabase_service.dart';
import '../../../core/providers.dart';
import 'checkout_screen.dart';
import '../../../utils/error_message_helper.dart';
import '../dashboard/restaurant_dashboard_screen.dart';

class SubscriptionPlansScreen extends ConsumerStatefulWidget {
  final String? restaurantId;
  
  const SubscriptionPlansScreen({
    super.key,
    this.restaurantId,
  });

  @override
  ConsumerState<SubscriptionPlansScreen> createState() => _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends ConsumerState<SubscriptionPlansScreen> {
  bool _isLoading = false;

  Future<void> _handleSubscribe(String planType) async {
    if (_isLoading) return; // Prevent multiple clicks
    
    if (widget.restaurantId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Restaurant ID is required. Please create a restaurant first.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Check if restaurant already has an active subscription
      // Only block if they have an ACTIVE subscription - allow if expired/canceled/downgraded
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        final subscriptionStatus = await ref.read(subscriptionStatusProvider.future);
        // Only block if subscription is truly active (not expired, not canceled, not incomplete)
        if (subscriptionStatus != null && 
            subscriptionStatus['has_active_subscription'] == true &&
            subscriptionStatus['can_perform_actions'] == true &&
            subscriptionStatus['status'] != 'expired' &&
            subscriptionStatus['status'] != 'canceled' &&
            subscriptionStatus['status'] != 'incomplete' &&
            subscriptionStatus['status'] != 'incomplete_expired') {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'You already have an active subscription. '
                  'To change your plan, please go to Manage Subscription.',
                ),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 4),
                action: SnackBarAction(
                  label: 'Manage',
                  textColor: Colors.white,
                  onPressed: () {
                    // Navigate to manage subscription screen
                    Navigator.pushNamed(context, '/restaurant/subscription/manage');
                  },
                ),
              ),
            );
          }
          return;
        }
        // If subscription exists but is expired/canceled/incomplete, allow new subscription
      }

      // Get user profile for email
      final user = SupabaseService.client.auth.currentUser;
      if (user == null || user.email == null) {
        throw Exception('User not logged in');
      }

      // Navigate to checkout screen
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => CheckoutScreen(
              restaurantId: widget.restaurantId!,
              planType: planType,
              customerEmail: user.email!,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'starting subscription')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose Your Plan'),
        centerTitle: true,
        leading: Builder(
          builder: (context) {
            // Check if we can pop (i.e., if this screen was pushed)
            final canPop = Navigator.canPop(context);
            
            if (canPop) {
              return IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).pop(),
              );
            } else {
              // If shown as replacement, provide home button that navigates to dashboard
              return IconButton(
                icon: const Icon(Icons.home),
                onPressed: () {
                  // Use root navigator to ensure we can navigate even if this screen was shown as replacement
                  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (context) => const RestaurantDashboardScreen(),
                    ),
                    (route) => false,
                  );
                },
                tooltip: 'Go to Dashboard',
              );
            }
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Text(
                    'Select a subscription plan',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Choose the plan that best fits your restaurant\'s needs',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.grey.shade600,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  
                  // Basic Plan
                  _PlanCard(
                    title: 'Basic',
                    price: '\$89 CAD',
                    period: 'per month',
                    features: const [
                      '4 coupon creations per month',
                      'No recurring coupons',
                      'Standard listing',
                    ],
                    isRecommended: false,
                    isLoading: _isLoading,
                    onSubscribe: () => _handleSubscribe('basic'),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Premium Plan
                  _PlanCard(
                    title: 'Premium',
                    price: '\$149 CAD',
                    period: 'per month',
                    features: const [
                      'Unlimited coupon creations',
                      '3 recurring coupons',
                      'Featured restaurant status',
                      'Priority in search results',
                    ],
                    isRecommended: true,
                    isLoading: _isLoading,
                    onSubscribe: () => _handleSubscribe('premium'),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Add-ons Section
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add-ons',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Icon(Icons.add_circle_outline, color: Colors.blue),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Additional Recurring Coupons',
                                      style: Theme.of(context).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '\$15 CAD/month for 2 additional recurring coupon slots',
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            color: Colors.grey.shade600,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Add this after subscribing to Premium plan',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.grey.shade500,
                                  fontStyle: FontStyle.italic,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final String title;
  final String price;
  final String period;
  final List<String> features;
  final bool isRecommended;
  final bool isLoading;
  final VoidCallback onSubscribe;

  const _PlanCard({
    required this.title,
    required this.price,
    required this.period,
    required this.features,
    this.isRecommended = false,
    this.isLoading = false,
    required this.onSubscribe,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: isRecommended ? 4 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isRecommended
            ? BorderSide(color: Theme.of(context).primaryColor, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isRecommended)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).primaryColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'RECOMMENDED',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            if (isRecommended) const SizedBox(height: 12),
            Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  price,
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).primaryColor,
                      ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    period,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.grey.shade600,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ...features.map((feature) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: Colors.green,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          feature,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                )),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isLoading ? null : onSubscribe,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                  'Subscribe to $title',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

