import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../services/subscription/subscription_service.dart';
import '../../../services/subscription/subscription_repository.dart';
import '../../../services/subscription/stripe_service.dart';
import '../../../services/shared/logging_service.dart';
import '../../../models/subscription.dart';
import 'subscription_plans_screen.dart';
import 'subscription_status_screen.dart';
import '../../../utils/error_message_helper.dart';

class ManageSubscriptionScreen extends ConsumerStatefulWidget {
  const ManageSubscriptionScreen({super.key});

  @override
  ConsumerState<ManageSubscriptionScreen> createState() => _ManageSubscriptionScreenState();
}

class _ManageSubscriptionScreenState extends ConsumerState<ManageSubscriptionScreen> {
  final SubscriptionService _subscriptionService = SubscriptionService();
  final SubscriptionRepository _repository = SubscriptionRepository();
  bool _isLoading = true;
  Subscription? _subscription;
  List<SubscriptionAddon> _addons = [];
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _loadSubscription();
  }

  Future<void> _loadSubscription() async {
    setState(() => _isLoading = true);
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        final subscription = await _repository.getActiveSubscription(restaurant.id);
        if (subscription != null) {
          // Sync with Stripe: Check if subscription still exists in Stripe
          // If it was deleted from Stripe, update database to reflect that
          bool subscriptionDeleted = false;
          try {
            await StripeService.getSubscription(subscription.stripeSubscriptionId);
            // Subscription exists in Stripe - continue normally
            LoggingService.info('Subscription verified in Stripe', {
              'subscription_id': subscription.stripeSubscriptionId,
              'status': subscription.status,
            });
          } catch (e) {
            // Check if subscription was deleted from Stripe
            final errorString = e.toString().toLowerCase();
            final errorMessage = e.toString();
            
            LoggingService.warning('Error checking subscription in Stripe', {
              'subscription_id': subscription.stripeSubscriptionId,
              'error': errorMessage,
            });
            
            if (errorString.contains('no such subscription') || 
                errorString.contains('resource_missing') ||
                errorString.contains('subscription does not exist') ||
                errorString.contains('does not exist in stripe') ||
                errorString.contains('404') ||
                errorMessage.contains('No such subscription')) {
              subscriptionDeleted = true;
              // Subscription was deleted from Stripe - update database
              LoggingService.warning('Subscription deleted from Stripe, updating database', {
                'subscription_id': subscription.stripeSubscriptionId,
                'current_status': subscription.status,
                'current_plan': subscription.planType,
              });
              
              try {
                await _repository.updateSubscription(subscription.id, {
                  'status': 'canceled',
                  'updated_at': DateTime.now().toIso8601String(),
                });
                
                LoggingService.info('Database updated: subscription marked as canceled', {
                  'subscription_id': subscription.stripeSubscriptionId,
                });
              } catch (updateError) {
                LoggingService.error('Failed to update subscription status in database', error: updateError);
              }
              
              // Reload subscription (will now return null since it's canceled)
              final updatedSubscription = await _repository.getActiveSubscription(restaurant.id);
              final updatedAddons = updatedSubscription != null 
                  ? await _repository.getSubscriptionAddons(updatedSubscription.id)
                  : <SubscriptionAddon>[];
              
              if (mounted) {
                setState(() {
                  _subscription = updatedSubscription;
                  _addons = updatedAddons;
                  _isLoading = false;
                });
              }
              return;
            }
            // Other error - log but continue
            LoggingService.warning('Could not verify subscription in Stripe, using database data', e);
          }
          
          // Only continue if subscription wasn't deleted
          if (!subscriptionDeleted) {
            final addons = await _repository.getSubscriptionAddons(subscription.id);
            if (mounted) {
              setState(() {
                _subscription = subscription;
                _addons = addons;
                _isLoading = false;
              });
            }
          }
        } else {
          if (mounted) {
            setState(() => _isLoading = false);
          }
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

  Future<void> _handleUpgrade() async {
    if (_subscription == null) return;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Upgrade to Premium'),
        content: const Text(
          'Upgrading to Premium will give you:\n\n'
          '• Unlimited coupon creations\n'
          '• 3 recurring coupons\n'
          '• Featured restaurant status\n'
          '• Priority in search results\n\n'
          'The change will take effect immediately. You will be charged the difference for the remaining period.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Upgrade'),
          ),
        ],
      ),
    );

    if (result == true) {
      setState(() => _isProcessing = true);
      try {
        await _subscriptionService.changePlan(
          subscriptionId: _subscription!.stripeSubscriptionId,
          newPlanType: 'premium',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Successfully upgraded to Premium!'),
              backgroundColor: Colors.green,
            ),
          );
          _loadSubscription();
        }
      } catch (e) {
        if (mounted) {
          final errorMessage = e.toString();
          // Check if this is an incomplete subscription error
          if (errorMessage.contains('incomplete') || errorMessage.contains('payment setup')) {
            // Show a dialog with actionable steps
            await showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.payment, color: Colors.orange),
                    SizedBox(width: 8),
                    Text('Payment Setup Required'),
                  ],
                ),
                content: const Text(
                  'Your subscription payment is incomplete. To upgrade your plan, you need to complete your payment setup first.\n\n'
                  'Please visit your subscription status page to update your payment method and complete the setup.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const SubscriptionStatusScreen(),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).primaryColor,
                    ),
                    child: const Text('View Subscription Status'),
                  ),
                ],
              ),
            );
          } else {
            // Show regular error snackbar for other errors
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'upgrading subscription')),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessing = false);
        }
      }
    }
  }

  Future<void> _handleDowngrade() async {
    if (_subscription == null) return;

    // Check subscription status before attempting downgrade
    final status = _subscription!.status;
    if (status == 'incomplete_expired' || status == 'incomplete') {
      if (mounted) {
        await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.payment, color: Colors.orange),
                SizedBox(width: 8),
                Text('Payment Required'),
              ],
            ),
            content: Text(
              status == 'incomplete_expired'
                  ? 'Your subscription payment is incomplete and expired. Please complete your payment setup first by updating your payment method. You cannot change your plan until payment is completed.'
                  : 'Your subscription payment is incomplete. Please complete your payment setup first by updating your payment method.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
      return; // Exit early, don't show downgrade dialog
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Downgrade to Basic'),
        content: const Text(
          'Downgrading to Basic will:\n\n'
          '• Limit you to 4 coupons per month\n'
          '• Remove recurring coupon access\n'
          '• Remove featured restaurant status\n\n'
          'The change will take effect at the end of your current billing period. You will continue to have Premium features until then.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
            ),
            child: const Text('Downgrade'),
          ),
        ],
      ),
    );

    if (result == true) {
      setState(() => _isProcessing = true);
      try {
        await _subscriptionService.changePlan(
          subscriptionId: _subscription!.stripeSubscriptionId,
          newPlanType: 'basic',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Subscription will downgrade at end of billing period'),
              backgroundColor: Colors.orange,
            ),
          );
          _loadSubscription();
        }
      } catch (e) {
        if (mounted) {
          final errorMessage = e.toString();
          // Check if this is an incomplete subscription error
          if (errorMessage.contains('incomplete') || errorMessage.contains('payment setup')) {
            // Show a dialog with actionable steps
            await showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.payment, color: Colors.orange),
                    SizedBox(width: 8),
                    Text('Payment Setup Required'),
                  ],
                ),
                content: const Text(
                  'Your subscription payment is incomplete. To change your plan, you need to complete your payment setup first.\n\n'
                  'Please visit your subscription status page to update your payment method and complete the setup.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const SubscriptionStatusScreen(),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).primaryColor,
                    ),
                    child: const Text('View Subscription Status'),
                  ),
                ],
              ),
            );
          } else {
            // Show regular error snackbar for other errors
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'downgrading subscription')),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessing = false);
        }
      }
    }
  }

  Future<void> _handleCancel() async {
    if (_subscription == null) return;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Subscription'),
        content: const Text(
          'Are you sure you want to cancel your subscription?\n\n'
          'Your subscription will remain active until the end of the current billing period. '
          'After that, you will lose access to subscription features.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Subscription'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Cancel Subscription'),
          ),
        ],
      ),
    );

    if (result == true) {
      setState(() => _isProcessing = true);
      try {
        await _subscriptionService.cancelSubscription(
          subscriptionId: _subscription!.stripeSubscriptionId,
          cancelAtPeriodEnd: true,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Subscription will cancel at end of billing period'),
              backgroundColor: Colors.orange,
            ),
          );
          _loadSubscription();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'canceling subscription')),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessing = false);
        }
      }
    }
  }

  Future<void> _handleAddAddon() async {
    if (_subscription == null) {
      _showErrorSnackBar('No active subscription found. Please subscribe first.');
      return;
    }

    // Validate subscription status before allowing addon purchase
    final status = _subscription!.status.toLowerCase();
    if (status == 'incomplete' || status == 'incomplete_expired') {
      _showSubscriptionStatusDialog(
        title: 'Payment Required',
        message: 'Your subscription payment is incomplete. To add recurring coupon slots, you need to complete your payment setup first.\n\n'
            'Please visit your subscription status page to update your payment method.',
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
        'Cannot add add-on: Your subscription must be active or trialing. Current status: ${_subscription!.status}',
      );
      return;
    }

    // Check if addon already exists (excluding those scheduled for cancellation)
    final hasActiveAddon = _addons.any(
      (a) => a.addonType == 'recurring_coupons' && !a.cancelAtPeriodEnd,
    );
    
    if (hasActiveAddon) {
      _showInfoSnackBar('You already have an active recurring coupons add-on.');
      return;
    }

    // Check for addon scheduled for cancellation
    final hasScheduledCancel = _addons.any(
      (a) => a.addonType == 'recurring_coupons' && a.cancelAtPeriodEnd,
    );
    
    if (hasScheduledCancel) {
      final result = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Add-on Scheduled for Cancellation'),
          content: const Text(
            'You have an add-on scheduled for cancellation at the end of your billing period.\n\n'
            'If you add a new add-on now, the scheduled cancellation will be replaced.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );

      if (result != true) return;
    }

    final result = await showDialog<bool>(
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
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add 2 additional recurring coupon slots for \$15 CAD/month?\n',
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This will be added to your current subscription and charged immediately.',
                      style: TextStyle(fontSize: 12),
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

    if (result == true) {
      setState(() => _isProcessing = true);
      
      try {
        // Verify subscription still exists and is valid before proceeding
        await _verifySubscriptionBeforeOperation();
        
        await _subscriptionService.addRecurringCouponsAddon(
          subscriptionId: _subscription!.stripeSubscriptionId,
        );
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Add-on added successfully!'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 3),
            ),
          );
          await _loadSubscription();
        }
      } on Exception catch (e) {
        if (mounted) {
          final errorMessage = e.toString();
          
          // Handle specific error cases
          if (errorMessage.contains('already have an active')) {
            _showInfoSnackBar('You already have an active recurring coupons add-on.');
            await _loadSubscription(); // Refresh to sync state
          } else if (errorMessage.contains('must be active or trialing')) {
            _showSubscriptionStatusDialog(
              title: 'Subscription Status Issue',
              message: 'Your subscription status has changed. Please refresh and try again.',
            );
            await _loadSubscription();
          } else if (errorMessage.contains('not found in Stripe')) {
            _showErrorSnackBar(
              'Subscription not found. Please contact support if this issue persists.',
            );
          } else if (errorMessage.contains('network') || errorMessage.contains('connection')) {
            _showRetryDialog(
              title: 'Connection Error',
              message: 'Failed to add add-on due to network error. Please check your connection and try again.',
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
          _showErrorSnackBar(
            ErrorMessageHelper.getUserFriendlyMessage(e, 'adding addon'),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessing = false);
        }
      }
    }
  }

  Future<void> _handleRemoveAddon(String addonId, String stripeItemId) async {
    if (_subscription == null) {
      _showErrorSnackBar('No active subscription found.');
      return;
    }

    // Validate subscription status
    final status = _subscription!.status.toLowerCase();
    if (status == 'canceled' || status == 'expired') {
      _showErrorSnackBar(
        'Cannot modify add-on: Your subscription is ${status}.',
      );
      return;
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Add-on'),
        content: const Text(
          'Remove the recurring coupons add-on?\n\n'
          'This will take effect at the end of the current billing period. '
          'You will continue to have access until then.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (result == true) {
      setState(() => _isProcessing = true);
      
      try {
        // Verify subscription still exists before proceeding
        await _verifySubscriptionBeforeOperation();
        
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
              duration: Duration(seconds: 4),
            ),
          );
          await _loadSubscription();
        }
      } on Exception catch (e) {
        if (mounted) {
          final errorMessage = e.toString();
          
          if (errorMessage.contains('not found')) {
            _showErrorSnackBar(
              'Add-on not found. It may have already been removed.',
            );
            // Refresh to sync state
            await _loadSubscription();
          } else if (errorMessage.contains('network') || errorMessage.contains('connection')) {
            _showRetryDialog(
              title: 'Connection Error',
              message: 'Failed to remove add-on due to network error. Please check your connection and try again.',
              onRetry: () => _handleRemoveAddon(addonId, stripeItemId),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(ErrorMessageHelper.getUserFriendlyMessage(e, 'removing addon')),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 5),
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
            ErrorMessageHelper.getUserFriendlyMessage(e, 'removing addon'),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessing = false);
        }
      }
    }
  }

  // Helper method to verify subscription before operations
  Future<void> _verifySubscriptionBeforeOperation() async {
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant == null) {
        throw Exception('Restaurant not found');
      }

      final subscriptionRepo = ref.read(subscriptionRepositoryProvider);
      final currentSubscription = await subscriptionRepo.getActiveSubscription(restaurant.id);
      
      if (currentSubscription == null) {
        throw Exception('Subscription no longer exists');
      }

      // Update local subscription reference
      if (mounted) {
        setState(() {
          _subscription = currentSubscription;
        });
      }
    } catch (e) {
      throw Exception('Failed to verify subscription: ${e.toString()}');
    }
  }

  // Helper methods for consistent error display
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

  void _showSubscriptionStatusDialog({
    required String title,
    required String message,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const SubscriptionStatusScreen(),
                ),
              );
            },
            child: const Text('View Subscription Status'),
          ),
        ],
      ),
    );
  }

  void _showRetryDialog({
    required String title,
    required String message,
    required VoidCallback onRetry,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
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

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Manage Subscription'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_subscription == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Manage Subscription'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.subscriptions_outlined, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                'No subscription found',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  final restaurant = await ref.read(restaurantByOwnerProvider.future);
                  if (context.mounted) {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) => SubscriptionPlansScreen(
                          restaurantId: restaurant?.id,
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Subscribe to a Plan'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Subscription'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _isProcessing
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCurrentPlanCard(),
                  const SizedBox(height: 16),
                  if (_subscription!.planType == 'basic') _buildUpgradeCard(),
                  if (_subscription!.planType == 'premium') _buildDowngradeCard(),
                  const SizedBox(height: 16),
                  _buildAddonsCard(),
                  const SizedBox(height: 16),
                  _buildCancelCard(),
                ],
              ),
            ),
    );
  }

  Widget _buildCurrentPlanCard() {
    final planName = _subscription!.planType == 'premium' ? 'Premium' : 'Basic';
    final planPrice = _subscription!.planType == 'premium' ? '\$149 CAD' : '\$89 CAD';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current Plan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  planName,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                Text(
                  '$planPrice/month',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).primaryColor,
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpgradeCard() {
    final isIncomplete = _subscription!.status == 'incomplete' || 
                         _subscription!.status == 'incomplete_expired';
    
    return Card(
      color: Colors.amber.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.star, color: Colors.amber.shade700),
                const SizedBox(width: 8),
                Text(
                  'Upgrade to Premium',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (isIncomplete) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber, color: Colors.orange.shade700, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Complete your payment setup to upgrade',
                        style: TextStyle(
                          color: Colors.orange.shade900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            const Text('• Unlimited coupon creations'),
            const Text('• 3 recurring coupons'),
            const Text('• Featured restaurant status'),
            const Text('• Priority in search results'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isIncomplete ? null : _handleUpgrade,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber.shade700,
                  disabledBackgroundColor: Colors.grey.shade300,
                ),
                child: const Text('Upgrade Now'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDowngradeCard() {
    final isIncomplete = _subscription!.status == 'incomplete' || 
                         _subscription!.status == 'incomplete_expired';
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Change Plan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (isIncomplete) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber, color: Colors.orange.shade700, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Complete your payment setup to change plans',
                        style: TextStyle(
                          color: Colors.orange.shade900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            const Text('Downgrade to Basic plan (4 coupons/month)'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: isIncomplete ? null : _handleDowngrade,
                child: const Text('Downgrade to Basic'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddonsCard() {
    final hasAddon = _addons.any((a) => a.addonType == 'recurring_coupons');
    final hasActiveAddon = _addons.any(
      (a) => a.addonType == 'recurring_coupons' && !a.cancelAtPeriodEnd,
    );
    final hasScheduledCancel = _addons.any(
      (a) => a.addonType == 'recurring_coupons' && a.cancelAtPeriodEnd,
    );

    // Check if subscription allows addon purchase
    final canAddAddon = _subscription != null &&
        (_subscription!.status == 'active' || _subscription!.status == 'trialing') &&
        _subscription!.status != 'incomplete' &&
        _subscription!.status != 'incomplete_expired';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Add-ons',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(width: 8),
                if (_isProcessing)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (hasActiveAddon)
              ListTile(
                leading: const Icon(Icons.add_circle, color: Colors.blue),
                title: const Text('Additional Recurring Coupons'),
                subtitle: Text(
                  hasScheduledCancel
                      ? '2 additional slots - \$15 CAD/month (Canceling at period end)'
                      : '2 additional slots - \$15 CAD/month',
                ),
                trailing: _isProcessing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: _isProcessing
                            ? null
                            : () {
                                final addon = _addons.firstWhere(
                                  (a) => a.addonType == 'recurring_coupons',
                                  orElse: () => throw Exception('Recurring coupons addon not found'),
                                );
                                _handleRemoveAddon(addon.id, addon.stripeSubscriptionItemId);
                              },
                      ),
              )
            else if (canAddAddon)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('No add-ons active'),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isProcessing ? null : _handleAddAddon,
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: Text(_subscription!.planType == 'basic'
                        ? 'Add Recurring Coupons (\$15 CAD/month)'
                        : 'Add Recurring Coupons (\$15 CAD/month)'),
                  ),
                  if (_subscription!.planType == 'basic') ...[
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
                              'Basic plan users can add recurring coupon slots for \$15/month',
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
                ],
              )
            else if (_subscription == null)
              const Text(
                'Subscribe to a plan to add recurring coupon slots',
                style: TextStyle(color: Colors.grey),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cannot add add-ons',
                    style: TextStyle(
                      color: Colors.orange.shade700,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _subscription!.status == 'incomplete' ||
                            _subscription!.status == 'incomplete_expired'
                        ? 'Complete your payment setup to add add-ons'
                        : 'Your subscription must be active to add add-ons',
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCancelCard() {
    return Card(
      color: Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cancel Subscription',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.red.shade700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your subscription will remain active until the end of the current billing period.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _handleCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                ),
                child: const Text('Cancel Subscription'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

