import 'package:flutter/material.dart';
import '../features/restaurant/dashboard/restaurant_dashboard_screen.dart';
import '../features/restaurant/dashboard/create_restaurant_screen.dart';
import '../features/restaurant/dashboard/edit_restaurant_screen.dart';
import '../features/restaurant/dashboard/create_coupon_screen.dart';
import '../features/restaurant/dashboard/edit_coupon_screen.dart';
import '../models/restaurant.dart';

class RestaurantRoutes {
  static const String dashboard = '/restaurant-dashboard';
  static const String createRestaurant = '/create-restaurant';
  static const String editRestaurant = '/edit-restaurant';
  static const String createCoupon = '/create-coupon';
  static const String editCoupon = '/edit-coupon';

  static Map<String, WidgetBuilder> getRoutes() {
    return {
      dashboard: (context) => const RestaurantDashboardScreen(),
      createRestaurant: (context) => const CreateRestaurantScreen(),
      createCoupon: (context) => const CreateCouponScreen(),
    };
  }

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case editRestaurant:
        final restaurant = settings.arguments as Restaurant;
        return MaterialPageRoute(
          builder: (context) => EditRestaurantScreen(restaurant: restaurant),
        );
      case editCoupon:
        final couponId = settings.arguments as String;
        return MaterialPageRoute(
          builder: (context) => EditCouponScreen(couponId: couponId),
        );
      default:
        return null;
    }
  }
}
