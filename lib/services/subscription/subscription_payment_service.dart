import 'package:flutter_stripe/flutter_stripe.dart';
import '../../core/constants/app_constants.dart';
import 'stripe_service.dart';
import 'subscription_repository.dart';
import '../shared/logging_service.dart';
import '../shared/supabase_service.dart';
import '../../utils/error_message_helper.dart';
import '../../models/subscription.dart';

/// Custom exceptions for payment errors
class PaymentException implements Exception {
  final String message;
  PaymentException(this.message);
  @override
  String toString() => message;
}

class PaymentCancelledException extends PaymentException {
  PaymentCancelledException(super.message);
}

class PaymentFailedException extends PaymentException {
  PaymentFailedException(super.message);
}

class PaymentTimeoutException extends PaymentException {
  PaymentTimeoutException(super.message);
}

class PaymentProcessingException extends PaymentException {
  PaymentProcessingException(super.message);
}

/// Service for handling subscription payments via Stripe Payment Sheet
/// All Stripe secret key operations are handled via Supabase Edge Functions
class SubscriptionPaymentService {
  final SubscriptionRepository _repository = SubscriptionRepository();

  /// Create subscription with Payment Sheet for payment collection
  /// This creates a subscription with payment_behavior: 'default_incomplete'
  /// Then presents Payment Sheet to collect payment
  Future<Subscription> createSubscriptionWithPaymentSheet({
    required String restaurantId,
    required String planType,
    required String customerEmail,
    String? customerName,
    String? customerPhone,
  }) async {
    try {
      // Fix #4: Check for existing active subscription before creating new one
      // This prevents race conditions and duplicate subscriptions
      try {
        final existingSubscription = await _repository.getActiveSubscription(restaurantId);
        if (existingSubscription != null) {
          LoggingService.warning(
            'Attempted to create subscription but restaurant already has active subscription',
            {
              'restaurant_id': restaurantId,
              'existing_subscription_id': existingSubscription.id,
              'existing_plan_type': existingSubscription.planType,
              'existing_status': existingSubscription.status,
            },
          );
          throw Exception(
            'You already have an active subscription. Please manage your existing subscription instead.',
          );
        }
      } catch (e) {
        // If error is our custom message, rethrow it
        if (e.toString().contains('already have an active subscription')) {
          rethrow;
        }
        // For other errors (e.g., network issues), log but continue
        // The database constraint will catch duplicates if this check fails
        LoggingService.warning(
          'Failed to check for existing subscription, continuing anyway',
          e,
        );
      }

      // Get price ID based on plan type
      final priceId = planType == 'premium'
          ? AppConstants.stripePremiumPlanPriceId
          : AppConstants.stripeBasicPlanPriceId;

      if (priceId.isEmpty) {
        throw Exception('Stripe price ID not configured for $planType plan');
      }

      // Step 1: Create or get Stripe customer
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

      // Step 2: Create Ephemeral Key for Payment Sheet (via Edge Function)
      // The Stripe-Version header is REQUIRED for ephemeral keys
      // Use a stable Stripe API version that matches Flutter Stripe SDK expectations
      String ephemeralKeySecret;
      try {
        final response = await SupabaseService.client.functions.invoke(
          'stripe-operations',
          body: {
            'action': 'create_ephemeral_key',
            'data': {
              'customerId': customerId,
              'stripeVersion': '2024-11-20.acacia', // Required for ephemeral key creation
            },
          },
        );

        if (response.status != 200) {
          final errorData = response.data as Map<String, dynamic>?;
          throw Exception(errorData?['error'] ?? 'Failed to create ephemeral key');
        }

        ephemeralKeySecret = response.data['secret'] as String;
      } catch (e) {
        LoggingService.error(
          'Failed to create ephemeral key',
          error: e,
        );
        rethrow;
      }

      // Step 3: Create subscription with payment_behavior: 'default_incomplete'
      // This creates a subscription that requires payment (via Edge Function)
      Map<String, dynamic> stripeSubscription;
      try {
        stripeSubscription = await StripeService.createSubscription(
          customerId: customerId,
          priceId: priceId,
          metadata: {
            'restaurant_id': restaurantId,
            'plan_type': planType,
          },
        );
      } catch (e) {
        LoggingService.error(
          'Failed to create Stripe subscription',
          error: e,
        );
        rethrow;
      }

      // Step 4: Extract Payment Intent client secret from invoice
      // Log subscription structure for debugging
      LoggingService.info('Subscription created successfully', {
        'subscription_id': stripeSubscription['id']?.toString(),
        'subscription_status': stripeSubscription['status']?.toString(),
        'subscription_keys': stripeSubscription.keys.toList().map((e) => e.toString()).toList(),
        'has_latest_invoice': stripeSubscription.containsKey('latest_invoice'),
      });

      final latestInvoice = stripeSubscription['latest_invoice'] as Map<String, dynamic>?;
      if (latestInvoice == null) {
        // Log subscription structure for debugging
        LoggingService.error(
          'Failed to get invoice from subscription',
          error: 'No latest_invoice in subscription response',
          context: {
            'subscription_id': stripeSubscription['id']?.toString(),
            'subscription_status': stripeSubscription['status']?.toString(),
            'subscription_keys': stripeSubscription.keys.toList().map((e) => e.toString()).toList(),
          },
        );
        throw Exception('Failed to get invoice from subscription');
      }

      // Log invoice structure for debugging
      LoggingService.info('Invoice retrieved', {
        'invoice_id': latestInvoice['id']?.toString(),
        'invoice_status': latestInvoice['status']?.toString(),
        'invoice_keys': latestInvoice.keys.toList().map((e) => e.toString()).toList(),
        'has_payment_intent': latestInvoice.containsKey('payment_intent'),
        'payment_intent_type': latestInvoice['payment_intent']?.runtimeType.toString(),
      });

      // Handle payment_intent - it might be null, a string ID, or an object
      dynamic paymentIntentData = latestInvoice['payment_intent'];

      if (paymentIntentData == null) {
        // Payment intent is null - try fetching invoice directly with expand
        LoggingService.warning(
          'Payment intent is null in invoice, attempting to fetch invoice directly',
        );
        
        final invoiceId = latestInvoice['id'] as String?;
        final invoiceStatus = latestInvoice['status'] as String?;
        
        if (invoiceId != null) {
          try {
            // First, try to fetch the invoice directly with payment_intent expanded
            final invoiceResponse = await SupabaseService.client.functions.invoke(
              'stripe-operations',
              body: {
                'action': 'get_invoice',
                'data': {'invoiceId': invoiceId},
              },
            );
            
            if (invoiceResponse.status == 200) {
              final fetchedInvoice = invoiceResponse.data as Map<String, dynamic>;
              paymentIntentData = fetchedInvoice['payment_intent'];
              
              LoggingService.info('Invoice fetched directly', {
                'invoice_id': fetchedInvoice['id']?.toString(),
                'invoice_status': fetchedInvoice['status']?.toString(),
                'has_payment_intent': fetchedInvoice.containsKey('payment_intent'),
                'payment_intent_type': fetchedInvoice['payment_intent']?.runtimeType.toString(),
              });
              
              // If still no payment intent and invoice is open/draft, try to finalize it
              if (paymentIntentData == null && 
                  (invoiceStatus == 'open' || invoiceStatus == 'draft')) {
                LoggingService.warning(
                  'Payment intent still missing, attempting to finalize invoice',
                );
                
                try {
                  final finalizeResponse = await SupabaseService.client.functions.invoke(
                    'stripe-operations',
                    body: {
                      'action': 'finalize_invoice',
                      'data': {'invoiceId': invoiceId},
                    },
                  );
                  
                  if (finalizeResponse.status == 200) {
                    final finalizedInvoice = finalizeResponse.data as Map<String, dynamic>;
                    paymentIntentData = finalizedInvoice['payment_intent'];
                    
                    final paymentIntentMap = finalizedInvoice['payment_intent'] as Map<String, dynamic>?;
                    LoggingService.info('Invoice finalized successfully', {
                      'invoice_id': finalizedInvoice['id']?.toString(),
                      'invoice_status': finalizedInvoice['status']?.toString(),
                      'has_payment_intent': finalizedInvoice.containsKey('payment_intent'),
                      'payment_intent_id': paymentIntentMap?['id']?.toString(),
                    });
                    
                    // Update latestInvoice with the finalized one
                    if (paymentIntentData != null) {
                      latestInvoice['payment_intent'] = paymentIntentData;
                    }
                  }
                } catch (finalizeError) {
                  LoggingService.warning('Could not finalize invoice', finalizeError);
                }
              } else if (paymentIntentData != null) {
                // Update latestInvoice with the fetched one
                latestInvoice['payment_intent'] = paymentIntentData;
              }
            }
          } catch (e) {
            LoggingService.warning('Could not fetch invoice directly', e);
          }
        }
        
        // If still null after fetching and finalizing, create a PaymentIntent manually
        if (paymentIntentData == null) {
          LoggingService.warning(
            'Payment intent still null, creating PaymentIntent manually',
          );
          
          final amount = latestInvoice['amount_due'] as int?;
          final currency = latestInvoice['currency'] as String? ?? 'cad';
          
          if (amount == null || amount <= 0) {
            LoggingService.error(
              'Cannot create PaymentIntent - invalid amount',
              error: 'Invoice amount_due is null or zero',
              context: {
                'invoice_id': latestInvoice['id']?.toString(),
                'amount_due': amount?.toString(),
              },
            );
            throw Exception('Invoice has no amount due');
          }
          
          try {
            final piResponse = await SupabaseService.client.functions.invoke(
              'stripe-operations',
              body: {
                'action': 'create_payment_intent_for_invoice',
                'data': {
                  'invoiceId': invoiceId,
                  'customerId': customerId,
                  'amount': amount,
                  'currency': currency,
                  'subscriptionId': stripeSubscription['id'],
                },
              },
            );
            
            if (piResponse.status == 200) {
              paymentIntentData = piResponse.data as Map<String, dynamic>;
              
              LoggingService.info('PaymentIntent created manually', {
                'payment_intent_id': paymentIntentData['id']?.toString(),
                'payment_intent_status': paymentIntentData['status']?.toString(),
                'amount': amount.toString(),
              });
            } else {
              final errorData = piResponse.data as Map<String, dynamic>?;
              throw Exception(errorData?['error'] ?? 'Failed to create PaymentIntent');
            }
          } catch (piError) {
            LoggingService.error(
              'Failed to create PaymentIntent manually',
              error: piError,
            );
            throw Exception(
              'Unable to initialize payment. Please try again or contact support.',
            );
          }
        }
      }

      // Store PaymentIntent ID if we created it manually (for verification later)
      String? manualPaymentIntentId;
      if (paymentIntentData is Map<String, dynamic>) {
        manualPaymentIntentId = paymentIntentData['id'] as String?;
        LoggingService.info('Storing PaymentIntent ID for verification', {
          'payment_intent_id': manualPaymentIntentId,
        });
      }

      // Extract client secret based on payment_intent type
      String? clientSecret;

      if (paymentIntentData is String) {
        // Payment intent is a string ID (not expanded) - we need to fetch it
        LoggingService.error(
          'Payment intent is not expanded (string ID instead of object)',
          error: 'Edge Function should expand payment_intent, but it returned a string ID instead',
          context: {
            'payment_intent_id': paymentIntentData.toString(),
            'invoice_id': latestInvoice['id']?.toString(),
          },
        );
        throw Exception(
          'Payment intent details are not available. This is a configuration issue. '
          'Please ensure the Edge Function expands payment_intent properly. '
          'Contact support if this issue persists.',
        );
      } else if (paymentIntentData is Map<String, dynamic>) {
        // Payment intent is an object (expanded) - extract client_secret
        LoggingService.info('Payment intent object retrieved', {
          'payment_intent_id': paymentIntentData['id']?.toString(),
          'payment_intent_status': paymentIntentData['status']?.toString(),
          'payment_intent_keys': paymentIntentData.keys.toList().map((e) => e.toString()).toList(),
          'has_client_secret': paymentIntentData.containsKey('client_secret'),
        });

        clientSecret = paymentIntentData['client_secret'] as String?;

        if (clientSecret == null || clientSecret.isEmpty) {
          LoggingService.error(
            'Payment intent object missing client_secret',
            error: 'Payment intent object does not contain client_secret field',
            context: {
              'payment_intent_id': paymentIntentData['id']?.toString(),
              'payment_intent_status': paymentIntentData['status']?.toString(),
              'payment_intent_keys': paymentIntentData.keys.toList().map((e) => e.toString()).toList(),
            },
          );
          throw Exception('Payment intent does not have a client secret');
        }
      } else {
        LoggingService.error(
          'Unexpected payment intent format',
          error: 'Payment intent has unexpected type: ${paymentIntentData.runtimeType}',
          context: {
            'type': paymentIntentData.runtimeType.toString(),
            'value': paymentIntentData.toString(),
            'invoice_id': latestInvoice['id']?.toString(),
          },
        );
        throw Exception('Unexpected payment intent format: ${paymentIntentData.runtimeType}');
      }

      LoggingService.info('Client secret extracted successfully', {
        'client_secret_length': clientSecret.length.toString(),
        'client_secret_prefix': clientSecret.substring(0, clientSecret.length > 20 ? 20 : clientSecret.length),
      });

      // Step 5: Initialize Payment Sheet
      try {
        await Stripe.instance.initPaymentSheet(
          paymentSheetParameters: SetupPaymentSheetParameters(
            paymentIntentClientSecret: clientSecret,
            customerId: customerId,
            customerEphemeralKeySecret: ephemeralKeySecret,
            merchantDisplayName: 'Restaurant Coupons',
          ),
        );
      } catch (e) {
        LoggingService.error(
          'Failed to initialize payment sheet',
          error: e,
        );
        rethrow;
      }

      // Step 6: Present Payment Sheet
      bool paymentSheetCompleted = false;
      try {
        await Stripe.instance.presentPaymentSheet();
        // If we get here, payment sheet completed successfully
        paymentSheetCompleted = true;
        LoggingService.info('✅ Payment Sheet completed successfully');
      } on StripeException catch (e) {
        // Handle Stripe-specific errors with proper error codes
        LoggingService.error(
          'Payment sheet error',
          error: e,
        );
        
        // Use proper error code instead of string matching
        switch (e.error.code) {
          case FailureCode.Canceled:
            throw PaymentCancelledException('Payment was cancelled by user');
          case FailureCode.Failed:
            throw PaymentFailedException('Payment failed: ${e.error.message}');
          case FailureCode.Timeout:
            throw PaymentTimeoutException('Payment timed out. Please try again.');
          default:
            throw PaymentException('Payment error: ${e.error.message ?? e.error.localizedMessage}');
        }
      } catch (e) {
        // Re-throw if already a PaymentException
        if (e is PaymentCancelledException || 
            e is PaymentFailedException || 
            e is PaymentTimeoutException ||
            e is PaymentException) {
          rethrow;
        }
        
        // For other exceptions, wrap in PaymentException
        LoggingService.error(
          'Unexpected payment error',
          error: e,
        );
        throw PaymentException('An unexpected error occurred during payment: ${e.toString()}');
      }

      // Step 7: Verify payment was successful
      // If payment sheet completed without error, payment succeeded
      // We still verify via PaymentIntent for extra confirmation
      bool paymentVerified = paymentSheetCompleted; // Trust payment sheet completion
      Map<String, dynamic> updatedSubscription = stripeSubscription;
      
      // Verify PaymentIntent status after payment sheet completes (for confirmation)
      if (manualPaymentIntentId != null && paymentSheetCompleted) {
        // We created PaymentIntent manually - check it directly after payment
        try {
          LoggingService.info('Verifying manually created PaymentIntent after payment', {
            'payment_intent_id': manualPaymentIntentId,
          });
          
          // Wait a moment for Stripe to process the payment
          await Future.delayed(const Duration(milliseconds: 500));
          
          // Fetch PaymentIntent directly via Edge Function
          final piResponse = await SupabaseService.client.functions.invoke(
            'stripe-operations',
            body: {
              'action': 'get_payment_intent',
              'data': {'paymentIntentId': manualPaymentIntentId},
            },
          );
          
          if (piResponse.status == 200) {
            final paymentIntent = piResponse.data as Map<String, dynamic>;
            final paymentStatus = paymentIntent['status'] as String?;
            
            LoggingService.info('PaymentIntent status checked after payment', {
              'payment_intent_id': manualPaymentIntentId,
              'status': paymentStatus,
            });
            
            if (paymentStatus == 'succeeded') {
              paymentVerified = true;
              LoggingService.info('✅ Payment verified via PaymentIntent - status: succeeded');
            } else if (paymentStatus == 'processing') {
              paymentVerified = true; // Payment is processing, treat as success
              LoggingService.info('✅ Payment verified via PaymentIntent - status: processing');
            } else if (paymentStatus == 'requires_payment_method') {
              // Payment sheet completed but payment method wasn't saved - this shouldn't happen
              LoggingService.warning('PaymentIntent still requires payment method after payment sheet');
            } else if (paymentStatus == 'requires_confirmation') {
              // Payment needs confirmation - shouldn't happen after payment sheet
              LoggingService.warning('PaymentIntent requires confirmation after payment sheet');
            }
          }
        } catch (e) {
          LoggingService.warning('Could not verify PaymentIntent directly after payment', e);
          // Continue - we'll check subscription status as fallback
        }
      }
      
      // If not verified via PaymentIntent, check subscription status
      if (!paymentVerified) {
        try {
          updatedSubscription = await StripeService.getSubscription(
            stripeSubscription['id'] as String,
          );
          
          // Check payment intent status from subscription's invoice
          final latestInvoice = updatedSubscription['latest_invoice'] as Map<String, dynamic>?;
          if (latestInvoice != null) {
            final paymentIntent = latestInvoice['payment_intent'] as Map<String, dynamic>?;
            if (paymentIntent != null) {
              final paymentStatus = paymentIntent['status'] as String?;
              if (paymentStatus == 'succeeded') {
                paymentVerified = true;
              } else if (paymentStatus != 'succeeded' && 
                         paymentStatus != 'processing' &&
                         paymentStatus != 'requires_payment_method') {
                throw Exception('Payment not completed. Status: $paymentStatus');
              }
            }
          }
          
          // Also check subscription status
          final subStatus = updatedSubscription['status'] as String?;
          if (subStatus == 'active' || subStatus == 'trialing') {
            paymentVerified = true;
          }
        } catch (e) {
          LoggingService.error(
            'Failed to verify payment status from subscription',
            error: e,
          );
          // If verification fails, still try to save subscription
          // The webhook will update it later if payment succeeds
          updatedSubscription = stripeSubscription;
        }
      }

      // Step 8: Save subscription to database (even if status is incomplete - webhook will update it)
      // Use the updated subscription status from Stripe
      final finalStatus = updatedSubscription['status'] as String? ?? 'incomplete';
      
      // If status is still incomplete, wait a moment for webhook to process, then check again
      if (finalStatus == 'incomplete' || finalStatus == 'incomplete_expired') {
        // Wait a moment for webhook to process, then check again
        await Future.delayed(const Duration(seconds: 2));
        try {
          final retrySubscription = await StripeService.getSubscription(
            stripeSubscription['id'] as String,
          );
          final retryStatus = retrySubscription['status'] as String? ?? 'incomplete';
          if (retryStatus == 'active' || retryStatus == 'trialing') {
            updatedSubscription = retrySubscription;
          }
          // If still incomplete, continue anyway - webhook will update it
        } catch (e) {
          // If retry fails, continue anyway - webhook will handle it
          LoggingService.warning(
            'Could not verify subscription status after payment, but payment was confirmed. Webhook will update status.',
            e,
          );
        }
      }

      // Save subscription to database (even if status is incomplete - webhook will update it)
      // Handle nullable timestamp fields with fallbacks
      final currentPeriodStart = updatedSubscription['current_period_start'] as int? 
          ?? stripeSubscription['current_period_start'] as int?
          ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000);
      final currentPeriodEnd = updatedSubscription['current_period_end'] as int?
          ?? stripeSubscription['current_period_end'] as int?
          ?? (DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch ~/ 1000);
      
      // Determine final status: if payment was verified, mark as active even if Stripe says incomplete
      // This handles the case where we manually created PaymentIntent (not linked to invoice)
      String finalSubscriptionStatus;
      if (paymentVerified) {
        // Payment succeeded - mark as active even if Stripe subscription is incomplete
        // The manually created PaymentIntent succeeded, so subscription should be active
        finalSubscriptionStatus = 'active';
        LoggingService.info('Payment verified - marking subscription as active', {
          'stripe_subscription_status': updatedSubscription['status'] as String? ?? 'unknown',
          'payment_verified': true,
        });
      } else {
        // Payment not verified - use Stripe's status
        finalSubscriptionStatus = updatedSubscription['status'] as String? ?? stripeSubscription['status'] as String? ?? 'incomplete';
      }
      
      final subscription = await _repository.createSubscription({
        'restaurant_id': restaurantId,
        'stripe_subscription_id': updatedSubscription['id'] as String? ?? stripeSubscription['id'] as String,
        'stripe_customer_id': customerId,
        'plan_type': planType,
        'status': finalSubscriptionStatus, // Use our determined status
        'current_period_start': DateTime.fromMillisecondsSinceEpoch(
          currentPeriodStart * 1000,
        ).toIso8601String(),
        'current_period_end': DateTime.fromMillisecondsSinceEpoch(
          currentPeriodEnd * 1000,
        ).toIso8601String(),
        'cancel_at_period_end': updatedSubscription['cancel_at_period_end'] as bool? ?? false,
      });

      // Only throw exception if payment wasn't verified AND subscription is incomplete
      if ((subscription.status == 'incomplete' || subscription.status == 'incomplete_expired') && 
          !paymentVerified) {
        throw PaymentProcessingException('Payment is still processing. Your subscription will be activated shortly.');
      }
      
      // Payment was verified and subscription is now active
      if (paymentVerified) {
        LoggingService.info('✅ Subscription created successfully with verified payment', {
          'subscription_id': subscription.id,
          'status': subscription.status,
        });
      }

      return subscription;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create subscription with payment sheet',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'creating subscription',
      ));
    }
  }
}

