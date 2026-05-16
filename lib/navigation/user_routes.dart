import 'package:flutter/material.dart';
import '../features/user/home/home_screen.dart';
import '../features/user/coupons/coupon_details_screen.dart';
import '../features/user/restaurants/restaurant_details_screen.dart';
import '../features/user/search/advanced_search_screen.dart';
import '../features/user/profile/profile_screen.dart';
import '../features/user/profile/edit_profile_screen.dart';
import '../features/user/saved/saved_screen.dart';
import '../features/user/notifications/notifications_screen.dart';
import '../features/user/settings/privacy_policy_screen.dart';
import '../features/user/settings/terms_of_service_screen.dart';
import '../features/user/settings/help_support_screen.dart';
import '../models/user_profile.dart';

class UserRoutes {
  static const String home = '/home';
  static const String couponDetails = '/coupon-details';
  static const String restaurantDetails = '/restaurant-details';
  static const String search = '/search';
  static const String profile = '/profile';
  static const String editProfile = '/edit-profile';
  static const String savedCoupons = '/saved-coupons';
  static const String notifications = '/notifications';
  static const String privacyPolicy = '/privacy-policy';
  static const String termsOfService = '/terms-of-service';
  static const String helpSupport = '/help-support';

  static Map<String, WidgetBuilder> getRoutes() {
    return {
      home: (context) => const HomeScreen(),
      search: (context) => const AdvancedSearchScreen(),
      profile: (context) => const ProfileScreen(),
      savedCoupons: (context) => const SavedScreen(),
      notifications: (context) => const NotificationsScreen(),
      privacyPolicy: (context) => const PrivacyPolicyScreen(),
      termsOfService: (context) => const TermsOfServiceScreen(),
      helpSupport: (context) => const HelpSupportScreen(),
    };
  }

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case couponDetails:
        final couponId = settings.arguments as String;
        return MaterialPageRoute(
          builder: (context) => CouponDetailsScreen(couponId: couponId),
        );
      case restaurantDetails:
        final restaurantId = settings.arguments as String;
        return MaterialPageRoute(
          builder: (context) => RestaurantDetailsScreen(restaurantId: restaurantId),
        );
      case editProfile:
        final profile = settings.arguments as UserProfile;
        return MaterialPageRoute(
          builder: (context) => EditProfileScreen(profile: profile),
        );
      default:
        return null;
    }
  }
}
