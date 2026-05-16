import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/providers.dart';
import '../../../services/subscription/subscription_service.dart';
import '../../../models/subscription.dart';
import 'manage_subscription_screen.dart';
import '../../../utils/error_message_helper.dart';
import '../../../utils/subscription_navigation_helper.dart';

class SubscriptionStatusScreen extends ConsumerStatefulWidget {
  const SubscriptionStatusScreen({super.key});

  @override
  ConsumerState<SubscriptionStatusScreen> createState() => _SubscriptionStatusScreenState();
}

class _SubscriptionStatusScreenState extends ConsumerState<SubscriptionStatusScreen> {
  final SubscriptionService _subscriptionService = SubscriptionService();
  bool _isLoading = true;
  Map<String, dynamic>? _subscriptionData;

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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading subscription')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Subscription Status'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadSubscriptionData,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _subscriptionData == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.subscriptions_outlined, size: 64, color: Colors.grey),
                        const SizedBox(height: 16),
                        Text(
                          'No subscription found',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Subscribe to a plan to start creating coupons',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.grey.shade600,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),
                        ElevatedButton.icon(
                          onPressed: () {
                            SubscriptionNavigationHelper.navigateToSubscriptionPlans(
                              context,
                              ref,
                            );
                          },
                          icon: const Icon(Icons.subscriptions),
                          label: const Text('Subscribe Now'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 32,
                              vertical: 16,
                            ),
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadSubscriptionData,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildSubscriptionCard(),
                        const SizedBox(height: 16),
                        _buildUsageCard(),
                        const SizedBox(height: 16),
                        _buildBillingCard(),
                        const SizedBox(height: 16),
                        _buildManageButton(),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildSubscriptionCard() {
    final subscription = _subscriptionData!['subscription'] as Subscription?;
    if (subscription == null) {
      return const SizedBox.shrink();
    }

    final isActive = subscription.isActive;
    final planName = subscription.planType == 'premium' ? 'Premium' : 'Basic';
    final planColor = subscription.planType == 'premium' ? Colors.amber : Colors.blue;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Current Plan',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isActive ? Colors.green : Colors.orange,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    subscription.status.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: planColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.star, color: planColor, size: 32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        planName,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: planColor,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subscription.planType == 'premium'
                            ? '\$149 CAD/month'
                            : '\$89 CAD/month',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (subscription.cancelAtPeriodEnd) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.orange.shade700),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Subscription will cancel at end of billing period',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.orange.shade700,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUsageCard() {
    final couponLimit = _subscriptionData!['coupon_limit'] as CouponLimitInfo;
    final recurringLimit = _subscriptionData!['recurring_limit'] as RecurringCouponLimitInfo;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Usage This Month',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            _buildUsageItem(
              'Coupon Creations',
              couponLimit.used,
              couponLimit.limit,
              couponLimit.limit == null, // unlimited
              Icons.local_offer,
              Colors.blue,
            ),
            // Fix #13: Clarify that recurring coupons count toward the basic plan limit
            if (couponLimit.limit != null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 40),
                child: Text(
                  'Note: Includes both regular and recurring coupons',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey.shade600,
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _buildUsageItem(
              'Recurring Coupons',
              recurringLimit.used,
              recurringLimit.limit,
              false,
              Icons.repeat,
              Colors.purple,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsageItem(
    String label,
    int used,
    int? limit,
    bool unlimited,
    IconData icon,
    Color color,
  ) {
    return Row(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 4),
              if (unlimited)
                Text(
                  'Unlimited',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                )
              else if (limit != null && limit > 0)
                Text(
                  '$used / $limit',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: used >= limit ? Colors.orange : Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                )
              else
                Text(
                  '$used / $limit',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.orange,
                        fontWeight: FontWeight.w500,
                      ),
                ),
            ],
          ),
        ),
        if (!unlimited && limit != null && limit > 0)
          SizedBox(
            width: 100,
            child: LinearProgressIndicator(
              value: (used / limit).clamp(0.0, 1.0),
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(
                used >= limit ? Colors.orange : color,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBillingCard() {
    final subscription = _subscriptionData!['subscription'] as Subscription?;
    if (subscription == null) {
      return const SizedBox.shrink();
    }

    final dateFormat = DateFormat('MMM dd, yyyy');
    final nextBilling = dateFormat.format(subscription.currentPeriodEnd);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Billing Information',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            _buildBillingRow('Current Period', '${dateFormat.format(subscription.currentPeriodStart)} - $nextBilling'),
            const SizedBox(height: 12),
            _buildBillingRow('Next Billing Date', nextBilling),
            const SizedBox(height: 12),
            _buildBillingRow('Status', subscription.status.toUpperCase()),
          ],
        ),
      ),
    );
  }

  Widget _buildBillingRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey.shade600,
                ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildManageButton() {
    return ElevatedButton.icon(
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const ManageSubscriptionScreen(),
          ),
        ).then((_) => _loadSubscriptionData());
      },
      icon: const Icon(Icons.settings),
      label: const Text('Manage Subscription'),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
    );
  }
}

