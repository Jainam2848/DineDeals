import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../services/subscription/recurring_coupon_service.dart';
import '../../../services/subscription/subscription_service.dart';
import '../../../models/recurring_coupon.dart';
import '../../../models/subscription.dart';
import 'create_recurring_coupon_screen.dart';
import '../../../utils/error_message_helper.dart';
import '../../../utils/subscription_navigation_helper.dart';

class RecurringCouponsTab extends ConsumerStatefulWidget {
  const RecurringCouponsTab({super.key});

  @override
  ConsumerState<RecurringCouponsTab> createState() => _RecurringCouponsTabState();
}

class _RecurringCouponsTabState extends ConsumerState<RecurringCouponsTab> {
  final RecurringCouponService _service = RecurringCouponService();
  final SubscriptionService _subscriptionService = SubscriptionService();
  bool _isLoading = true;
  bool _isProcessingAddon = false;
  List<RecurringCoupon> _recurringCoupons = [];
  Subscription? _subscription;
  List<SubscriptionAddon> _addons = [];
  RecurringCouponLimitInfo? _limitInfo;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        // Load recurring coupons
        final coupons = await _service.getRecurringCoupons(restaurant.id);
        
        // Load subscription and addon info
        final subscriptionRepo = ref.read(subscriptionRepositoryProvider);
        final subscription = await subscriptionRepo.getActiveSubscription(restaurant.id);
        List<SubscriptionAddon> addons = [];
        RecurringCouponLimitInfo? limitInfo;
        
        if (subscription != null) {
          addons = await subscriptionRepo.getSubscriptionAddons(subscription.id);
          limitInfo = await subscriptionRepo.checkRecurringCouponLimit(restaurant.id);
        }
        
        if (mounted) {
          setState(() {
            _recurringCoupons = coupons;
            _subscription = subscription;
            _addons = addons;
            _limitInfo = limitInfo;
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
            content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading data')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _loadRecurringCoupons() async {
    await _loadData();
  }

  Future<void> _handleToggleActive(RecurringCoupon coupon) async {
    try {
      if (coupon.isActive) {
        await _service.deactivateRecurringCoupon(coupon.id);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recurring coupon deactivated'),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        await _service.updateRecurringCoupon(coupon.id, {'is_active': true});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recurring coupon activated'),
            backgroundColor: Colors.green,
          ),
        );
      }
      _loadRecurringCoupons();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'updating recurring coupon')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Fix #15: Handle purchasing recurring coupon addon
  Future<void> _handleRemoveAddon(String addonId, String stripeItemId) async {
    if (_subscription == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active subscription found.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Add-on'),
        content: const Text(
          'Cancel the recurring coupons add-on?\n\n'
          'This will take effect at the end of the current billing period.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Add-on'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Cancel Add-on'),
          ),
        ],
      ),
    );

    if (result == true) {
      setState(() => _isProcessingAddon = true);
      try {
        await _subscriptionService.removeRecurringCouponsAddon(
          addonId: addonId,
          stripeItemId: stripeItemId,
          subscriptionId: _subscription!.stripeSubscriptionId,
          cancelAtPeriodEnd: true,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Add-on will be removed at end of billing period'),
              backgroundColor: Colors.orange,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'removing addon')),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessingAddon = false);
        }
      }
    }
  }

  Future<void> _handleAddAddon() async {
    if (_subscription == null) {
      _showErrorSnackBar('No active subscription found. Please subscribe first.');
      return;
    }

    // Validate subscription status
    final status = _subscription!.status.toLowerCase();
    if (status == 'incomplete' || status == 'incomplete_expired') {
      _showErrorSnackBar(
        'Your subscription payment is incomplete. Please complete your payment setup first.',
      );
      return;
    }

    if (status == 'canceled' || status == 'expired') {
      _showErrorSnackBar(
        'Your subscription is ${status}. Please renew your subscription to add add-ons.',
      );
      return;
    }

    if (status != 'active' && status != 'trialing') {
      _showErrorSnackBar(
        'Cannot add add-on: Your subscription must be active or trialing.',
      );
      return;
    }

    // Check if addon already exists (excluding those scheduled for cancellation)
    final hasAddon = _addons.any(
      (a) => a.addonType == 'recurring_coupons' && !a.cancelAtPeriodEnd,
    );
    if (hasAddon) {
      _showInfoSnackBar('You already have additional recurring coupon slots.');
      return;
    }

    // Get plan type for dialog message
    final isBasicPlan = _subscription!.planType == 'basic';

    // Confirm purchase
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.add_circle, color: Colors.blue, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Add Recurring Coupon Slots',
                style: Theme.of(context).textTheme.titleLarge,
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isBasicPlan
                  ? 'Add 2 recurring coupon slots for \$15/month?\n'
                  : 'Add 2 additional recurring coupon slots for \$15/month?\n',
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This will be added to your current subscription and charged immediately.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blue.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
            ),
            child: const Text('Add Slots'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isProcessingAddon = true);

    try {
      await _subscriptionService.addRecurringCouponsAddon(
        subscriptionId: _subscription!.stripeSubscriptionId,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isBasicPlan
                  ? 'Recurring coupon slots added successfully! You can now create recurring coupons.'
                  : 'Additional slots added successfully!',
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 4),
          ),
        );
        // Reload data to reflect new addon
        await _loadData();
      }
    } on Exception catch (e) {
      if (mounted) {
        final errorMessage = e.toString();
        
        if (errorMessage.contains('already have an active')) {
          _showInfoSnackBar('You already have an active recurring coupons add-on.');
          await _loadData(); // Refresh to sync state
        } else if (errorMessage.contains('must be active or trialing')) {
          _showErrorSnackBar(
            'Subscription status changed. Please refresh and try again.',
          );
          await _loadData();
        } else if (errorMessage.contains('network') || errorMessage.contains('connection')) {
          _showRetryDialog(
            message: 'Network error. Please check your connection and try again.',
            onRetry: _handleAddAddon,
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'adding addon')),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 5),
              action: SnackBarAction(
                label: 'Retry',
                textColor: Colors.white,
                onPressed: () => _handleAddAddon(),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'adding addon')),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessingAddon = false);
      }
    }
  }

  // Helper methods
  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _showInfoSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.blue,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showRetryDialog({
    required String message,
    required VoidCallback onRetry,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              onRetry();
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDelete(RecurringCoupon coupon) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Recurring Coupon'),
        content: const Text(
          'Are you sure you want to delete this recurring coupon template? '
          'This will stop creating new coupon instances.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _service.deleteRecurringCoupon(coupon.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Recurring coupon deleted'),
              backgroundColor: Colors.green,
            ),
          );
          _loadRecurringCoupons();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'deleting recurring coupon')),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final restaurantAsync = ref.watch(restaurantByOwnerProvider);
    final isRestaurantFeatured = restaurantAsync.value?.isFeatured ?? false;
    final isPremium = _subscription?.planType == 'premium';
    final hasAddon = _addons.any(
      (a) => a.addonType == 'recurring_coupons' && !a.cancelAtPeriodEnd,
    );
    // Allow creation if: featured OR (has subscription with limit) OR (has addon)
    final canCreateRecurring = isRestaurantFeatured || 
                               (_limitInfo?.canCreate ?? false) || 
                               hasAddon;
    
    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : Scaffold(
            body: RefreshIndicator(
              onRefresh: _loadRecurringCoupons,
              child: _recurringCoupons.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isPremium ? Icons.star : Icons.repeat,
                            size: 64,
                            color: isPremium ? Colors.amber.shade400 : Colors.grey.shade400,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No Recurring Coupons',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isPremium
                                ? 'Create premium recurring coupon templates that automatically generate new coupons'
                                : 'Create recurring coupon templates that automatically generate new coupons',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Colors.grey.shade600,
                                ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          if (canCreateRecurring)
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const CreateRecurringCouponScreen(),
                                  ),
                                ).then((_) => _loadRecurringCoupons());
                              },
                              icon: const Icon(Icons.star),
                              label: const Text('Create Premium Recurring Coupon'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber.shade700,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 32,
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            )
                          else if (!canCreateRecurring)
                            ElevatedButton.icon(
                              onPressed: () {
                                // Check if they have subscription but no addon
                                if (_subscription != null && !hasAddon) {
                                  // Navigate to manage subscription to add addon
                                  Navigator.pushNamed(
                                    context,
                                    '/restaurant/subscription/manage',
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'You need a subscription with recurring coupon slots to create recurring coupons. '
                                        'Add recurring coupon slots or upgrade to Premium.',
                                      ),
                                      backgroundColor: Colors.orange,
                                      duration: Duration(seconds: 5),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.lock),
                              label: const Text('Add Recurring Coupon Slots'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.orange,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 32,
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            )
                          else
                            ElevatedButton.icon(
                              onPressed: () {
                                SubscriptionNavigationHelper.navigateToSubscriptionPlans(context, ref);
                              },
                              icon: const Icon(Icons.lock),
                              label: const Text('Subscribe to Create'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.orange,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 32,
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        // Fix #15: Show limit info and addon purchase option
                        if (_limitInfo != null) _buildLimitInfoCard(),
                        if (_limitInfo != null) const SizedBox(height: 16),
                        ..._recurringCoupons.map((coupon) => _buildCouponCard(coupon)),
                      ],
                    ),
            ),
            floatingActionButton: _recurringCoupons.isNotEmpty
                ? FloatingActionButton.extended(
                    onPressed: canCreateRecurring
                        ? () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const CreateRecurringCouponScreen(),
                              ),
                            ).then((_) => _loadRecurringCoupons());
                          }
                        : (!canCreateRecurring
                            ? () {
                                // Check if they have subscription but no addon
                                if (_subscription != null && !hasAddon) {
                                  // Navigate to manage subscription to add addon
                                  Navigator.pushNamed(
                                    context,
                                    '/restaurant/subscription/manage',
                                  );
                                } else {
                                  SubscriptionNavigationHelper.navigateToSubscriptionPlans(context, ref);
                                }
                              }
                            : null),
                    icon: Icon(canCreateRecurring ? Icons.star : Icons.lock),
                    label: Text(
                      canCreateRecurring
                          ? 'Create Recurring Coupon'
                          : (_subscription != null && !hasAddon 
                              ? 'Add Slots to Create' 
                              : 'Subscribe to Create'),
                    ),
                    backgroundColor: canCreateRecurring
                        ? Colors.amber.shade700
                        : Colors.orange,
                    foregroundColor: Colors.white,
                    elevation: 4,
                  )
                : null,
          );
  }

  Widget _buildCouponCard(RecurringCoupon coupon) {
    final template = coupon.templateData;
    final recurrenceText = coupon.recurrenceType == 'weekly'
        ? 'Every ${_getDayName(coupon.recurrenceDay)}'
        : 'Monthly on day ${coupon.recurrenceDay}';
    final isPremium = _subscription?.planType == 'premium';
    final daysUntilNext = coupon.nextCreationDate.difference(DateTime.now()).inDays;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: coupon.isActive ? Colors.green.shade200 : Colors.grey.shade200,
          width: coupon.isActive ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row with Discount Badge
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Discount Badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isPremium ? Colors.amber.shade700 : const Color(0xFFFF6B35),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isPremium ? Icons.star : Icons.repeat,
                                  color: Colors.white,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _getDiscountText(template.discountType, template.discountValue),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Title
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  template.title,
                                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black87,
                                      ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: coupon.isActive ? Colors.green : Colors.grey,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      coupon.isActive ? Icons.check_circle : Icons.pause_circle,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      coupon.isActive ? 'ACTIVE' : 'INACTIVE',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Description
                          Text(
                            template.description,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Colors.grey.shade600,
                                  height: 1.3,
                                ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    PopupMenuButton(
                      icon: Icon(
                        Icons.more_vert,
                        color: Colors.grey.shade600,
                      ),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: const Row(
                            children: [
                              Icon(Icons.edit, size: 20, color: Colors.blue),
                              SizedBox(width: 8),
                              Text('Edit'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          child: Row(
                            children: [
                              Icon(
                                coupon.isActive ? Icons.pause : Icons.play_arrow,
                                size: 20,
                                color: coupon.isActive ? Colors.orange : Colors.green,
                              ),
                              const SizedBox(width: 8),
                              Text(coupon.isActive ? 'Deactivate' : 'Activate'),
                            ],
                          ),
                          onTap: () => _handleToggleActive(coupon),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline, size: 20, color: Colors.red),
                              SizedBox(width: 8),
                              Text('Delete', style: TextStyle(color: Colors.red)),
                            ],
                          ),
                        ),
                      ],
                      onSelected: (value) {
                        if (value == 'edit') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => CreateRecurringCouponScreen(
                                recurringCoupon: coupon,
                              ),
                            ),
                          ).then((_) => _loadRecurringCoupons());
                        } else if (value == 'delete') {
                          _handleDelete(coupon);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Stats Row
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoCard(
                        context: context,
                        icon: Icons.repeat,
                        label: 'Schedule',
                        value: recurrenceText,
                        color: Colors.purple,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildInfoCard(
                        context: context,
                        icon: Icons.calendar_today,
                        label: 'Next Creation',
                        value: daysUntilNext <= 0
                            ? 'Today'
                            : daysUntilNext == 1
                                ? 'Tomorrow'
                                : 'In $daysUntilNext days',
                        color: daysUntilNext <= 3 ? Colors.orange : Colors.blue,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoCard(
                        context: context,
                        icon: Icons.local_offer,
                        label: 'Discount',
                        value: _getDiscountText(template.discountType, template.discountValue),
                        color: Colors.green,
                      ),
                    ),
                    if (template.totalLimit != null) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildInfoCard(
                          context: context,
                          icon: Icons.info_outline,
                          label: 'Per Instance',
                          value: 'Limit: ${template.totalLimit}',
                          color: Colors.teal,
                        ),
                      ),
                    ],
                  ],
                ),
                if (coupon.couponId != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Active Instance',
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green.shade900,
                                    ),
                              ),
                              Text(
                                'A coupon has been created from this template',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Colors.green.shade800,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Premium Badge
          if (isPremium)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.shade700,
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(16),
                    bottomLeft: Radius.circular(8),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star,
                      size: 12,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'PREMIUM',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 9,
                          ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoCard({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: color,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }


  String _getDayName(int day) {
    const days = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    if (day >= 1 && day <= 7) {
      return days[day];
    }
    return 'Unknown';
  }

  String _getDiscountText(String type, double value) {
    switch (type) {
      case 'percent':
        return '${value.toInt()}% OFF';
      case 'fixed':
        return '\$${value.toStringAsFixed(2)} OFF';
      case 'bogo':
        return 'BOGO';
      default:
        return '';
    }
  }

  // Fix #15: Build limit info card with addon purchase option
  Widget _buildLimitInfoCard() {
    if (_limitInfo == null) return const SizedBox.shrink();

    final canCreate = _limitInfo!.canCreate;
    final remaining = _limitInfo!.remaining;
    final used = _limitInfo!.used;
    final limit = _limitInfo!.limit;
    final reason = _limitInfo!.reason;
    final hasAddon = _addons.any((a) => 
      a.addonType == 'recurring_coupons' && 
      !a.cancelAtPeriodEnd
    );
    final isPremium = _subscription?.planType == 'premium';
    final hasSubscription = _subscription != null;
    final isBasicPlan = hasSubscription && _subscription!.planType == 'basic';

    return Card(
      color: canCreate ? Colors.blue.shade50 : Colors.orange.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  canCreate ? Icons.info_outline : Icons.warning_amber,
                  color: canCreate ? Colors.blue : Colors.orange,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        canCreate
                            ? 'Recurring Coupon Slots'
                            : 'Recurring Coupon Limit Reached',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 4),
                      if (reason == 'no_subscription')
                        Text(
                          'You need an active subscription to create recurring coupons.',
                          style: Theme.of(context).textTheme.bodySmall,
                        )
                      else if (reason == 'plan_limit')
                        Text(
                          isBasicPlan
                              ? 'Add recurring coupon slots to create recurring coupons.'
                              : 'Upgrade to Premium to create recurring coupons.',
                          style: Theme.of(context).textTheme.bodySmall,
                        )
                      else
                        Text(
                          canCreate
                              ? '$remaining of $limit slots remaining'
                              : 'You have $used active recurring coupons. Remove one to create more.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: canCreate ? Colors.green : Colors.orange,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$remaining left',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            // Show addon purchase option for both basic and premium users
            if (hasSubscription && !canCreate && !hasAddon && (isPremium || isBasicPlan)) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isBasicPlan ? Colors.blue.shade50 : Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isBasicPlan ? Colors.blue.shade200 : Colors.amber.shade200,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.add_circle,
                          color: isBasicPlan ? Colors.blue.shade700 : Colors.amber.shade700,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isBasicPlan
                                ? 'Add Recurring Coupon Slots'
                                : 'Need More Slots?',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isBasicPlan
                                      ? Colors.blue.shade900
                                      : Colors.amber.shade900,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isBasicPlan
                          ? 'Basic plan users can add 2 recurring coupon slots for \$15/month to create recurring coupons.'
                          : 'Add 2 additional recurring coupon slots for \$15/month',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: isBasicPlan
                                ? Colors.blue.shade800
                                : Colors.amber.shade800,
                          ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isProcessingAddon ? null : _handleAddAddon,
                        icon: _isProcessingAddon
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.add_circle),
                        label: Text(
                          _isProcessingAddon
                              ? 'Processing...'
                              : isBasicPlan
                                  ? 'Add Slots Now'
                                  : 'Add More Slots',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isBasicPlan
                              ? Colors.blue.shade700
                              : Colors.amber.shade700,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // Show if addon is already active
            if (hasAddon) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Additional slots active (+${hasAddon ? (_addons.firstWhere((a) => a.addonType == 'recurring_coupons' && !a.cancelAtPeriodEnd).quantity) : 0} slots)',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.green.shade800,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                        if (_subscription != null && hasAddon)
                          TextButton(
                            onPressed: _isProcessingAddon ? null : () {
                              final addon = _addons.firstWhere(
                                (a) => a.addonType == 'recurring_coupons' && !a.cancelAtPeriodEnd,
                              );
                              _handleRemoveAddon(
                                addon.id,
                                addon.stripeSubscriptionItemId,
                              );
                            },
                            child: const Text('Cancel'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.red,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 32),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            // Show if addon is scheduled for cancellation
            if (_addons.any((a) => a.addonType == 'recurring_coupons' && a.cancelAtPeriodEnd)) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.schedule, color: Colors.orange.shade700, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Addon will be removed at end of billing period',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.orange.shade800,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // Show upgrade option for basic plan users
            if (!isPremium && hasSubscription) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.upgrade, color: Colors.blue.shade700, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Upgrade to Premium',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade900,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Premium plan includes 3 recurring coupon slots, plus the ability to add more.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.blue.shade800,
                          ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          SubscriptionNavigationHelper.navigateToSubscriptionPlans(context, ref);
                        },
                        icon: const Icon(Icons.star),
                        label: const Text('Upgrade Now'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.blue.shade700,
                          side: BorderSide(color: Colors.blue.shade700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // Show subscribe option if no subscription
            if (!hasSubscription) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lock, color: Colors.orange.shade700, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Subscription Required',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange.shade900,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Subscribe to Premium to create recurring coupons.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.orange.shade800,
                          ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          SubscriptionNavigationHelper.navigateToSubscriptionPlans(context, ref);
                        },
                        icon: const Icon(Icons.star),
                        label: const Text('Subscribe Now'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange.shade700,
                          foregroundColor: Colors.white,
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
}

