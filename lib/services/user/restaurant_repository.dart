import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/restaurant.dart';
import '../shared/supabase_service.dart';
import '../../utils/error_message_helper.dart';

class RestaurantRepository {
  final SupabaseClient _client = SupabaseService.client;

  // Sanitize search query to prevent SQL injection
  String _sanitizeSearchQuery(String query) {
    // Escape special characters used in SQL LIKE patterns
    return query
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_')
        .trim();
  }

  // Fetch featured restaurants
  Future<List<Restaurant>> fetchFeaturedRestaurants({
    int limit = 10,
  }) async {
    try {
      final response = await _client
          .from('restaurants')
          .select()
          .eq('is_featured', true)
          .eq('verified', true)
          .order('created_at', ascending: false)
          .limit(limit);

      return (response as List).map((json) => Restaurant.fromJson(json)).toList();
    } catch (e) {
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading featured restaurants'));
    }
  }

  // Fetch all restaurants (including unverified for now - can filter later if needed)
  // Uses application-level prioritization (premium restaurants first, then by recency)
  Future<List<Restaurant>> fetchRestaurants({
    int limit = 20,
    int offset = 0,
    bool verifiedOnly = false,
  }) async {
    return _fetchRestaurantsFallback(limit: limit, offset: offset, verifiedOnly: verifiedOnly);
  }
  
  // Fallback method using simple ordering (if scoring function not available)
  Future<List<Restaurant>> _fetchRestaurantsFallback({
    int limit = 20,
    int offset = 0,
    bool verifiedOnly = false,
  }) async {
    var query = _client.from('restaurants').select();
    
    if (verifiedOnly) {
      query = query.eq('verified', true);
    }
    
    final response = await query
        .order('is_featured', ascending: false)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    
    return (response as List).map((json) => Restaurant.fromJson(json)).toList();
  }

  // Fetch restaurant by ID
  Future<Restaurant> fetchRestaurantById(String restaurantId) async {
    try {
      final response = await _client
          .from('restaurants')
          .select()
          .eq('id', restaurantId)
          .maybeSingle();

      // Check if restaurant was found
      if (response == null) {
        throw Exception('Restaurant not found');
      }

      return Restaurant.fromJson(response);
    } catch (e) {
      // Check for "not found" errors
      if (e.toString().contains('PGRST116') || 
          e.toString().contains('0 rows') ||
          e.toString().contains('not found')) {
        throw Exception('This restaurant is no longer available. It may have been removed.');
      }
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading restaurant details'));
    }
  }

  // Batch fetch restaurants by IDs (optimized to avoid N+1 queries)
  Future<Map<String, Restaurant>> fetchRestaurantsByIds(List<String> restaurantIds) async {
    try {
      if (restaurantIds.isEmpty) return {};
      
      final response = await _client
          .from('restaurants')
          .select()
          .inFilter('id', restaurantIds);

      final restaurantMap = <String, Restaurant>{};
      for (var json in response as List) {
        try {
          final restaurant = Restaurant.fromJson(json);
          restaurantMap[restaurant.id] = restaurant;
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Failed to parse restaurant: $e');
          }
        }
      }
      
      return restaurantMap;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error batch fetching restaurants: $e');
      }
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading restaurants'));
    }
  }


  // Search restaurants by name or cuisine (including unverified)
  // Uses application-level prioritization (premium restaurants first, then by name)
  Future<List<Restaurant>> searchRestaurants(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    return _searchRestaurantsFallback(query, limit: limit, offset: offset);
  }
  
  // Fallback search method using simple ordering (if scoring function not available)
  Future<List<Restaurant>> _searchRestaurantsFallback(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final sanitizedQuery = _sanitizeSearchQuery(query);
    
    final response = await _client
        .from('restaurants')
        .select()
        .or('name.ilike.%$sanitizedQuery%,description.ilike.%$sanitizedQuery%')
        .order('is_featured', ascending: false)
        .order('name')
        .range(offset, offset + limit - 1);
    
    return (response as List).map((json) => Restaurant.fromJson(json)).toList();
  }

  // Create restaurant (for restaurant owners)
  Future<Restaurant> createRestaurant(Map<String, dynamic> restaurantData) async {
    try {
      final response = await _client
          .from('restaurants')
          .insert(restaurantData)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Failed to create restaurant: No data returned from database');
      }

      return Restaurant.fromJson(response);
    } catch (e) {
      throw Exception('Failed to create restaurant: $e');
    }
  }

  // Update restaurant
  Future<Restaurant> updateRestaurant(
    String restaurantId,
    Map<String, dynamic> updates,
  ) async {
    try {
      final response = await _client
          .from('restaurants')
          .update(updates)
          .eq('id', restaurantId)
          .select()
          .maybeSingle();

      // Check if restaurant was found
      if (response == null) {
        throw Exception('Restaurant not found');
      }

      return Restaurant.fromJson(response);
    } catch (e) {
      // Provide user-friendly error messages for common cases
      final errorString = e.toString().toLowerCase();
      
      // Check if error is due to missing subscription (RLS policy violation)
      if (errorString.contains('has_active_subscription') || 
          errorString.contains('subscription') ||
          errorString.contains('policy') ||
          errorString.contains('permission denied')) {
        throw Exception(
          'Unable to update restaurant: An active subscription is required to edit restaurant information. '
          'Please subscribe to a plan to continue.',
        );
      }
      
      // Check if restaurant not found
      if (errorString.contains('not found') || 
          errorString.contains('pgrst116') ||
          errorString.contains('0 rows')) {
        throw Exception('Restaurant not found. It may have been removed.');
      }
      
      // Generic error with user-friendly message
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'updating restaurant',
      ));
    }
  }

  // Delete restaurant
  Future<void> deleteRestaurant(String restaurantId) async {
    try {
      await _client
          .from('restaurants')
          .delete()
          .eq('id', restaurantId);
    } catch (e) {
      throw Exception('Failed to delete restaurant: $e');
    }
  }

  // Get restaurants owned by user
  Future<List<Restaurant>> fetchUserRestaurants(
    String userId, {
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final response = await _client
          .from('restaurants')
          .select()
          .eq('owner_id', userId)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      return (response as List).map((json) => Restaurant.fromJson(json)).toList();
    } catch (e) {
      throw Exception('Failed to fetch user restaurants: $e');
    }
  }

  // Stream all restaurants (real-time updates)
  Stream<List<Restaurant>> streamRestaurants({
    int limit = 100,
    bool verifiedOnly = false,
  }) {
    try {
      return _client
          .from('restaurants')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .map((data) {
            var restaurants = (data as List)
                .map((json) => Restaurant.fromJson(json))
                .toList();
            
            // Filter by verified status if needed (since streams don't support chained filters)
            if (verifiedOnly) {
              restaurants = restaurants.where((r) => r.verified).toList();
            }
            
            return restaurants.take(limit).toList();
          });
    } catch (e) {
      throw Exception('Failed to stream restaurants: $e');
    }
  }

  // Stream restaurant by ID (real-time updates)
  Stream<Restaurant?> streamRestaurantById(String restaurantId) {
    try {
      return _client
          .from('restaurants')
          .stream(primaryKey: ['id'])
          .map((data) {
            // Filter in the map function since streams don't support chained filters
            final list = data as List;
            final matching = list.where((item) => item['id'] == restaurantId).toList();
            if (matching.isEmpty) return null;
            return Restaurant.fromJson(matching.first);
          });
    } catch (e) {
      throw Exception('Failed to stream restaurant: $e');
    }
  }
}
