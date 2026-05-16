import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConstants {
  // App Info
  static const String appName = 'Restaurant Coupons';
  static const String appVersion = '1.0.0';
  
  // Supabase Configuration - Load from environment variables with fallback
  static String get supabaseUrl {
    final url = dotenv.env['SUPABASE_URL'];
    if (url == null || url.isEmpty) {
      throw Exception('Environment variable SUPABASE_URL is missing.');
    }
    return url;
  }

  static String get supabaseAnonKey {
    final key = dotenv.env['SUPABASE_ANON_KEY'];
    if (key == null || key.isEmpty) {
      throw Exception('Environment variable SUPABASE_ANON_KEY is missing.');
    }
    return key;
  }
  
  // API Endpoints (if using custom backend)
  static const String baseUrl = 'YOUR_BASE_URL';
  
  // Pagination
  static const int itemsPerPage = 20;
  
  // Coupon
  static const int maxCouponImageSizeMB = 5;
  static const List<String> discountTypes = ['percent', 'fixed', 'bogo'];
  
  // Date Formats
  static const String dateFormat = 'MMM dd, yyyy';
  static const String dateTimeFormat = 'MMM dd, yyyy HH:mm';
  
  // Storage Buckets
  static const String restaurantImagesBucket = 'restaurant-images';
  static const String couponImagesBucket = 'coupon-images';
  static const String menuImagesBucket = 'menu-images';
  
  // Stripe Configuration
  static String get stripePublishableKey {
    final key = dotenv.env['STRIPE_PUBLISHABLE_KEY'];
    if (key == null || key.isEmpty) {
      throw Exception('Environment variable STRIPE_PUBLISHABLE_KEY is missing.');
    }
    return key;
  }
  
  // Stripe Secret Key - No longer used in client code
  // All operations requiring secret key are handled via Supabase Edge Functions
  // This getter is kept for backward compatibility but should not be used
  @Deprecated('Use Supabase Edge Functions instead. Secret key should never be in client code.')
  static String get stripeSecretKey {
    throw UnimplementedError(
      'Stripe secret key operations must use Supabase Edge Functions. '
      'Do not use this getter in client code.',
    );
  }
  
  // Stripe Product IDs (to be set after creating products in Stripe Dashboard)
  static String get stripeBasicPlanPriceId {
    return dotenv.env['STRIPE_BASIC_PLAN_PRICE_ID'] ?? '';
  }
  
  static String get stripePremiumPlanPriceId {
    return dotenv.env['STRIPE_PREMIUM_PLAN_PRICE_ID'] ?? '';
  }
  
  static String get stripeRecurringCouponsAddonPriceId {
    return dotenv.env['STRIPE_RECURRING_COUPONS_ADDON_PRICE_ID'] ?? '';
  }
}
