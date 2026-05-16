import 'package:supabase_flutter/supabase_flutter.dart';
import '../shared/supabase_service.dart';
import '../shared/logging_service.dart';

class AnalyticsService {
  final SupabaseClient _client = SupabaseService.client;

  /// Get analytics summary (total views and redemptions)
  Future<Map<String, dynamic>> getAnalyticsSummary({
    required String restaurantId,
    required String period, // 'day', 'week', 'month'
  }) async {
    try {
      final response = await _client.rpc(
        'get_analytics_summary',
        params: {
          'p_restaurant_id': restaurantId,
          'p_period': period,
        },
      );

      return response as Map<String, dynamic>;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to get analytics summary',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Get redemptions over time
  Future<List<Map<String, dynamic>>> getRedemptionsOverTime({
    required String restaurantId,
    required String period,
  }) async {
    try {
      final response = await _client.rpc(
        'get_redemptions_over_time',
        params: {
          'p_restaurant_id': restaurantId,
          'p_period': period,
        },
      );

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      LoggingService.error('Failed to get redemptions over time', error: e);
      return [];
    }
  }

  /// Get coupon views over time
  Future<List<Map<String, dynamic>>> getCouponViewsOverTime({
    required String restaurantId,
    required String period,
  }) async {
    try {
      final response = await _client.rpc(
        'get_coupon_views_over_time',
        params: {
          'p_restaurant_id': restaurantId,
          'p_period': period,
        },
      );

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      LoggingService.error('Failed to get coupon views over time', error: e);
      return [];
    }
  }

  /// Get top performing coupons (by redemptions)
  Future<List<Map<String, dynamic>>> getTopPerformingCoupons({
    required String restaurantId,
    required String period,
    int limit = 10,
  }) async {
    try {
      final response = await _client.rpc(
        'get_top_performing_coupons',
        params: {
          'p_restaurant_id': restaurantId,
          'p_period': period,
          'p_limit': limit,
        },
      );

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      LoggingService.error('Failed to get top performing coupons', error: e);
      return [];
    }
  }

  /// Get most saved coupons
  Future<List<Map<String, dynamic>>> getMostSavedCoupons({
    required String restaurantId,
    required String period,
    int limit = 10,
  }) async {
    try {
      final response = await _client.rpc(
        'get_most_saved_coupons',
        params: {
          'p_restaurant_id': restaurantId,
          'p_period': period,
          'p_limit': limit,
        },
      );

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      LoggingService.error('Failed to get most saved coupons', error: e);
      return [];
    }
  }

  /// Track coupon view
  Future<void> trackCouponView({
    required String couponId,
    String? userId,
    String? viewSource,
  }) async {
    try {
      await _client.from('coupon_views').insert({
        'coupon_id': couponId,
        'user_id': userId,
        'view_source': viewSource ?? 'unknown',
      });
    } catch (e) {
      // Silently fail - analytics shouldn't break the app
      LoggingService.warning('Failed to track coupon view', e);
    }
  }
}

