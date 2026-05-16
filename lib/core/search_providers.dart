import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/coupon.dart';
import '../models/restaurant.dart';
import '../models/search_filters.dart';
import 'constants/cuisine_types.dart';
import '../services/user/advanced_search_service.dart';
import '../services/user/search_history_service.dart';

/// Advanced search service provider
final advancedSearchServiceProvider = Provider<AdvancedSearchService>((ref) {
  return AdvancedSearchService();
});

/// Search history service provider
final searchHistoryServiceProvider = Provider<SearchHistoryService>((ref) {
  return SearchHistoryService();
});

/// Current search filters state
final searchFiltersProvider = StateProvider<SearchFilters>((ref) {
  return SearchFilters();
});

/// Search query provider
final searchQueryProvider = StateProvider<String>((ref) => '');

/// Active search tab (0 = Coupons, 1 = Restaurants)
final activeSearchTabProvider = StateProvider<int>((ref) => 0);

/// Search results for coupons
final searchCouponsResultsProvider =
    FutureProvider.family<List<Coupon>, SearchFilters>(
  (ref, filters) async {
    final service = ref.read(advancedSearchServiceProvider);
    return await service.searchCoupons(
      filters: filters,
    );
  },
);

/// Search results for restaurants
final searchRestaurantsResultsProvider =
    FutureProvider.family<List<Restaurant>, SearchFilters>(
  (ref, filters) async {
    final service = ref.read(advancedSearchServiceProvider);
    return await service.searchRestaurants(
      filters: filters,
    );
  },
);

/// Search history provider
final searchHistoryProvider = FutureProvider<List<SearchHistory>>((ref) async {
  final service = ref.read(searchHistoryServiceProvider);
  return await service.getHistory();
});

/// Recent searches provider
final recentSearchesProvider =
    FutureProvider.family<List<String>, int>((ref, limit) async {
  final service = ref.read(searchHistoryServiceProvider);
  return await service.getRecentSearches(limit: limit);
});

/// Popular searches provider
final popularSearchesProvider =
    FutureProvider.family<List<String>, int>((ref, limit) async {
  final service = ref.read(searchHistoryServiceProvider);
  return await service.getPopularSearches(limit: limit);
});

/// Available cuisines provider - returns predefined cuisine types
final availableCuisinesProvider = Provider<List<String>>((ref) {
  return CuisineTypes.names;
});

/// Filter visibility state
final showFiltersProvider = StateProvider<bool>((ref) => false);

/// Search suggestions provider (debounced)
/// Uses a string key format: "query|restaurantOnly|couponOnly" to avoid infinite loops
final searchSuggestionsProvider = FutureProvider.family<List<String>, String>(
  (ref, key) async {
    // Parse the key
    final parts = key.split('|');
    if (parts.length != 3) return [];
    
    final query = parts[0];
    final restaurantOnly = parts[1] == 'true';
    final couponOnly = parts[2] == 'true';
    
    // Debounce: wait a bit before fetching suggestions
    await Future.delayed(const Duration(milliseconds: 300));
    
    // If query changed during debounce, cancel (check current query)
    final currentQuery = ref.read(searchQueryProvider);
    if (currentQuery != query) {
      return [];
    }
    
    final service = ref.read(searchHistoryServiceProvider);
    return await service.getSearchSuggestions(
      query: query,
      limit: 8,
      includeRestaurants: !couponOnly,
      includeCoupons: !restaurantOnly,
    );
  },
);