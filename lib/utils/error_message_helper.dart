import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/shared/network_service.dart';

/// Helper class to generate user-friendly error messages from exceptions
class ErrorMessageHelper {
  /// Convert an exception to a user-friendly error message
  static String getUserFriendlyMessage(dynamic error, String operation) {
    if (error == null) {
      return 'An unexpected error occurred while $operation. Please try again.';
    }

    // Check for network errors first
    if (NetworkService.isNetworkError(error)) {
      return 'Unable to connect to the server. Please check your internet connection and try again.';
    }

    // Check for Supabase AuthException - invalid login credentials
    if (error is AuthException) {
      final errorMessage = error.message.toLowerCase();
      final operationLower = operation.toLowerCase();
      
      // Check if this is a login operation and credentials are invalid
      if ((operationLower.contains('signing in') || 
           operationLower.contains('log in') ||
           operationLower.contains('login')) &&
          (errorMessage.contains('invalid login credentials') ||
           errorMessage.contains('invalid credentials') ||
           errorMessage.contains('email not found') ||
           errorMessage.contains('user not found') ||
           errorMessage.contains('wrong password') ||
           errorMessage.contains('incorrect password') ||
           errorMessage.contains('invalid email or password'))) {
        return 'It looks like you haven\'t created an account yet. Please create an account to get started!';
      }
      
      // Handle other auth errors
      if (errorMessage.contains('email not confirmed') ||
          errorMessage.contains('email not verified')) {
        return 'Please verify your email address before signing in. Check your inbox for a verification link.';
      }
      
      // Generic auth error
      return 'Authentication error: ${error.message}. Please try again.';
    }

    // Check for Supabase/Postgrest specific errors
    if (error is PostgrestException) {
      final code = error.code;
      final message = error.message;
      
      // Authentication errors
      if (code == 'PGRST301' || code == '42501' || message.toLowerCase().contains('permission denied')) {
        return 'You don\'t have permission to $operation. Please sign in and try again.';
      }
      
      // Not found errors
      if (code == 'PGRST116' || code == '42P01' || message.toLowerCase().contains('does not exist')) {
        return 'The requested item was not found. It may have been removed or doesn\'t exist.';
      }
      
      // Constraint violations
      if (code == '23505' || message.toLowerCase().contains('duplicate key')) {
        return 'This item already exists. Please check and try again.';
      }
      
      // Foreign key violations
      if (code == '23503' || message.toLowerCase().contains('foreign key')) {
        return 'Cannot $operation because a related item is missing. Please try again later.';
      }
      
      // Generic database error
      return 'Database error: $message. Please try again.';
    }

    // Check for SupabaseNotInitializedException
    if (error.toString().contains('SupabaseNotInitializedException') ||
        error.toString().contains('Database connection failed')) {
      return 'Unable to connect to the database. Please check your internet connection and restart the app.';
    }

    // Check for authentication errors
    final errorString = error.toString().toLowerCase();
    final operationLower = operation.toLowerCase();
    
    // Fix #16: Subscription-specific error handling
    // Check for subscription-related errors
    if (errorString.contains('subscription') || operationLower.contains('subscription')) {
      // No active subscription
      if (errorString.contains('has_active_subscription') ||
          errorString.contains('no active subscription') ||
          errorString.contains('subscription required') ||
          errorString.contains('subscription expired') ||
          errorString.contains('subscription not found')) {
        if (operationLower.contains('create') && operationLower.contains('coupon')) {
          return 'You need an active subscription to create coupons. Please subscribe to a plan to continue.';
        }
        if (operationLower.contains('update') && operationLower.contains('restaurant')) {
          return 'An active subscription is required to edit restaurant information. Please subscribe to a plan to continue.';
        }
        return 'An active subscription is required. Please subscribe to a plan to continue.';
      }
      
      // Subscription limit reached
      if (errorString.contains('limit') || errorString.contains('reached') || 
          errorString.contains('exceeded') || errorString.contains('quota')) {
        if (operationLower.contains('coupon')) {
          return 'You have reached your coupon creation limit. Upgrade to Premium for unlimited coupons.';
        }
        return 'You have reached your subscription limit. Please upgrade your plan or wait until your limit resets.';
      }
      
      // Duplicate subscription
      if (errorString.contains('duplicate') || errorString.contains('already exists') ||
          errorString.contains('idx_subscriptions_unique_active_restaurant')) {
        return 'You already have an active subscription. Please manage your existing subscription instead.';
      }
      
      // Payment/subscription processing errors
      if (errorString.contains('payment') || errorString.contains('stripe')) {
        if (errorString.contains('processing') || errorString.contains('pending')) {
          return 'Your payment is being processed. Your subscription will be activated shortly.';
        }
        if (errorString.contains('failed') || errorString.contains('declined')) {
          return 'Payment failed. Please check your payment method and try again.';
        }
        if (errorString.contains('cancel')) {
          return 'Payment was cancelled. Please try again to complete your subscription.';
        }
        return 'There was an issue processing your payment. Please try again or contact support.';
      }
      
      // Subscription not found
      if (errorString.contains('subscription not found') || 
          (operationLower.contains('subscription') && errorString.contains('not found'))) {
        return 'Subscription not found. It may have been removed or doesn\'t exist.';
      }
      
      // Generic subscription error
      if (operationLower.contains('subscription')) {
        return 'Unable to complete subscription operation. Please try again or contact support if the issue persists.';
      }
    }
    
    // Check for invalid login credentials in string format (for login operations)
    if ((operationLower.contains('signing in') || 
         operationLower.contains('log in') ||
         operationLower.contains('login')) &&
        (errorString.contains('invalid login credentials') ||
         errorString.contains('invalid credentials') ||
         errorString.contains('email not found') ||
         errorString.contains('user not found') ||
         errorString.contains('wrong password') ||
         errorString.contains('incorrect password') ||
         errorString.contains('invalid email or password'))) {
      return 'It looks like you haven\'t created an account yet. Please create an account to get started!';
    }
    
    if (errorString.contains('not authenticated') ||
        errorString.contains('unauthorized') ||
        errorString.contains('sign in') ||
        errorString.contains('authentication')) {
      return 'Please sign in to $operation.';
    }

    // Check for timeout errors
    if (errorString.contains('timeout') || errorString.contains('timed out')) {
      return 'The request took too long. Please check your internet connection and try again.';
    }

    // Check for parsing errors
    if (errorString.contains('parse') ||
        errorString.contains('format') ||
        errorString.contains('invalid') ||
        errorString.contains('type')) {
      return 'Unable to process the data. This may be due to a server issue. Please try again later.';
    }

    // Generic error - include operation context
    final errorMessage = error.toString();
    // Try to extract a meaningful message from the error
    if (errorMessage.length > 100) {
      return 'An error occurred while $operation. Please try again.';
    }
    
    // If error message is short and meaningful, use it
    if (!errorMessage.contains('Exception:') && 
        !errorMessage.contains('Error:') &&
        errorMessage.length < 80) {
      return errorMessage;
    }
    
    // Default user-friendly message
    return 'Unable to $operation. Please try again.';
  }

  /// Get a user-friendly error message for a specific operation
  static String getOperationErrorMessage(String operation, dynamic error) {
    return getUserFriendlyMessage(error, operation);
  }
}

