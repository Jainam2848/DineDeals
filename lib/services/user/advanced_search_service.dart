import 'package:flutter/foundation.dart';
import '../../models/coupon.dart';
import '../../models/restaurant.dart';
import '../../models/search_filters.dart';
import 'coupon_repository.dart';
import 'restaurant_repository.dart';
import '../shared/logging_service.dart';
import '../shared/performance_service.dart';

class AdvancedSearchService {
  final CouponRepository _couponRepo = CouponRepository();
  final RestaurantRepository _restaurantRepo = RestaurantRepository();

  /// Search coupons with advanced filters
  Future<List<Coupon>> searchCoupons({
    required SearchFilters filters,
  }) async {
    return PerformanceService.trackOperation(
      'advanced_search_coupons',
      () async {
        try {
          LoggingService.userAction('search_coupons', properties: {
            'has_query': (filters.searchQuery?.isNotEmpty ?? false).toString(),
            'cuisines_count': filters.cuisines.length.toString(),
            'price_levels_count': filters.priceLevels.length.toString(),
            'sort_by': filters.sortBy.toString(),
          });

          // Fetch coupons with pagination (limit to reasonable amount)
          final allCoupons = await _couponRepo.fetchCoupons(limit: 100);

          // Apply filters efficiently in a single pass
          var results = <Coupon>[];
          final query = filters.searchQuery?.toLowerCase() ?? '';
          final needsRestaurantData = filters.cuisines.isNotEmpty ||
              filters.priceLevels.isNotEmpty ||
              filters.openNow;

          // Pre-fetch restaurant data if needed (batch fetch)
          Map<String, Restaurant>? restaurantCache;
          if (needsRestaurantData && allCoupons.isNotEmpty) {
            restaurantCache = await _batchFetchRestaurants(allCoupons);
          }

          // Single pass filtering
          for (final coupon in allCoupons) {
            // Text search filter
            if (query.isNotEmpty) {
              final titleMatch = coupon.title.toLowerCase().contains(query);
              final descMatch = coupon.description.toLowerCase().contains(query);
              final restaurantMatch =
                  coupon.restaurantName?.toLowerCase().contains(query) ?? false;
              if (!titleMatch && !descMatch && !restaurantMatch) continue;
            }

            // Discount filter
            if (coupon.discountType == 'percent') {
              if (coupon.discountValue < filters.minDiscount ||
                  coupon.discountValue > filters.maxDiscount) {
                continue;
              }
            } else if (coupon.discountType == 'fixed') {
              // Convert fixed amount to percentage for comparison
              final percentEquivalent = (coupon.discountValue / 50) * 100;
              if (percentEquivalent < filters.minDiscount ||
                  percentEquivalent > filters.maxDiscount) {
                continue;
              }
            }

            // Expired filter
            if (!filters.showExpired && !coupon.isValid) continue;

            // Restaurant criteria filter (using cached data)
            if (needsRestaurantData) {
              final restaurant = restaurantCache?[coupon.restaurantId];
              if (restaurant == null) continue;

              // Cuisine filter (case-insensitive)
              if (filters.cuisines.isNotEmpty) {
                final filterCuisinesLower = filters.cuisines.map((c) => c.toLowerCase()).toList();
                final hasCuisine = restaurant.cuisineTypes
                        ?.any((c) => filterCuisinesLower.contains(c.toLowerCase())) ??
                    false;
                if (!hasCuisine) continue;
              }

              // Rating filter removed (reviews feature removed)

              // Price level filter
              if (filters.priceLevels.isNotEmpty) {
                final priceSymbols = filters.priceLevels.map((p) => p.symbol).toList();
                if (!priceSymbols.contains(restaurant.priceRange)) continue;
              }


              // Open now filter
              if (filters.openNow && !restaurant.isOpenNow) continue;
            }

            results.add(coupon);
          }

          // Sort results
          results = _sortCoupons(results, filters.sortBy);

          LoggingService.info(
            'Search completed',
            {'results_count': results.length, 'total_coupons': allCoupons.length},
          );

          return results;
        } catch (e, stackTrace) {
          LoggingService.error(
            'Search failed',
            error: e,
            stackTrace: stackTrace,
            context: {
              'query': filters.searchQuery ?? '',
              'filters': filters.toString(),
            },
          );
          return [];
        }
      },
      attributes: {
        'filters_count': filters.toString(),
      },
    );
  }

  /// Batch fetch restaurants to avoid N+1 query problem
  /// Uses a single database query instead of multiple individual queries
  Future<Map<String, Restaurant>> _batchFetchRestaurants(
    List<Coupon> coupons,
  ) async {
    final restaurantIds = coupons
        .map((c) => c.restaurantId)
        .toSet()
        .toList();
    
    if (restaurantIds.isEmpty) return {};
    
    // Fetch all restaurants in a single query (10x faster than N+1)
    return await _restaurantRepo.fetchRestaurantsByIds(restaurantIds);
  }


  /// Sort coupons based on selected option
  /// Premium coupons always appear first, then sorted within each group
  List<Coupon> _sortCoupons(
    List<Coupon> coupons,
    SortOption sortBy,
  ) {
    // First, separate premium and non-premium coupons
    final premium = <Coupon>[];
    final nonPremium = <Coupon>[];

    for (final coupon in coupons) {
      if (coupon.restaurantIsFeatured) {
        premium.add(coupon);
      } else {
        nonPremium.add(coupon);
      }
    }

    // Sort each group based on selected option
    switch (sortBy) {
      case SortOption.discountDesc:
        premium.sort((a, b) {
          final aValue = a.discountType == 'percent' ? a.discountValue : 0;
          final bValue = b.discountType == 'percent' ? b.discountValue : 0;
          return bValue.compareTo(aValue);
        });
        nonPremium.sort((a, b) {
          final aValue = a.discountType == 'percent' ? a.discountValue : 0;
          final bValue = b.discountType == 'percent' ? b.discountValue : 0;
          return bValue.compareTo(aValue);
        });
        break;

      case SortOption.discountAsc:
        premium.sort((a, b) {
          final aValue = a.discountType == 'percent' ? a.discountValue : 0;
          final bValue = b.discountType == 'percent' ? b.discountValue : 0;
          return aValue.compareTo(bValue);
        });
        nonPremium.sort((a, b) {
          final aValue = a.discountType == 'percent' ? a.discountValue : 0;
          final bValue = b.discountType == 'percent' ? b.discountValue : 0;
          return aValue.compareTo(bValue);
        });
        break;

      case SortOption.newest:
        premium.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        nonPremium.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;

      case SortOption.popular:
        premium.sort((a, b) {
          final aUsed = a.usedCount ?? 0;
          final bUsed = b.usedCount ?? 0;
          return bUsed.compareTo(aUsed);
        });
        nonPremium.sort((a, b) {
          final aUsed = a.usedCount ?? 0;
          final bUsed = b.usedCount ?? 0;
          return bUsed.compareTo(aUsed);
        });
        break;

      case SortOption.relevance:
      default:
        // Keep original order (relevance from text search) within each group
        break;
    }

    // Return premium first, then non-premium
    return [...premium, ...nonPremium];
  }

  /// Search restaurants with advanced filters
  Future<List<Restaurant>> searchRestaurants({
    required SearchFilters filters,
  }) async {
    return PerformanceService.trackOperation(
      'advanced_search_restaurants',
      () async {
        try {
          LoggingService.userAction('search_restaurants', properties: {
            'has_query': (filters.searchQuery?.isNotEmpty ?? false).toString(),
            'cuisines_count': filters.cuisines.length.toString(),
            'price_levels_count': filters.priceLevels.length.toString(),
          });

          // Fetch restaurants (with pagination)
          final allRestaurants = filters.searchQuery != null &&
                  filters.searchQuery!.isNotEmpty
              ? await _restaurantRepo.searchRestaurants(filters.searchQuery!)
              : await _restaurantRepo.fetchRestaurants(limit: 100);

          // Apply filters efficiently in a single pass
          final results = <Restaurant>[];
          final priceSymbols = filters.priceLevels.map((p) => p.symbol).toSet();

          for (final restaurant in allRestaurants) {
            // Cuisine filter (case-insensitive)
            if (filters.cuisines.isNotEmpty) {
              final filterCuisinesLower = filters.cuisines.map((c) => c.toLowerCase()).toList();
              final hasCuisine = restaurant.cuisineTypes
                      ?.any((c) => filterCuisinesLower.contains(c.toLowerCase())) ??
                  false;
              if (!hasCuisine) continue;
            }

            // Rating filter removed (reviews feature removed)

            // Price level filter
            if (filters.priceLevels.isNotEmpty &&
                !priceSymbols.contains(restaurant.priceRange)) {
              continue;
            }


            // Open now filter
            if (filters.openNow && !restaurant.isOpenNow) continue;

            results.add(restaurant);
          }

          // Sort results
          final sortedResults = _sortRestaurants(results, filters.sortBy);

          LoggingService.info(
            'Restaurant search completed',
            {'results_count': sortedResults.length, 'total_restaurants': allRestaurants.length},
          );

          return sortedResults;
        } catch (e, stackTrace) {
          LoggingService.error(
            'Restaurant search failed',
            error: e,
            stackTrace: stackTrace,
            context: {
              'query': filters.searchQuery ?? '',
              'filters': filters.toString(),
            },
          );
          return [];
        }
      },
      attributes: {
        'filters_count': filters.toString(),
      },
    );
  }

  /// Sort restaurants based on selected option
  List<Restaurant> _sortRestaurants(
    List<Restaurant> restaurants,
    SortOption sortBy,
  ) {
    // First, separate featured and non-featured restaurants
    final featured = <Restaurant>[];
    final nonFeatured = <Restaurant>[];
    
    for (final restaurant in restaurants) {
      if (restaurant.isFeatured) {
        featured.add(restaurant);
      } else {
        nonFeatured.add(restaurant);
      }
    }

    // Sort each group based on sort option
    switch (sortBy) {
      case SortOption.ratingDesc:
      case SortOption.ratingAsc:
        // Rating sorting removed (reviews feature removed)
        // Keep original order within each group
        break;

      case SortOption.popular:
        // Popular sorting removed (was based on review count)
        // Keep original order within each group
        break;

      case SortOption.relevance:
      default:
        // Keep original order within each group
        break;
    }

    // Return featured first, then non-featured
    return [...featured, ...nonFeatured];
  }

  /// Get available cuisines from all restaurants
  Future<List<String>> getAvailableCuisines() async {
    try {
      final restaurants = await _restaurantRepo.fetchRestaurants();
      final cuisinesSet = <String>{};

      for (final restaurant in restaurants) {
        if (restaurant.cuisineTypes != null) {
          cuisinesSet.addAll(restaurant.cuisineTypes!);
        }
      }

      final cuisines = cuisinesSet.toList()..sort();
      return cuisines;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error getting cuisines: $e');
      }
      return [];
    }
  }
}
