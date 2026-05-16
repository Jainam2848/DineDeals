import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/subscription/subscription_payment_service.dart';
import '../../../core/providers.dart';
import '../../../utils/error_message_helper.dart';
import '../../../services/shared/logging_service.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  final String restaurantId;
  final String planType;
  final String customerEmail;

  const CheckoutScreen({
    super.key,
    required this.restaurantId,
    required this.planType,
    required this.customerEmail,
  });

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final SubscriptionPaymentService _paymentService = SubscriptionPaymentService();
  bool _isLoading = false;

  Future<void> _handleSubscribe() async {
    if (_isLoading) return; // Prevent multiple clicks
    
    setState(() => _isLoading = true);

    try {
      // Fix #22: Early check for existing subscription before starting payment flow
      // This prevents race conditions where user navigates to checkout multiple times
      try {
        final repository = ref.read(subscriptionRepositoryProvider);
        final existingSubscription = await repository.getActiveSubscription(widget.restaurantId);
        if (existingSubscription != null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'You already have an active subscription. Please manage your existing subscription instead.',
                ),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 4),
              ),
            );
            Navigator.of(context).pop();
          }
          return;
        }
      } catch (e) {
        // If check fails, log but continue - database constraint will catch duplicates
        LoggingService.warning(
          'Failed to check for existing subscription at checkout start',
          e,
        );
      }

      // Get user profile for name
      final profile = await ref.read(currentUserProfileProvider.future);
      
      // Create subscription with Payment Sheet
      final subscription = await _paymentService.createSubscriptionWithPaymentSheet(
        restaurantId: widget.restaurantId,
        planType: widget.planType,
        customerEmail: widget.customerEmail,
        customerName: profile?.fullName,
      );

      if (mounted) {
        // Check subscription status
        final status = subscription.status.toLowerCase();
        if (status == 'active' || status == 'trialing') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Subscription activated successfully! You can now create coupons.'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 3),
            ),
          );
        } else {
          // Payment is processing
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Payment received! Your subscription will be activated shortly.'),
              backgroundColor: Colors.blue,
              duration: Duration(seconds: 4),
            ),
          );
        }
        
        // Invalidate all subscription providers to refresh
        ref.invalidate(activeSubscriptionProvider);
        ref.invalidate(subscriptionStatusProvider);
        ref.invalidate(subscriptionStatusStreamProvider);
        ref.invalidate(couponLimitInfoProvider);
        ref.invalidate(recurringCouponLimitInfoProvider);
        
        // Give providers a moment to refresh
        await Future.delayed(const Duration(milliseconds: 500));
        
        // Navigate back to dashboard
        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    } catch (e) {
      if (mounted) {
        // Handle payment errors with proper exception types
        if (e is PaymentCancelledException) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Payment was cancelled. Please try again to complete your subscription.'),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 3),
            ),
          );
        } else if (e is PaymentTimeoutException) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.message),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 5),
            ),
          );
        } else if (e is PaymentFailedException) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Payment failed: ${e.message}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 5),
            ),
          );
        } else if (e is PaymentProcessingException || e.toString().contains('still processing')) {
          // Payment is processing - subscription was saved, webhook will activate it
          // Invalidate providers to refresh subscription status
          ref.invalidate(activeSubscriptionProvider);
          ref.invalidate(subscriptionStatusProvider);
          ref.invalidate(subscriptionStatusStreamProvider);
          ref.invalidate(couponLimitInfoProvider);
          ref.invalidate(recurringCouponLimitInfoProvider);
          
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Your payment is being processed. Your subscription will be activated shortly.'),
              backgroundColor: Colors.blue,
              duration: Duration(seconds: 5),
            ),
          );
          // Navigate back - webhook will handle activation
          await Future.delayed(const Duration(milliseconds: 500));
          if (mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        } else {
          // Generic error handling
          final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'creating subscription');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final planName = widget.planType == 'premium' ? 'Premium' : 'Basic';
    final planPrice = widget.planType == 'premium' ? '\$149 CAD' : '\$89 CAD';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Checkout'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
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
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Subscription Summary',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Plan:',
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              Text(
                                planName,
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Price:',
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              Text(
                                '$planPrice/month',
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context).primaryColor,
                                    ),
                              ),
                            ],
                          ),
                          const Divider(height: 32),
                          Text(
                            'Billing Information',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Email: ${widget.customerEmail}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.info_outline, color: Colors.blue.shade700),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Payment will be processed through Stripe. You will be charged monthly.',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Colors.blue.shade700,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleSubscribe,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text(
                              'Complete Subscription',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
    );
  }
}

