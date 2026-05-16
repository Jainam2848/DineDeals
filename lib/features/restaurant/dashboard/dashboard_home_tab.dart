import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../services/subscription/subscription_service.dart';
import '../../../models/subscription.dart';
import 'create_coupon_screen.dart';
import 'analytics_screen.dart';
import '../subscription/subscription_status_screen.dart';
import '../../../utils/subscription_navigation_helper.dart';

class DashboardHomeTab extends ConsumerWidget {
  const DashboardHomeTab({super.key});

  void _showSubscriptionRequiredDialog(BuildContext context, WidgetRef ref) {
    SubscriptionNavigationHelper.showSubscriptionRequiredDialog(
      context,
      ref,
      message: 'You need an active subscription to create coupons. Please subscribe to a plan to start creating and managing coupons.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canPerformActions = ref.watch(canPerformActionsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(restaurantDashboardStatsProvider);
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            // Welcome Section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome back!',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Manage your restaurant and coupons from here',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.grey.shade600,
                          ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            
            // Subscription Status Card
            _SubscriptionStatusCard(),
            const SizedBox(height: 16),
            
            // Analytics Card (Premium Only)
            _AnalyticsCard(),
            const SizedBox(height: 16),
            
            // Quick Actions
            Text(
              'Quick Actions',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuickActionCard(
                    icon: canPerformActions ? Icons.add_circle_outline : Icons.lock,
                    title: canPerformActions ? 'Create Coupon' : 'Subscribe',
                    color: canPerformActions ? const Color(0xFFFF6B35) : Colors.orange,
                    onTap: () {
                      if (canPerformActions) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const CreateCouponScreen(),
                          ),
                        );
                      } else {
                        _showSubscriptionRequiredDialog(context, ref);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickActionCard(
                    icon: Icons.edit_outlined,
                    title: 'Edit Restaurant',
                    color: Colors.green,
                    onTap: () {
                      // Navigate to restaurant info tab (index 2)
                      ref.read(restaurantDashboardTabProvider.notifier).navigateToTab(2);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SubscriptionStatusCard extends ConsumerStatefulWidget {
  const _SubscriptionStatusCard();

  @override
  ConsumerState<_SubscriptionStatusCard> createState() => _SubscriptionStatusCardState();
}

class _SubscriptionStatusCardState extends ConsumerState<_SubscriptionStatusCard> {
  final SubscriptionService _subscriptionService = SubscriptionService();
  bool _isLoading = true;
  Map<String, dynamic>? _subscriptionData;
  int _totalCouponsCount = 0;

  @override
  void initState() {
    super.initState();
    _loadSubscriptionData();
  }

  Future<void> _loadSubscriptionData() async {
    setState(() => _isLoading = true);
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        final data = await _subscriptionService.getSubscriptionWithLimits(restaurant.id);
        
        // For premium customers, fetch actual coupon count
        final subscription = data['subscription'] as Subscription?;
        if (subscription?.planType == 'premium') {
          try {
            final coupons = await ref.read(currentRestaurantCouponsProvider.future);
            if (mounted) {
              setState(() {
                _totalCouponsCount = coupons.length;
              });
            }
          } catch (e) {
            // If fetching fails, keep count at 0
            if (mounted) {
              setState(() {
                _totalCouponsCount = 0;
              });
            }
          }
        }
        
        if (mounted) {
          setState(() {
            _subscriptionData = data;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_subscriptionData == null) {
      return Card(
        color: Colors.orange.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.warning_amber, color: Colors.orange.shade700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No Active Subscription',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Subscribe to a plan to start creating coupons',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    SubscriptionNavigationHelper.navigateToSubscriptionPlans(context, ref);
                  },
                  child: const Text('Subscribe Now'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final subscription = _subscriptionData!['subscription'] as Subscription?;
    final couponLimit = _subscriptionData!['coupon_limit'] as CouponLimitInfo;
    final recurringLimit = _subscriptionData!['recurring_limit'] as RecurringCouponLimitInfo;

    if (subscription == null) {
      return const SizedBox.shrink();
    }

    final planName = subscription.planType == 'premium' ? 'Premium' : 'Basic';
    final planColor = subscription.planType == 'premium' ? Colors.amber : Colors.blue;
    final isUnlimited = couponLimit.limit == null;

    return Card(
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const SubscriptionStatusScreen(),
            ),
          ).then((_) => _loadSubscriptionData());
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: planColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.star, color: planColor, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            planName,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            subscription.status.toUpperCase(),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: subscription.isActive ? Colors.green : Colors.orange,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Icon(Icons.chevron_right, color: Colors.grey.shade400),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildLimitItem(
                      'Coupons',
                      isUnlimited 
                          ? (_totalCouponsCount > 0 ? '$_totalCouponsCount/∞' : '∞')
                          : '${couponLimit.used}/${couponLimit.limit}',
                      isUnlimited ? Colors.green : (couponLimit.remaining != null && couponLimit.remaining! > 0 ? Colors.blue : Colors.orange),
                    ),
                  ),
                  Container(width: 1, height: 30, color: Colors.grey.shade300),
                  Expanded(
                    child: _buildLimitItem(
                      'Recurring',
                      '${recurringLimit.used}/${recurringLimit.limit}',
                      recurringLimit.remaining > 0 ? Colors.purple : Colors.orange,
                    ),
                  ),
                ],
              ),
              // Fix #13: Clarify that recurring coupons count toward the basic plan limit
              if (subscription.planType == 'basic' && !isUnlimited) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    'Note: Coupon limit includes both regular and recurring coupons',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade600,
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              if (subscription.planType == 'basic') ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      SubscriptionNavigationHelper.navigateToSubscriptionPlans(context, ref);
                    },
                    icon: const Icon(Icons.upgrade, size: 18),
                    label: const Text('Upgrade to Premium'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.amber.shade700,
                      side: BorderSide(color: Colors.amber.shade700),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLimitItem(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey.shade600,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsCard extends ConsumerWidget {
  const _AnalyticsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subscriptionStatusAsync = ref.watch(subscriptionStatusStreamProvider);
    
    return subscriptionStatusAsync.when(
      data: (status) {
        // Only show analytics for premium subscribers
        if (status?['plan_type'] == 'premium' && status?['has_active_subscription'] == true) {
          return Card(
            color: Colors.amber.shade50,
            child: InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const AnalyticsScreen(),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.analytics,
                        color: Colors.amber,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Analytics Dashboard',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'View coupon performance and insights',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.grey.shade600,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              ),
            ),
          );
        }
        return const SizedBox.shrink();
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(height: 8),
              Text(
                title,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

