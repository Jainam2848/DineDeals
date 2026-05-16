import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/coupon.dart';
import '../../models/restaurant.dart';
import '../shared/supabase_service.dart';
import '../shared/logging_service.dart';
import '../../utils/date_time_helper.dart';

class RestaurantDashboardService {
  final SupabaseClient _client = SupabaseService.client;

  // Get restaurant owned by current user
  Future<Restaurant?> getRestaurantByOwner() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        if (kDebugMode) {
          debugPrint('❌ getRestaurantByOwner: No authenticated user');
        }
        return null;
      }

      if (kDebugMode) {
        LoggingService.debug('getRestaurantByOwner: Fetching restaurant for user: $userId');
      }
      
      final response = await _client
          .from('restaurants')
          .select()
          .eq('owner_id', userId)
          .maybeSingle();

      if (response == null) {
        if (kDebugMode) {
          LoggingService.warning('getRestaurantByOwner: No restaurant found for user: $userId');
        }
        return null;
      }
      
      if (kDebugMode) {
        LoggingService.info('getRestaurantByOwner: Restaurant found: ${response['id']} - ${response['name']}');
      }
      return Restaurant.fromJson(response);
    } catch (e) {
      if (kDebugMode) {
        LoggingService.error('Error fetching restaurant by owner', error: e);
      }
      return null;
    }
  }

  // Get all coupons for restaurant owned by current user
  Future<List<Coupon>> getRestaurantCoupons() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return [];

      // First get the restaurant
      final restaurant = await getRestaurantByOwner();
      if (restaurant == null) return [];

      // Then get coupons for that restaurant
      final response = await _client
          .from('coupons')
          .select()
          .eq('restaurant_id', restaurant.id)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => Coupon.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (kDebugMode) {
        LoggingService.error('Error fetching restaurant coupons', error: e);
      }
      return [];
    }
  }

  // Get dashboard statistics
  Future<Map<String, dynamic>?> getDashboardStats() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return null;

      final restaurant = await getRestaurantByOwner();
      if (restaurant == null) return null;

      final couponsResponse = await _client
          .from('coupons')
          .select()
          .eq('restaurant_id', restaurant.id);

      final coupons = (couponsResponse as List)
          .map((json) => Coupon.fromJson(json as Map<String, dynamic>))
          .toList();

      final totalCoupons = coupons.length;
      final activeCoupons = coupons.where((c) {
        return c.isActive && c.endAt.isAfter(DateTime.now());
      }).length;

      // Get total redemptions
      final couponIds = coupons.map((c) => c.id).toList();
      final redemptionsResponse = await _client
          .from('coupon_redemptions')
          .select()
          .inFilter('coupon_id', couponIds);

      final totalRedemptions = (redemptionsResponse as List).length;

      return {
        'total_coupons': totalCoupons,
        'active_coupons': activeCoupons,
        'total_redemptions': totalRedemptions,
      };
    } catch (e) {
      if (kDebugMode) {
        LoggingService.error('Error fetching dashboard stats', error: e);
      }
      return null;
    }
  }

  // Get analytics data
  Future<Map<String, dynamic>?> getAnalytics() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return null;

      final restaurant = await getRestaurantByOwner();
      if (restaurant == null) return null;

      // Get all coupons
      final couponsResponse = await _client
          .from('coupons')
          .select()
          .eq('restaurant_id', restaurant.id);

      final coupons = (couponsResponse as List)
          .map((json) => Coupon.fromJson(json as Map<String, dynamic>))
          .toList();

      if (coupons.isEmpty) {
        return {
          'total_redemptions': 0,
          'redemptions_this_month': 0,
          'redemptions_this_week': 0,
          'popular_coupons': [],
        };
      }

      final couponIds = coupons.map((c) => c.id).toList();

      // Get all redemptions
      final redemptionsResponse = await _client
          .from('coupon_redemptions')
          .select()
          .inFilter('coupon_id', couponIds);

      final redemptions = redemptionsResponse as List;

      final now = DateTime.now();
      final startOfMonth = DateTime(now.year, now.month, 1);
      final startOfWeek = now.subtract(Duration(days: now.weekday - 1));

      final redemptionsThisMonth = redemptions.where((r) {
        final redeemedAtString = r['redeemed_at'] as String?;
        if (redeemedAtString == null) return false;
        try {
          final redeemedAt = DateTimeHelper.parseRequiredDateTime(
            redeemedAtString,
            fieldName: 'redeemed_at',
          );
          return redeemedAt.isAfter(startOfMonth);
        } catch (e) {
          // Log error but exclude from count
          LoggingService.warning('Failed to parse redeemed_at for redemption', e);
          return false;
        }
      }).length;

      final redemptionsThisWeek = redemptions.where((r) {
        final redeemedAtString = r['redeemed_at'] as String?;
        if (redeemedAtString == null) return false;
        try {
          final redeemedAt = DateTimeHelper.parseRequiredDateTime(
            redeemedAtString,
            fieldName: 'redeemed_at',
          );
          return redeemedAt.isAfter(startOfWeek);
        } catch (e) {
          // Log error but exclude from count
          LoggingService.warning('Failed to parse redeemed_at for redemption', e);
          return false;
        }
      }).length;

      // Get popular coupons
      final redemptionCounts = <String, int>{};
      for (var redemption in redemptions) {
        final couponId = redemption['coupon_id'] as String;
        redemptionCounts[couponId] = (redemptionCounts[couponId] ?? 0) + 1;
      }

      final popularCoupons = redemptionCounts.entries
          .map((entry) {
            final coupon = coupons.firstWhere(
              (c) => c.id == entry.key,
              orElse: () => throw Exception('Coupon not found: ${entry.key}'),
            );
            return {
              'id': coupon.id,
              'title': coupon.title,
              'redemptions': entry.value,
            };
          })
          .toList()
        ..sort((a, b) => (b['redemptions'] as int).compareTo(a['redemptions'] as int));

      return {
        'total_redemptions': redemptions.length,
        'redemptions_this_month': redemptionsThisMonth,
        'redemptions_this_week': redemptionsThisWeek,
        'popular_coupons': popularCoupons.take(5).toList(),
      };
    } catch (e) {
      if (kDebugMode) {
        LoggingService.error('Error fetching analytics', error: e);
      }
      return null;
    }
  }
}

