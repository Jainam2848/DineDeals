import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/coupon.dart';
import '../../models/subscription.dart';
import '../../models/recurring_coupon.dart';
import '../../models/coupon_display_item.dart';
import '../shared/supabase_service.dart';
import '../shared/logging_service.dart';
import '../shared/performance_service.dart';
import '../../utils/error_message_helper.dart';
import '../../utils/date_time_helper.dart';
import '../../utils/retry_helper.dart';
import '../subscription/subscription_repository.dart';
import 'restaurant_repository.dart';

class CouponRepository {
  final SupabaseClient _client = SupabaseService.client;
  final SubscriptionRepository _subscriptionRepo = SubscriptionRepository();
  final RestaurantRepository _restaurantRepo = RestaurantRepository();

  // Fetch all active coupons (from all restaurants, including unverified)
  Future<List<Coupon>> fetchCoupons({
    int limit = 20,
    int offset = 0,
  }) async {
    return PerformanceService.trackOperation(
      'fetch_coupons',
      () async {
        return RetryHelper.retryOnNetworkError(
          operation: () async {
            LoggingService.network('GET', 'coupons', requestData: {
              'limit': limit,
              'offset': offset,
            });

            final now = DateTime.now().toIso8601String();
            
            // Fetch with filters - active, started, and not expired
            // Note: Can't order by joined table columns in PostgREST, so we'll sort in app layer
            final response = await _client
              .from('coupons')
              .select('''
                *,
                restaurants!inner(name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured)
              ''')
              .eq('is_active', true)
              .lte('start_at', now)  // Coupon must have started
              .gte('end_at', now)     // Coupon must not be expired
              .order('created_at', ascending: false)
              .range(offset, offset + limit - 1);

            final coupons = <Coupon>[];
            final parsingErrors = <String>[];
            
            for (var json in response as List? ?? []) {
              try {
                final couponData = Map<String, dynamic>.from(json);
                final restaurant = couponData['restaurants'] as Map<String, dynamic>?;
                
                final coupon = Coupon.fromJson({
                  ...couponData,
                  'restaurant_name': restaurant?['name'],
                  'restaurant_image_url': restaurant?['image_url'],
                  'restaurant_cover_image_url': restaurant?['cover_image_url'],
                  'restaurant_address': restaurant?['address'],
                  'restaurant_city': restaurant?['city'],
                  'restaurant_state': restaurant?['state'],
                  'restaurant_cuisine_type': restaurant?['cuisine_type'],
                  'restaurant_categories': restaurant?['categories'],
                  'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
                  'restaurant_verified': restaurant?['verified'] as bool? ?? false,
                });
                
                // Filter out coupons that have reached their usage limit (additional safety check)
                if (coupon.totalLimit != null) {
                  final usedCount = coupon.usedCount ?? 0;
                  if (usedCount >= coupon.totalLimit!) {
                    continue; // Skip this coupon
                  }
                }
                coupons.add(coupon);
              } catch (e) {
                final couponId = json['id']?.toString() ?? 'Unknown';
                parsingErrors.add('Failed to parse coupon $couponId: $e');
                LoggingService.warning('Failed to parse coupon', e);
              }
            }
            
            // Sort by featured restaurants first, then by created_at (descending)
            coupons.sort((a, b) {
              // Featured restaurants first
              if (a.restaurantIsFeatured != b.restaurantIsFeatured) {
                return b.restaurantIsFeatured ? 1 : -1;
              }
              // Then by created_at (newest first)
              return b.createdAt.compareTo(a.createdAt);
            });
            
            // If we have parsing errors and no valid coupons, throw an error
            if (coupons.isEmpty && parsingErrors.isNotEmpty) {
              throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
                Exception('Data parsing failed: ${parsingErrors.join("; ")}'),
                'loading coupons',
              ));
            }

            if (parsingErrors.isNotEmpty) {
              LoggingService.warning(
                'Some coupons failed to parse',
                null,
                null,
              );
            }

            LoggingService.info(
              'Fetched ${coupons.length} coupons',
              {'count': coupons.length, 'offset': offset, 'limit': limit},
            );
            
            return coupons;
          },
        );
      },
      attributes: {
        'limit': limit.toString(),
        'offset': offset.toString(),
      },
    );
  }

  // Fetch recurring coupon templates for a restaurant (for user awareness)
  Future<List<RecurringCoupon>> fetchRecurringCouponTemplatesByRestaurant(
    String restaurantId,
  ) async {
    try {
      final response = await _client
          .from('recurring_coupons')
          .select()
          .eq('restaurant_id', restaurantId)
          .eq('is_active', true)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => RecurringCoupon.fromJson(json))
          .toList();
    } catch (e) {
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading recurring coupons',
      ));
    }
  }

  // Fetch a single recurring coupon by ID
  Future<RecurringCoupon?> fetchRecurringCouponById(String recurringCouponId) async {
    try {
      final response = await _client
          .from('recurring_coupons')
          .select()
          .eq('id', recurringCouponId)
          .maybeSingle();

      if (response == null) return null;
      return RecurringCoupon.fromJson(response);
    } catch (e) {
      LoggingService.warning('Failed to fetch recurring coupon by ID', e);
      return null;
    }
  }

  // Fetch all recurring coupon templates for home screen (from all restaurants)
  Future<List<CouponDisplayItem>> fetchAllRecurringCouponsForHome({int limit = 10}) async {
    try {
      LoggingService.info('🔄 Fetching all recurring coupons for home...');
      
      // First, fetch active recurring coupons WITHOUT join to see if any exist
      // Note: This query is subject to RLS policies, so only recurring coupons from restaurants
      // with proper subscriptions (premium or addon) will be returned
      List<dynamic> recurringWithoutJoin = [];
      try {
        recurringWithoutJoin = await _client
          .from('recurring_coupons')
          .select()
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .limit(limit * 2);
      
        LoggingService.info('📊 Found ${recurringWithoutJoin.length} active recurring coupons (after RLS filtering)');
      } catch (e, stackTrace) {
        LoggingService.error(
          'Failed to fetch recurring coupons (may be blocked by RLS policy)',
          error: e,
          stackTrace: stackTrace,
        );
        // Return empty list if query fails (likely RLS issue)
        return [];
      }
      
      if (recurringWithoutJoin.isEmpty) {
        LoggingService.warning('⚠️ No active recurring coupons found after RLS filtering. This could mean:');
        LoggingService.warning('   1. No recurring coupons exist with is_active=true');
        LoggingService.warning('   2. RLS policy is blocking them (restaurants may not have proper subscriptions)');
        LoggingService.warning('   3. All recurring coupons are from restaurants without premium/addon subscriptions');
        return [];
      }
      
      // Get restaurant IDs from recurring coupons
      final restaurantIds = recurringWithoutJoin
          .map((json) => (json as Map<String, dynamic>)['restaurant_id'] as String?)
          .where((id) => id != null)
          .toSet()
          .toList();
      
      LoggingService.info('🏪 Found ${restaurantIds.length} unique restaurant IDs');
      
      // Fetch restaurants separately
      Map<String, Map<String, dynamic>> restaurantsMap = {};
      if (restaurantIds.isNotEmpty) {
        try {
          final restaurantsResponse = await _client
              .from('restaurants')
              .select('id, name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured')
              .inFilter('id', restaurantIds);
          
          for (var rest in restaurantsResponse as List) {
            final restData = rest as Map<String, dynamic>;
            restaurantsMap[restData['id'] as String] = restData;
          }
          
          LoggingService.info('✅ Fetched ${restaurantsMap.length} restaurants out of ${restaurantIds.length} requested');
          
          // Log missing restaurants (but don't fail - recurring coupons will still be shown)
          if (restaurantsMap.length < restaurantIds.length) {
            final missingIds = restaurantIds.where((id) => !restaurantsMap.containsKey(id)).toList();
            LoggingService.warning('⚠️ ${missingIds.length} restaurants not found for recurring coupons: $missingIds - coupons will be shown without restaurant info');
          }
        } catch (e, stackTrace) {
          LoggingService.error(
            'Failed to fetch restaurants for recurring coupons',
            error: e,
            stackTrace: stackTrace,
          );
          // Don't throw - continue to show recurring coupons even without restaurant data
        }
      }
      
      // Merge restaurant data into recurring coupons
      final recurringResponse = recurringWithoutJoin.map((json) {
        final data = Map<String, dynamic>.from(json);
        final restaurantId = data['restaurant_id'] as String?;
        if (restaurantId != null && restaurantsMap.containsKey(restaurantId)) {
          data['restaurants'] = restaurantsMap[restaurantId];
        }
        return data;
      }).toList();

      LoggingService.info('📊 Final count: ${recurringResponse.length} recurring coupons with restaurant data');

      final displayItems = <CouponDisplayItem>[];
      int successCount = 0;
      int errorCount = 0;

      // Fetch active coupon instances for recurring coupons (if any exist)
      final recurringCouponIds = (recurringResponse as List? ?? [])
          .map((json) => (json as Map<String, dynamic>)['id'] as String)
          .toList();
      
      Map<String, Coupon> activeInstancesMap = {};
      if (recurringCouponIds.isNotEmpty) {
        try {
          final now = DateTime.now().toIso8601String();
          final activeInstancesResponse = await _client
              .from('coupons')
              .select('''
                *,
                restaurants!inner(name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured)
              ''')
              .inFilter('recurring_coupon_id', recurringCouponIds)
              .eq('is_active', true)
              .lte('start_at', now)
              .gte('end_at', now);
          
          for (var json in activeInstancesResponse as List? ?? []) {
            try {
              final couponData = Map<String, dynamic>.from(json);
              final restaurant = couponData['restaurants'] as Map<String, dynamic>?;
              final coupon = Coupon.fromJson({
                ...couponData,
                'restaurant_name': restaurant?['name'],
                'restaurant_image_url': restaurant?['image_url'],
                'restaurant_cover_image_url': restaurant?['cover_image_url'],
                'restaurant_address': restaurant?['address'],
                'restaurant_city': restaurant?['city'],
                'restaurant_state': restaurant?['state'],
                'restaurant_cuisine_type': restaurant?['cuisine_type'],
                'restaurant_categories': restaurant?['categories'] != null
                    ? List<String>.from(restaurant!['categories'] as List)
                    : null,
                'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
                'restaurant_verified': restaurant?['verified'] as bool? ?? false,
              });
              
              // Only include if not at usage limit
              if (coupon.totalLimit == null || (coupon.usedCount ?? 0) < coupon.totalLimit!) {
                if (coupon.recurringCouponId != null) {
                  // If multiple instances exist (overlapping), keep the most recent one
                  final existing = activeInstancesMap[coupon.recurringCouponId!];
                  if (existing == null || coupon.startAt.isAfter(existing.startAt)) {
                    activeInstancesMap[coupon.recurringCouponId!] = coupon;
                  }
                }
              }
            } catch (e) {
              LoggingService.warning('Failed to parse active coupon instance', e);
            }
          }
        } catch (e) {
          LoggingService.warning('Failed to fetch active coupon instances', e);
        }
      }

      for (var json in recurringResponse as List? ?? []) {
        try {
          final recurringData = Map<String, dynamic>.from(json);
          final restaurant = recurringData['restaurants'] as Map<String, dynamic>?;
          final recurringCouponId = recurringData['id'] as String?;
          
          if (recurringCouponId == null) {
            errorCount++;
            LoggingService.warning('Skipping recurring coupon: missing id', null);
            continue;
          }
          
          // Log if restaurant data is missing (but don't skip the coupon)
          if (restaurant == null) {
            final restaurantId = recurringData['restaurant_id'] as String?;
            LoggingService.info('⚠️ Recurring coupon $recurringCouponId has no restaurant data (restaurant_id: $restaurantId) - will show without restaurant info');
          }
          
          // Parse categories safely - handle different data types
          List<String>? restaurantCategories;
          if (restaurant?['categories'] != null) {
            try {
              final categoriesData = restaurant!['categories'];
              if (categoriesData is List) {
                restaurantCategories = categoriesData
                    .map((item) => item.toString())
                    .where((item) => item.isNotEmpty)
                    .toList();
              } else if (categoriesData is String) {
                // If it's a JSON string, try to parse it
                try {
                  final parsed = categoriesData.replaceAll('[', '').replaceAll(']', '').split(',');
                  restaurantCategories = parsed
                      .map((item) => item.trim().replaceAll('"', '').replaceAll("'", ''))
                      .where((item) => item.isNotEmpty)
                      .toList();
                } catch (e) {
                  LoggingService.warning('Failed to parse categories as JSON string for recurring coupon $recurringCouponId', e);
                  restaurantCategories = null;
                }
              }
            } catch (e) {
              LoggingService.warning('Failed to parse categories for recurring coupon $recurringCouponId: ${e.toString()}', null);
              restaurantCategories = null;
            }
          }
          
          // Validate required fields before parsing
          final templateData = recurringData['template_data'];
          if (templateData == null) {
            errorCount++;
            LoggingService.error('Failed to parse recurring coupon $recurringCouponId: missing template_data');
            continue;
          }
          
          if (templateData is! Map<String, dynamic>) {
            errorCount++;
            LoggingService.error('Failed to parse recurring coupon $recurringCouponId: template_data is not a Map (type: ${templateData.runtimeType})');
            continue;
          }
          
          // Ensure duration_days exists (it might be missing in old records)
          if (recurringData['duration_days'] == null) {
            recurringData['duration_days'] = 1; // Default to 1 day if missing
            LoggingService.info('⚠️ Recurring coupon $recurringCouponId missing duration_days, defaulting to 1');
          }
          
          final recurringCoupon = RecurringCoupon.fromJson(recurringData);
          
          // Check if there's an active coupon instance for this recurring template
          final activeInstance = activeInstancesMap[recurringCoupon.id];
          
          // Always show recurring coupons - users can see them every day
          // If there's an active instance (on scheduled day), allow redemption
          // If no active instance, show template but block redemption
          // Show even if restaurant data is missing

          displayItems.add(CouponDisplayItem(
            activeCoupon: activeInstance, // Include active instance if available (allows redemption on scheduled day)
            recurringTemplate: recurringCoupon,
            restaurantName: restaurant?['name'] as String?,
            restaurantImageUrl: restaurant?['image_url'] as String?,
            restaurantCoverImageUrl: restaurant?['cover_image_url'] as String?,
            restaurantAddress: restaurant?['address'] as String?,
            restaurantCity: restaurant?['city'] as String?,
            restaurantState: restaurant?['state'] as String?,
            restaurantCuisineType: restaurant?['cuisine_type'] as String?,
            restaurantCategories: restaurantCategories,
            restaurantIsFeatured: restaurant?['is_featured'] as bool? ?? false,
            restaurantVerified: restaurant?['verified'] as bool? ?? false,
          ));
          successCount++;
          LoggingService.info('✅ Added recurring coupon: ${recurringCoupon.id} from restaurant: ${restaurant?['name'] ?? 'Unknown'} (featured: ${restaurant?['is_featured'] ?? false}, hasActiveInstance: ${activeInstance != null})');
        } catch (e, stackTrace) {
          errorCount++;
          final recurringCouponId = (json as Map<String, dynamic>?)?['id'] as String? ?? 'unknown';
          LoggingService.error(
            'Failed to parse recurring coupon for home (id: $recurringCouponId)',
            error: e,
            stackTrace: stackTrace,
          );
          // Log the problematic data for debugging
          LoggingService.info('Problematic recurring coupon data: ${json.toString()}');
        }
      }

      LoggingService.info('📈 Recurring coupons stats: $successCount successful, $errorCount errors, ${displayItems.length} total items');

      if (displayItems.isEmpty && successCount == 0 && errorCount > 0) {
        LoggingService.warning('⚠️ All recurring coupons failed to parse. Check error logs above for details.');
      }

      // Sort by next available date (soonest first)
      displayItems.sort((a, b) {
        final aDate = a.nextAvailableDate;
        final bDate = b.nextAvailableDate;
        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return aDate.compareTo(bDate);
      });

      // Return items up to limit, but ensure we return all valid ones if under limit
      // This ensures all valid recurring coupons are available (up to the limit)
      final result = displayItems.length > limit ? displayItems.take(limit).toList() : displayItems;
      LoggingService.info('✅ Returning ${result.length} recurring coupons for home (${displayItems.length} total available, limit: $limit)');
      return result;
    } catch (e) {
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading recurring coupons',
      ));
    }
  }

  // Fetch recurring coupon templates from premium (featured) restaurants only
  Future<List<CouponDisplayItem>> fetchPremiumRecurringCouponsForHome({int limit = 10}) async {
    try {
      LoggingService.info('🔄 Fetching premium recurring coupons...');
      
      // First, fetch active recurring coupons WITHOUT join to see if any exist
      final recurringWithoutJoin = await _client
          .from('recurring_coupons')
          .select()
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .limit(limit * 2);
      
      LoggingService.info('📊 Found ${(recurringWithoutJoin as List? ?? []).length} active recurring coupons (without join)');
      
      if ((recurringWithoutJoin as List).isEmpty) {
        LoggingService.info('ℹ️ No active recurring coupons found in database - this is normal if no restaurants have created recurring coupons yet');
        return [];
      }
      
      // Get restaurant IDs from recurring coupons
      final restaurantIds = (recurringWithoutJoin as List)
          .map((json) => (json as Map<String, dynamic>)['restaurant_id'] as String?)
          .where((id) => id != null)
          .toSet()
          .toList();
      
      LoggingService.info('🏪 Found ${restaurantIds.length} unique restaurant IDs');
      
      // Fetch restaurants separately
      Map<String, Map<String, dynamic>> restaurantsMap = {};
      if (restaurantIds.isNotEmpty) {
        try {
          final restaurantsResponse = await _client
              .from('restaurants')
              .select('id, name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured')
              .inFilter('id', restaurantIds);
          
          for (var rest in restaurantsResponse as List) {
            final restData = rest as Map<String, dynamic>;
            restaurantsMap[restData['id'] as String] = restData;
          }
          
          LoggingService.info('✅ Fetched ${restaurantsMap.length} restaurants');
        } catch (e) {
          LoggingService.warning('Failed to fetch restaurants', e);
        }
      }
      
      // Merge restaurant data into recurring coupons
      final recurringResponse = (recurringWithoutJoin as List).map((json) {
        final data = Map<String, dynamic>.from(json);
        final restaurantId = data['restaurant_id'] as String?;
        if (restaurantId != null && restaurantsMap.containsKey(restaurantId)) {
          data['restaurants'] = restaurantsMap[restaurantId];
        }
        return data;
      }).toList();

      LoggingService.info('📊 Final count: ${recurringResponse.length} recurring coupons with restaurant data');

      final displayItems = <CouponDisplayItem>[];
      int featuredCount = 0;
      int nonFeaturedCount = 0;

      // Fetch active coupon instances for premium recurring coupons (if any exist)
      final premiumRecurringIds = <String>[];
      for (var json in recurringResponse as List? ?? []) {
        final recurringData = Map<String, dynamic>.from(json);
        final restaurant = recurringData['restaurants'] as Map<String, dynamic>?;
        final isFeatured = restaurant?['is_featured'] as bool? ?? false;
        if (isFeatured) {
          premiumRecurringIds.add(recurringData['id'] as String);
        }
      }
      
      Map<String, Coupon> activeInstancesMap = {};
      if (premiumRecurringIds.isNotEmpty) {
        try {
          final now = DateTime.now().toIso8601String();
          final activeInstancesResponse = await _client
              .from('coupons')
              .select('''
                *,
                restaurants!inner(name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured)
              ''')
              .inFilter('recurring_coupon_id', premiumRecurringIds)
              .eq('is_active', true)
              .lte('start_at', now)
              .gte('end_at', now);
          
          for (var json in activeInstancesResponse as List? ?? []) {
            try {
              final couponData = Map<String, dynamic>.from(json);
              final restaurant = couponData['restaurants'] as Map<String, dynamic>?;
              final coupon = Coupon.fromJson({
                ...couponData,
                'restaurant_name': restaurant?['name'],
                'restaurant_image_url': restaurant?['image_url'],
                'restaurant_cover_image_url': restaurant?['cover_image_url'],
                'restaurant_address': restaurant?['address'],
                'restaurant_city': restaurant?['city'],
                'restaurant_state': restaurant?['state'],
                'restaurant_cuisine_type': restaurant?['cuisine_type'],
                'restaurant_categories': restaurant?['categories'] != null
                    ? List<String>.from(restaurant!['categories'] as List)
                    : null,
                'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
                'restaurant_verified': restaurant?['verified'] as bool? ?? false,
              });
              
              // Only include if not at usage limit
              if (coupon.totalLimit == null || (coupon.usedCount ?? 0) < coupon.totalLimit!) {
                if (coupon.recurringCouponId != null) {
                  // If multiple instances exist (overlapping), keep the most recent one
                  final existing = activeInstancesMap[coupon.recurringCouponId!];
                  if (existing == null || coupon.startAt.isAfter(existing.startAt)) {
                    activeInstancesMap[coupon.recurringCouponId!] = coupon;
                  }
                }
              }
            } catch (e) {
              LoggingService.warning('Failed to parse premium active coupon instance', e);
            }
          }
        } catch (e) {
          LoggingService.warning('Failed to fetch premium active coupon instances', e);
        }
      }

      for (var json in recurringResponse as List? ?? []) {
        try {
          final recurringData = Map<String, dynamic>.from(json);
          final restaurant = recurringData['restaurants'] as Map<String, dynamic>?;
          
          // Filter: Only include coupons from premium (featured) restaurants
          final isFeatured = restaurant?['is_featured'] as bool? ?? false;
          if (!isFeatured) {
            nonFeaturedCount++;
            continue;
          }
          
          featuredCount++;
          LoggingService.info('✅ Found premium recurring coupon: ${recurringData['id']} from restaurant: ${restaurant?['name']}');

          final recurringCoupon = RecurringCoupon.fromJson(recurringData);
          
          // Check if there's an active coupon instance for this recurring template
          final activeInstance = activeInstancesMap[recurringCoupon.id];
          
          // Always show recurring coupons - users can see them every day
          // If there's an active instance (on scheduled day), allow redemption
          // If no active instance, show template but block redemption

          displayItems.add(CouponDisplayItem(
            activeCoupon: activeInstance, // Include active instance if available (allows redemption on scheduled day)
            recurringTemplate: recurringCoupon,
            restaurantName: restaurant?['name'] as String?,
            restaurantImageUrl: restaurant?['image_url'] as String?,
            restaurantCoverImageUrl: restaurant?['cover_image_url'] as String?,
            restaurantAddress: restaurant?['address'] as String?,
            restaurantCity: restaurant?['city'] as String?,
            restaurantState: restaurant?['state'] as String?,
            restaurantCuisineType: restaurant?['cuisine_type'] as String?,
            restaurantCategories: restaurant?['categories'] != null
                ? List<String>.from(restaurant!['categories'] as List)
                : null,
            restaurantIsFeatured: isFeatured,
            restaurantVerified: restaurant?['verified'] as bool? ?? false,
          ));
        } catch (e) {
          LoggingService.warning('Failed to parse premium recurring coupon for home', e);
        }
      }

      LoggingService.info('📈 Premium recurring stats: $featuredCount featured, $nonFeaturedCount non-featured, ${displayItems.length} total items');

      // Sort by next available date (soonest first)
      displayItems.sort((a, b) {
        final aDate = a.nextAvailableDate;
        final bDate = b.nextAvailableDate;
        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return aDate.compareTo(bDate);
      });

      final result = displayItems.take(limit).toList();
      LoggingService.info('✅ Returning ${result.length} premium recurring coupons');
      return result;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to fetch premium recurring coupons',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading premium recurring coupons',
      ));
    }
  }

  // Fetch coupons by restaurant (including recurring templates for awareness)
  Future<List<CouponDisplayItem>> fetchCouponsByRestaurant(
    String restaurantId, {
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      // Fetch active coupon instances with restaurant info
      final couponsResponse = await _client
          .from('coupons')
          .select('''
            *,
            restaurants!inner(name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured)
          ''')
          .eq('restaurant_id', restaurantId)
          .eq('is_active', true)
          .gte('end_at', DateTime.now().toIso8601String())
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      final activeCoupons = <Coupon>[];
      final recurringCouponIds = <String>{};
      
      for (var json in couponsResponse as List? ?? []) {
        try {
          final couponData = Map<String, dynamic>.from(json);
          final restaurant = couponData['restaurants'] as Map<String, dynamic>?;
          
          final coupon = Coupon.fromJson({
            ...couponData,
            'restaurant_name': restaurant?['name'],
            'restaurant_image_url': restaurant?['image_url'],
            'restaurant_cover_image_url': restaurant?['cover_image_url'],
            'restaurant_address': restaurant?['address'],
            'restaurant_city': restaurant?['city'],
            'restaurant_state': restaurant?['state'],
            'restaurant_cuisine_type': restaurant?['cuisine_type'],
            'restaurant_categories': restaurant?['categories'],
            'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
            'restaurant_verified': restaurant?['verified'] as bool? ?? false,
          });
          
          // Filter out coupons that have reached their usage limit
          if (coupon.totalLimit != null) {
            final usedCount = coupon.usedCount ?? 0;
            if (usedCount >= coupon.totalLimit!) {
              continue;
            }
          }
          
          activeCoupons.add(coupon);
          
          // Track which recurring coupons already have active instances
          if (coupon.recurringCouponId != null) {
            recurringCouponIds.add(coupon.recurringCouponId!);
          }
        } catch (e) {
          LoggingService.warning('Failed to parse coupon', e);
        }
      }
      
      // Fetch recurring coupon templates
      final recurringTemplates = await fetchRecurringCouponTemplatesByRestaurant(restaurantId);
      
      // Get restaurant info for recurring templates (from first active coupon or fetch separately)
      Map<String, dynamic>? restaurantInfoMap;
      if (activeCoupons.isNotEmpty) {
        final firstCoupon = activeCoupons.first;
        restaurantInfoMap = {
          'name': firstCoupon.restaurantName ?? '',
          'image_url': firstCoupon.restaurantImageUrl,
          'cover_image_url': firstCoupon.restaurantCoverImageUrl,
          'address': firstCoupon.restaurantAddress,
          'city': firstCoupon.restaurantCity,
          'state': firstCoupon.restaurantState,
          'cuisine_type': firstCoupon.restaurantCuisineType,
          'categories': firstCoupon.restaurantCategories,
          'is_featured': firstCoupon.restaurantIsFeatured,
          'verified': firstCoupon.restaurantVerified,
        };
      } else if (recurringTemplates.isNotEmpty) {
        // Fetch restaurant info separately if no active coupons
        try {
          final restaurant = await _restaurantRepo.fetchRestaurantById(restaurantId);
          restaurantInfoMap = {
            'name': restaurant.name,
            'image_url': restaurant.imageUrl,
            'cover_image_url': restaurant.coverImageUrl,
            'address': restaurant.address,
            'city': restaurant.city,
            'state': restaurant.state,
            'cuisine_type': restaurant.cuisineType,
            'categories': restaurant.categories,
            'is_featured': restaurant.isFeatured,
            'verified': restaurant.verified,
          };
        } catch (e) {
          LoggingService.warning('Failed to fetch restaurant info for recurring templates', e);
        }
      }
      
      // Create display items
      final displayItems = <CouponDisplayItem>[];
      
      // Add active coupons (with their recurring templates if applicable)
      for (final coupon in activeCoupons) {
        if (coupon.recurringCouponId != null) {
          // Find the template for this coupon
          try {
            final template = recurringTemplates.firstWhere(
              (t) => t.id == coupon.recurringCouponId,
            );
            displayItems.add(CouponDisplayItem(
              activeCoupon: coupon,
              recurringTemplate: template,
            ));
          } catch (e) {
            // Template not found, just add the coupon
            displayItems.add(CouponDisplayItem(activeCoupon: coupon));
          }
        } else {
          displayItems.add(CouponDisplayItem(activeCoupon: coupon));
        }
      }
      
      // Add recurring templates that don't have active instances yet
      // We need to create pseudo-coupons with restaurant info for these
      for (final template in recurringTemplates) {
        if (!recurringCouponIds.contains(template.id)) {
          // Always show recurring templates - users can see them every day
          // Pass restaurant info if available
          displayItems.add(CouponDisplayItem(
            activeCoupon: null, // Always null so it's treated as a template
            recurringTemplate: template,
            restaurantName: restaurantInfoMap?['name'] as String?,
            restaurantImageUrl: restaurantInfoMap?['image_url'] as String?,
            restaurantCoverImageUrl: restaurantInfoMap?['cover_image_url'] as String?,
            restaurantAddress: restaurantInfoMap?['address'] as String?,
            restaurantCity: restaurantInfoMap?['city'] as String?,
            restaurantState: restaurantInfoMap?['state'] as String?,
            restaurantCuisineType: restaurantInfoMap?['cuisine_type'] as String?,
            restaurantCategories: restaurantInfoMap?['categories'] as List<String>?,
            restaurantIsFeatured: restaurantInfoMap?['is_featured'] as bool? ?? false,
            restaurantVerified: restaurantInfoMap?['verified'] as bool? ?? false,
          ));
        }
      }
      
      // Sort: active coupons first, then recurring templates by next creation date
      displayItems.sort((a, b) {
        if (a.isActiveCoupon && !b.isActiveCoupon) return -1;
        if (!a.isActiveCoupon && b.isActiveCoupon) return 1;
        if (a.nextAvailableDate != null && b.nextAvailableDate != null) {
          return a.nextAvailableDate!.compareTo(b.nextAvailableDate!);
        }
        return 0;
      });
      
      return displayItems;
    } catch (e) {
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading restaurant coupons'));
    }
  }
  
  // Legacy method for backward compatibility (returns only active coupons)
  Future<List<Coupon>> fetchActiveCouponsByRestaurant(
    String restaurantId, {
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final response = await _client
          .from('coupons')
          .select()
          .eq('restaurant_id', restaurantId)
          .eq('is_active', true)
          .gte('end_at', DateTime.now().toIso8601String())
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      final coupons = (response as List).map((json) => Coupon.fromJson(json)).toList();
      
      // Filter out coupons that have reached their usage limit (additional safety check)
      return coupons.where((coupon) {
        if (coupon.totalLimit != null) {
          final usedCount = coupon.usedCount ?? 0;
          return usedCount < coupon.totalLimit!;
        }
        return true; // Unlimited coupons are always valid
      }).toList();
    } catch (e) {
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading restaurant coupons'));
    }
  }


  // Fetch coupon by ID
  Future<Coupon> fetchCouponById(String couponId) async {
    return PerformanceService.trackOperation(
      'fetch_coupon_by_id',
      () async {
        try {
          LoggingService.network('GET', 'coupons/$couponId');
          
          final response = await _client
              .from('coupons')
              .select('''
                *,
                restaurants!inner(name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured)
              ''')
              .eq('id', couponId)
              .maybeSingle();

          // Check if coupon was found
          if (response == null) {
            throw Exception('Coupon not found');
          }

          final restaurant = response['restaurants'] as Map<String, dynamic>?;
          
          final coupon = Coupon.fromJson({
            ...response,
            'restaurant_name': restaurant?['name'],
            'restaurant_image_url': restaurant?['image_url'],
            'restaurant_cover_image_url': restaurant?['cover_image_url'],
            'restaurant_address': restaurant?['address'],
            'restaurant_city': restaurant?['city'],
            'restaurant_state': restaurant?['state'],
            'restaurant_cuisine_type': restaurant?['cuisine_type'],
            'restaurant_categories': restaurant?['categories'],
            'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
            'restaurant_verified': restaurant?['verified'] as bool? ?? false,
          });

          LoggingService.info('Fetched coupon by ID', {'coupon_id': couponId});
          
          return coupon;
        } catch (e, stackTrace) {
          LoggingService.error(
            'Failed to fetch coupon by ID',
            error: e,
            stackTrace: stackTrace,
            context: {'coupon_id': couponId},
          );
          // Check for "not found" errors
          if (e.toString().contains('PGRST116') || 
              e.toString().contains('0 rows') ||
              e.toString().contains('not found')) {
            throw Exception('This coupon is no longer available. It may have been removed or expired.');
          }
          throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading coupon details'));
        }
      },
      attributes: {'coupon_id': couponId},
    );
  }

  // Create a new coupon (for restaurant owners)
  Future<Coupon> createCoupon(Map<String, dynamic> couponData) async {
    try {
      // Check subscription limits before creating coupon
      final restaurantId = couponData['restaurant_id'] as String?;
      if (restaurantId != null && restaurantId.isNotEmpty) {
        final limitInfo = await _subscriptionRepo.checkCouponCreationLimit(
          restaurantId,
        );

        if (!limitInfo.canCreate) {
          if (!limitInfo.hasSubscription) {
            throw Exception(
              'You need an active subscription to create coupons. Please subscribe to a plan.',
            );
          } else if (limitInfo.planType == 'basic') {
            throw Exception(
              'You have reached your monthly limit of ${limitInfo.limit} coupons. '
              'You have created ${limitInfo.used} coupons in the last 30 days. '
              'Upgrade to Premium for unlimited coupon creations.',
            );
          } else {
            throw Exception('Unable to create coupon. Please try again later.');
          }
        }
        
        // Fix #7: Re-check subscription status immediately before INSERT
        // This prevents issues if subscription expired while user was filling the form
        final recheckLimitInfo = await _subscriptionRepo.checkCouponCreationLimit(
          restaurantId,
        );
        
        if (!recheckLimitInfo.canCreate) {
          if (!recheckLimitInfo.hasSubscription) {
            throw Exception(
              'Your subscription has expired. Please renew your subscription to create coupons.',
            );
          } else if (recheckLimitInfo.planType == 'basic') {
            throw Exception(
              'You have reached your monthly limit of ${recheckLimitInfo.limit} coupons. '
              'You have created ${recheckLimitInfo.used} coupons in the last 30 days. '
              'Upgrade to Premium for unlimited coupon creations.',
            );
          } else {
            throw Exception('Unable to create coupon. Please try again later.');
          }
        }
      }

      final response = await _client
          .from('coupons')
          .insert(couponData)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Failed to create coupon: No data returned from database');
      }

      return Coupon.fromJson(response);
    } catch (e) {
      // Re-throw limit errors as-is
      if (e.toString().contains('limit') || 
          e.toString().contains('subscription') ||
          e.toString().contains('Upgrade')) {
        rethrow;
      }
      throw Exception('Failed to create coupon: $e');
    }
  }

  // Check coupon creation limit (for UI display)
  Future<CouponLimitInfo> checkCouponCreationLimit(String restaurantId) async {
    return await _subscriptionRepo.checkCouponCreationLimit(restaurantId);
  }

  // Update coupon
  Future<Coupon> updateCoupon(String couponId, Map<String, dynamic> updates) async {
    try {
      final response = await _client
          .from('coupons')
          .update(updates)
          .eq('id', couponId)
          .select()
          .maybeSingle();

      // Check if coupon was found
      if (response == null) {
        throw Exception('Coupon not found');
      }

      return Coupon.fromJson(response);
    } catch (e) {
      if (e.toString().contains('not found')) {
        throw Exception('This coupon is no longer available. It may have been removed.');
      }
      throw Exception('Failed to update coupon: $e');
    }
  }

  // Delete/deactivate coupon
  Future<void> deactivateCoupon(String couponId) async {
    try {
      await _client
          .from('coupons')
          .update({'is_active': false})
          .eq('id', couponId);
    } catch (e) {
      throw Exception('Failed to deactivate coupon: $e');
    }
  }

  // Hard delete coupon
  Future<void> deleteCoupon(String couponId) async {
    try {
      await _client.from('coupons').delete().eq('id', couponId);
    } catch (e) {
      throw Exception('Failed to delete coupon: $e');
    }
  }

  // Redeem coupon (uses atomic database function to prevent race conditions)
  Future<void> redeemCoupon({
    required String couponId,
    required String userId,
    required String method,
  }) async {
    return PerformanceService.trackOperation(
      'redeem_coupon',
      () async {
        try {
          LoggingService.userAction('redeem_coupon', properties: {
            'coupon_id': couponId,
            'method': method,
          });

          // Call atomic redemption function that handles all checks and updates in one transaction
          final response = await _client.rpc(
            'redeem_coupon_atomic',
            params: {
              'p_coupon_id': couponId,
              'p_user_id': userId,
              'p_method': method,
            },
          );

          // Parse the JSON response
          final result = response as Map<String, dynamic>;
          final success = result['success'] as bool? ?? false;

          if (!success) {
            final errorMessage = result['error'] as String? ?? 'Failed to redeem coupon';
            throw Exception(errorMessage);
          }

          LoggingService.info('Coupon redeemed successfully', {
            'coupon_id': couponId,
            'method': method,
          });
        } catch (e, stackTrace) {
          LoggingService.error(
            'Failed to redeem coupon',
            error: e,
            stackTrace: stackTrace,
            context: {
              'coupon_id': couponId,
              'user_id': userId,
              'method': method,
            },
          );
          // Re-throw with more context if it's not already our formatted error
          if (e is Exception && e.toString().contains('Failed to redeem coupon')) {
            rethrow;
          }
          throw Exception('Failed to redeem coupon: $e');
        }
      },
      attributes: {
        'coupon_id': couponId,
        'method': method,
      },
    );
  }

  // Check if user has redeemed a coupon
  Future<bool> hasUserRedeemedCoupon(String couponId, String userId) async {
    try {
      final response = await _client
          .from('coupon_redemptions')
          .select()
          .eq('coupon_id', couponId)
          .eq('user_id', userId)
          .limit(1);

      return (response as List).isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  // Fetch coupons by category/cuisine type
  Future<List<Coupon>> fetchCouponsByCategory({
    required String category,
    int limit = 100,
    int offset = 0,
  }) async {
    try {
      final now = DateTime.now().toIso8601String();
      
      // Fetch all active coupons first, then filter by category in app
      // This is more reliable than complex Supabase queries
      final response = await _client
          .from('coupons')
          .select('''
            *,
            restaurants!inner(
              name, 
              image_url, 
              cover_image_url, 
              address,
              city, 
              state, 
              verified, 
              cuisine_type, 
              categories,
              is_featured
            )
          ''')
          .eq('is_active', true)
          .lte('start_at', now)
          .gte('end_at', now)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      final allCoupons = (response as List? ?? []).map((json) {
        final couponData = Map<String, dynamic>.from(json);
        final restaurant = couponData['restaurants'] as Map<String, dynamic>?;
        
        return Coupon.fromJson({
          ...couponData,
          'restaurant_name': restaurant?['name'],
          'restaurant_image_url': restaurant?['image_url'],
          'restaurant_cover_image_url': restaurant?['cover_image_url'],
          'restaurant_address': restaurant?['address'],
          'restaurant_city': restaurant?['city'],
          'restaurant_state': restaurant?['state'],
          'restaurant_cuisine_type': restaurant?['cuisine_type'],
          'restaurant_categories': restaurant?['categories'],
          'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
          'restaurant_verified': restaurant?['verified'] as bool? ?? false,
        });
      }).toList();

      // Filter by category in app
      final categoryLower = category.toLowerCase();
      final filteredCoupons = allCoupons.where((coupon) {
        // First check if coupon has reached usage limit
        if (coupon.totalLimit != null) {
          final usedCount = coupon.usedCount ?? 0;
          if (usedCount >= coupon.totalLimit!) {
            return false;
          }
        }
        
        // Check cuisine type
        if (coupon.restaurantCuisineType != null) {
          if (coupon.restaurantCuisineType!.toLowerCase().contains(categoryLower)) {
            return true;
          }
        }
        
        // Check categories array
        if (coupon.restaurantCategories != null && coupon.restaurantCategories!.isNotEmpty) {
          for (final cat in coupon.restaurantCategories!) {
            if (cat.toLowerCase().contains(categoryLower)) {
              return true;
            }
          }
        }
        
        return false;
      }).toList();

      // Sort by featured restaurants first, then by created_at (descending)
      filteredCoupons.sort((a, b) {
        // Featured restaurants first
        if (a.restaurantIsFeatured != b.restaurantIsFeatured) {
          return b.restaurantIsFeatured ? 1 : -1;
        }
        // Then by created_at (newest first)
        return b.createdAt.compareTo(a.createdAt);
      });

      return filteredCoupons;
    } catch (e) {
      throw Exception('Failed to fetch coupons by category: $e');
    }
  }

  // Fetch featured coupons (recently added, almost gone, ending soon)
  Future<List<Coupon>> fetchFeaturedCoupons({int limit = 15}) async {
    try {
      final now = DateTime.now().toIso8601String();
      final sevenDaysAgo = DateTime.now().subtract(const Duration(days: 7)).toIso8601String();
      
      // Fetch all active coupons
      final response = await _client
          .from('coupons')
          .select('''
            *,
            restaurants!inner(name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured)
          ''')
          .eq('is_active', true)
          .lte('start_at', now)
          .gte('end_at', now)
          .order('created_at', ascending: false)
          .limit(100); // Get more to filter from

      final allCoupons = (response as List? ?? []).map((json) {
        final couponData = Map<String, dynamic>.from(json);
        final restaurant = couponData['restaurants'] as Map<String, dynamic>?;
        
        return Coupon.fromJson({
          ...couponData,
          'restaurant_name': restaurant?['name'],
          'restaurant_image_url': restaurant?['image_url'],
          'restaurant_cover_image_url': restaurant?['cover_image_url'],
          'restaurant_address': restaurant?['address'],
          'restaurant_city': restaurant?['city'],
          'restaurant_state': restaurant?['state'],
          'restaurant_cuisine_type': restaurant?['cuisine_type'],
          'restaurant_categories': restaurant?['categories'],
          'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
          'restaurant_verified': restaurant?['verified'] as bool? ?? false,
        });
      }).toList();

      // Sort by featured restaurants first, then by created_at (descending)
      allCoupons.sort((a, b) {
        // Featured restaurants first
        if (a.restaurantIsFeatured != b.restaurantIsFeatured) {
          return b.restaurantIsFeatured ? 1 : -1;
        }
        // Then by created_at (newest first)
        return b.createdAt.compareTo(a.createdAt);
      });

      // Filter and categorize featured coupons
      final featuredCoupons = <Coupon>[];
      final seenIds = <String>{};

      // 1. Recently added (last 7 days)
      // Parse the date we just created - should always succeed, but handle errors gracefully
      final sevenDaysAgoDate = DateTimeHelper.parseDateTime(
        sevenDaysAgo,
        fieldName: 'sevenDaysAgo',
      ) ?? DateTime.now().subtract(const Duration(days: 7));
      for (final coupon in allCoupons) {
        if (coupon.createdAt.isAfter(sevenDaysAgoDate) && 
            !seenIds.contains(coupon.id)) {
          featuredCoupons.add(coupon);
          seenIds.add(coupon.id);
          if (featuredCoupons.length >= limit) break;
        }
      }

      // 2. Almost gone (less than 30% remaining)
      if (featuredCoupons.length < limit) {
        for (final coupon in allCoupons) {
          if (seenIds.contains(coupon.id)) continue;
          if (coupon.totalLimit != null && coupon.totalLimit! > 0) {
            final remaining = coupon.totalLimit! - (coupon.usedCount ?? 0);
            final percentage = remaining / coupon.totalLimit!;
            if (percentage <= 0.3 && percentage > 0) {
              featuredCoupons.add(coupon);
              seenIds.add(coupon.id);
              if (featuredCoupons.length >= limit) break;
            }
          }
        }
      }

      // 3. Ending soon (expires in next 7 days)
      if (featuredCoupons.length < limit) {
        for (final coupon in allCoupons) {
          if (seenIds.contains(coupon.id)) continue;
          final daysUntilEnd = coupon.endAt.difference(DateTime.now()).inDays;
          if (daysUntilEnd <= 7 && daysUntilEnd > 0) {
            featuredCoupons.add(coupon);
            seenIds.add(coupon.id);
            if (featuredCoupons.length >= limit) break;
          }
        }
      }

      return featuredCoupons.take(limit).toList();
    } catch (e) {
      throw Exception('Failed to fetch featured coupons: $e');
    }
  }

  // Fetch premium coupons (from featured restaurants)
  Future<List<Coupon>> fetchPremiumCoupons({int limit = 10}) async {
    try {
      final now = DateTime.now().toIso8601String();
      
      // Fetch active coupons (filter by is_featured in application layer)
      // Note: PostgREST filtering on joined table columns can be unreliable
      final response = await _client
          .from('coupons')
          .select('''
            *,
            restaurants!inner(name, image_url, cover_image_url, address, city, state, verified, cuisine_type, categories, is_featured)
          ''')
          .eq('is_active', true)
          .lte('start_at', now)
          .gte('end_at', now)
          .order('created_at', ascending: false)
          .limit(limit * 2); // Fetch more to filter from

      final allCoupons = <Coupon>[];
      
      for (var json in response as List? ?? []) {
        try {
          final couponData = Map<String, dynamic>.from(json);
          final restaurant = couponData['restaurants'] as Map<String, dynamic>?;
          
          final coupon = Coupon.fromJson({
            ...couponData,
            'restaurant_name': restaurant?['name'],
            'restaurant_image_url': restaurant?['image_url'],
            'restaurant_cover_image_url': restaurant?['cover_image_url'],
            'restaurant_address': restaurant?['address'],
            'restaurant_city': restaurant?['city'],
            'restaurant_state': restaurant?['state'],
            'restaurant_cuisine_type': restaurant?['cuisine_type'],
            'restaurant_categories': restaurant?['categories'],
            'restaurant_is_featured': restaurant?['is_featured'] as bool? ?? false,
            'restaurant_verified': restaurant?['verified'] as bool? ?? false,
          });
          
          // Filter out coupons that have reached their usage limit
          if (coupon.totalLimit != null) {
            final usedCount = coupon.usedCount ?? 0;
            if (usedCount >= coupon.totalLimit!) {
              continue;
            }
          }
          
          allCoupons.add(coupon);
        } catch (e) {
          LoggingService.warning('Failed to parse premium coupon', e);
        }
      }
      
      // Filter by featured restaurants in application layer
      final premiumCoupons = allCoupons
          .where((coupon) => coupon.restaurantIsFeatured == true)
          .take(limit)
          .toList();
      
      return premiumCoupons;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to fetch premium coupons',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading premium coupons'));
    }
  }

  Future<void> saveCoupon(String couponId, String userId) async {
    await SupabaseService.client.from('saved_coupons').insert({
      'coupon_id': couponId,
      'user_id': userId,
      'saved_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> unsaveCoupon(String couponId, String userId) async {
    await SupabaseService.client
        .from('saved_coupons')
        .delete()
        .eq('coupon_id', couponId)
        .eq('user_id', userId);
  }

  // Stream redemption status for a coupon (real-time updates)
  Stream<bool> streamHasUserRedeemedCoupon(String couponId, String userId) {
    try {
      return _client
          .from('coupon_redemptions')
          .stream(primaryKey: ['id'])
          .map((data) {
            final list = data as List;
            // Filter in the map function since streams don't support chained filters
            final filtered = list.where((item) {
              return item['coupon_id'] == couponId && item['user_id'] == userId;
            }).toList();
            return filtered.isNotEmpty;
          });
    } catch (e) {
      return Stream.value(false);
    }
  }

  // Stream coupon by ID with real-time updates
  Stream<Coupon> streamCouponById(String couponId) {
    try {
      return _client
          .from('coupons')
          .stream(primaryKey: ['id'])
          .eq('id', couponId)
          .asyncMap((data) async {
            if (data.isEmpty) {
              throw Exception('Coupon not found');
            }
            final json = data.first;
            
            // Fetch restaurant separately since streams don't support joins
            try {
              final restaurantId = json['restaurant_id'] as String;
              final restaurantResponse = await _client
                  .from('restaurants')
                  .select()
                  .eq('id', restaurantId)
                  .maybeSingle();
              
              if (restaurantResponse == null) {
                throw Exception('Restaurant not found for coupon');
              }
              
              return Coupon.fromJson({
                ...json,
                'restaurant_name': restaurantResponse['name'],
                'restaurant_image_url': restaurantResponse['image_url'],
                'restaurant_cover_image_url': restaurantResponse['cover_image_url'],
                'restaurant_address': restaurantResponse['address'],
                'restaurant_city': restaurantResponse['city'],
                'restaurant_state': restaurantResponse['state'],
                'restaurant_cuisine_type': restaurantResponse['cuisine_type'],
                'restaurant_categories': restaurantResponse['categories'],
                'restaurant_is_featured': restaurantResponse['is_featured'] as bool? ?? false,
                'restaurant_verified': restaurantResponse['verified'] as bool? ?? false,
              });
            } catch (e) {
              // If restaurant fetch fails, return coupon without restaurant data
              return Coupon.fromJson(json);
            }
          });
    } catch (e) {
      throw Exception('Failed to stream coupon: $e');
    }
  }

  // Stream coupons by restaurant (real-time updates)
  Stream<List<Coupon>> streamCouponsByRestaurant(String restaurantId) {
    try {
      return _client
          .from('coupons')
          .stream(primaryKey: ['id'])
          .eq('restaurant_id', restaurantId)
          .order('created_at', ascending: false)
          .map((data) {
            return (data as List)
                .map((json) => Coupon.fromJson(json))
                .where((coupon) => coupon.isActive && 
                    coupon.endAt.isAfter(DateTime.now()))
                .toList();
          });
    } catch (e) {
      throw Exception('Failed to stream restaurant coupons: $e');
    }
  }

  // Create or get today's coupon instance for a recurring template
  Future<String> createOrGetTodayInstance(String recurringCouponId) async {
    try {
      LoggingService.info('Creating/getting today\'s instance for recurring coupon', {
        'recurring_coupon_id': recurringCouponId,
      });

      // First, check if an instance already exists for today
      final today = DateTime.now();
      final todayStart = DateTime(today.year, today.month, today.day);
      final todayEnd = todayStart.add(const Duration(days: 1));

      final existingResponse = await _client
          .from('coupons')
          .select('id')
          .eq('recurring_coupon_id', recurringCouponId)
          .gte('start_at', todayStart.toIso8601String())
          .lt('start_at', todayEnd.toIso8601String())
          .maybeSingle();

      if (existingResponse != null) {
        final existingId = existingResponse['id'] as String;
        LoggingService.info('Found existing instance for today', {
          'coupon_id': existingId,
        });
        return existingId;
      }

      // No instance exists, create it via RPC (bypasses RLS)
      LoggingService.info('No instance found, creating new one via RPC');
      
      // Call the RPC function that creates the instance with SECURITY DEFINER
      final rpcResponse = await _client.rpc(
        'create_single_recurring_coupon_instance',
        params: {'p_recurring_coupon_id': recurringCouponId},
      );

      if (rpcResponse == null) {
        throw Exception('Failed to create coupon instance. Please try again.');
      }

      final newInstanceId = rpcResponse as String;

      LoggingService.info('Created new instance for today', {
        'coupon_id': newInstanceId,
      });
      return newInstanceId;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create/get today\'s coupon instance',
        error: e,
        stackTrace: stackTrace,
        context: {'recurring_coupon_id': recurringCouponId},
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'creating coupon instance',
      ));
    }
  }
}
