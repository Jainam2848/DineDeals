import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/coupon.dart';
import '../../models/restaurant.dart';
import '../shared/supabase_service.dart';

class SavedRepository {
  final SupabaseClient _client = SupabaseService.client;

  String _requireUserId() {
    final userId = SupabaseService.currentUserId;
    if (userId == null) {
      throw Exception('Please sign in to save items.');
    }
    return userId;
  }

  Future<void> saveCoupon(String couponId) async {
    final userId = _requireUserId();
    await _client.from('saved_coupons').upsert({
      'user_id': userId,
      'coupon_id': couponId,
    }, onConflict: 'user_id,coupon_id');
  }

  Future<void> unsaveCoupon(String couponId) async {
    final userId = _requireUserId();
    await _client
        .from('saved_coupons')
        .delete()
        .eq('user_id', userId)
        .eq('coupon_id', couponId);
  }

  Future<void> saveRestaurant(String restaurantId) async {
    final userId = _requireUserId();
    await _client.from('saved_restaurants').upsert({
      'user_id': userId,
      'restaurant_id': restaurantId,
    }, onConflict: 'user_id,restaurant_id');
  }

  Future<void> unsaveRestaurant(String restaurantId) async {
    final userId = _requireUserId();
    await _client
        .from('saved_restaurants')
        .delete()
        .eq('user_id', userId)
        .eq('restaurant_id', restaurantId);
  }

  Future<List<Coupon>> fetchSavedCoupons() async {
    final userId = SupabaseService.currentUserId;
    if (userId == null) return [];

    try {
      final response = await _client
          .from('saved_coupons')
          .select('''
            coupon_id,
            coupons!inner(
              *,
              restaurants!inner(
                name,
                image_url,
                cover_image_url,
                address,
                city,
                state,
                cuisine_type,
                categories
              )
            )
          ''')
          .eq('user_id', userId)
          .order('saved_at', ascending: false);

      return (response as List).map((item) {
        final couponData = item['coupons'] as Map<String, dynamic>;
        final restaurant = couponData['restaurants'] as Map<String, dynamic>;
        return Coupon.fromJson({
          ...couponData,
          'restaurant_name': restaurant['name'],
          'restaurant_image_url': restaurant['image_url'],
          'restaurant_cover_image_url': restaurant['cover_image_url'],
          'restaurant_address': restaurant['address'],
          'restaurant_city': restaurant['city'],
          'restaurant_state': restaurant['state'],
          'restaurant_cuisine_type': restaurant['cuisine_type'],
          'restaurant_categories': restaurant['categories'],
        });
      }).toList();
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST205') return [];
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error fetching saved coupons: $e');
      }
      rethrow;
    }
  }

  Future<List<Restaurant>> fetchSavedRestaurants() async {
    final userId = SupabaseService.currentUserId;
    if (userId == null) return [];

    try {
      final response = await _client
          .from('saved_restaurants')
          .select('''
            restaurant_id,
            restaurants!inner(*)
          ''')
          .eq('user_id', userId)
          .order('saved_at', ascending: false);

      return (response as List)
          .map((item) => Restaurant.fromJson(item['restaurants']))
          .toList();
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST205') return [];
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error fetching saved restaurants: $e');
      }
      rethrow;
    }
  }

  Future<bool> isCouponSaved(String couponId) async {
    final userId = SupabaseService.currentUserId;
    if (userId == null) return false;

    final response = await _client
        .from('saved_coupons')
        .select('coupon_id')
        .eq('user_id', userId)
        .eq('coupon_id', couponId)
        .limit(1);
    return (response as List).isNotEmpty;
  }

  Future<bool> isRestaurantSaved(String restaurantId) async {
    final userId = SupabaseService.currentUserId;
    if (userId == null) return false;

    final response = await _client
        .from('saved_restaurants')
        .select('restaurant_id')
        .eq('user_id', userId)
        .eq('restaurant_id', restaurantId)
        .limit(1);
    return (response as List).isNotEmpty;
  }
}
