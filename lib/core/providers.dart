import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/shared/supabase_service.dart';
import '../services/shared/network_service.dart';
import '../services/user/coupon_repository.dart';
import '../services/user/restaurant_repository.dart';
import '../services/user/profile_repository.dart';
import '../services/user/saved_repository.dart';
import '../services/restaurant/restaurant_dashboard_service.dart';
import '../models/user_profile.dart';
import '../models/user_type.dart';
import '../models/restaurant.dart';
import '../models/coupon.dart';
import '../models/coupon_display_item.dart';
import '../utils/error_message_helper.dart';
export 'providers/subscription_providers.dart';

// Repository Providers
final couponRepositoryProvider = Provider<CouponRepository>((ref) {
  return CouponRepository();
});

final restaurantRepositoryProvider = Provider<RestaurantRepository>((ref) {
  return RestaurantRepository();
});

final savedRepositoryProvider = Provider<SavedRepository>((ref) {
  return SavedRepository();
});

// Network Service Provider
final networkServiceProvider = Provider<NetworkService>((ref) {
  return NetworkService();
});

// Network Connectivity Status Provider
final networkStatusProvider = StreamProvider<bool>((ref) async* {
  final networkService = ref.watch(networkServiceProvider);
  
  // Initial check
  yield await networkService.hasInternetConnection();
  
  // Listen to connectivity changes
  await for (final _ in networkService.connectivityStream) {
    // When connectivity changes, verify actual internet access
    yield await networkService.hasInternetConnection();
  }
});

// Auth State Provider
final authStateProvider = StreamProvider((ref) {
  return SupabaseService.authStateChanges;
});

final currentUserProvider = Provider((ref) {
  return SupabaseService.currentUser;
});

// Profile Repository Provider
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository();
});

// Current User Profile Provider - refreshes when auth state changes
// Automatically creates a profile if one doesn't exist
final currentUserProfileProvider = FutureProvider.autoDispose<UserProfile?>((
  ref,
) async {
  // Watch auth state to ensure we refresh when user logs in/out
  final authStateAsync = ref.watch(authStateProvider);

  // Check if auth state is available and user is authenticated
  if (!authStateAsync.hasValue) {
    // Return null while loading or on error
    return null;
  }

  final authState = authStateAsync.value!;

  // Only fetch profile if user is authenticated
  if (authState.session == null) {
    return null;
  }

  final repository = ref.watch(profileRepositoryProvider);
  // Try to get profile, and create one if it doesn't exist
  return await repository.getUserProfile(createIfMissing: true);
});

// User Type Provider
final userTypeProvider = Provider<UserType?>((ref) {
  final profileAsync = ref.watch(currentUserProfileProvider);
  return profileAsync.value?.userType;
});

// Coupons Providers
final couponsProvider = FutureProvider<List<Coupon>>((ref) async {
  final repository = ref.watch(couponRepositoryProvider);
  return repository.fetchCoupons();
});

// All coupons provider for search (fetches more coupons)
final allCouponsProvider = FutureProvider.autoDispose<List<Coupon>>((ref) async {
  final repository = ref.watch(couponRepositoryProvider);
  return repository.fetchCoupons(limit: 100); // Fetch more coupons for search
});

// Filtered coupons by category provider - fetches ALL coupons for that category (not paginated)
final filteredCouponsProvider = FutureProvider.family<List<Coupon>, String?>((
  ref,
  category,
) async {
  final repository = ref.watch(couponRepositoryProvider);
  if (category == null || category.isEmpty) {
    return repository.fetchCoupons(limit: 100); // Fetch more for filtering
  }
  // Fetch all coupons for the category (limit 500 to ensure we get all matches, even if not loaded on home screen)
  return repository.fetchCouponsByCategory(category: category, limit: 500);
});

// Featured Coupons Provider (for homepage)
final featuredCouponsProvider = FutureProvider.autoDispose<List<Coupon>>((ref) async {
  final repository = ref.watch(couponRepositoryProvider);
  return repository.fetchFeaturedCoupons(limit: 15);
});

// Premium Coupons Provider (for homepage carousel)
final premiumCouponsProvider = FutureProvider.autoDispose<List<Coupon>>((ref) async {
  final repository = ref.watch(couponRepositoryProvider);
  try {
    return await repository.fetchPremiumCoupons(limit: 10); // Limit for carousel
  } catch (e, _) {
    // Log error if logging service is available, otherwise just return empty list
    debugPrint('Failed to fetch premium coupons: $e');
    return []; // Return empty list gracefully
  }
});

// Recurring Coupons Provider (for homepage carousel)
final recurringCouponsProvider = FutureProvider.autoDispose<List<CouponDisplayItem>>((ref) async {
  final repository = ref.watch(couponRepositoryProvider);
  try {
    return await repository.fetchAllRecurringCouponsForHome(limit: 10); // Limit for carousel
  } catch (e, _) {
    // Log error if logging service is available, otherwise just return empty list
    debugPrint('Failed to fetch recurring coupons: $e');
    return []; // Return empty list gracefully
  }
});

// Premium Recurring Coupons Provider (for homepage carousel - recurring deals from featured restaurants)
final premiumRecurringCouponsProvider = FutureProvider.autoDispose<List<CouponDisplayItem>>((ref) async {
  final repository = ref.watch(couponRepositoryProvider);
  try {
    return await repository.fetchPremiumRecurringCouponsForHome(limit: 10); // Limit for carousel
  } catch (e, _) {
    // Log error if logging service is available, otherwise just return empty list
    debugPrint('Failed to fetch premium recurring coupons: $e');
    return []; // Return empty list gracefully
  }
});

// Featured restaurants provider
final featuredRestaurantsProvider = FutureProvider.autoDispose<List<Restaurant>>((ref) {
  final repository = ref.watch(restaurantRepositoryProvider);
  return repository.fetchFeaturedRestaurants();
});

typedef HasRedeemedKey = ({String couponId, String? userId});

// Update couponByIdProvider to use stream
final couponByIdProvider = StreamProvider.family<Coupon, String>((ref, couponId) {
  final repository = ref.watch(couponRepositoryProvider);
  return repository.streamCouponById(couponId);
});

// Update hasRedeemedProvider to use stream
final hasRedeemedProvider = StreamProvider.family<bool, HasRedeemedKey>((ref, key) {
  final repository = ref.watch(couponRepositoryProvider);
  final userId = key.userId;
  if (userId == null) {
    return Stream.value(false);
  }
  return repository.streamHasUserRedeemedCoupon(key.couponId, userId);
});

// Restaurants Providers - UPDATED TO USE STREAMS
final restaurantsProvider = StreamProvider<List<Restaurant>>((ref) {
  final repository = ref.watch(restaurantRepositoryProvider);
  return repository.streamRestaurants(limit: 100, verifiedOnly: false);
});

final restaurantByIdProvider = StreamProvider.family<Restaurant?, String>((ref, restaurantId) {
  final repository = ref.watch(restaurantRepositoryProvider);
  return repository.streamRestaurantById(restaurantId);
});

final restaurantCouponsProvider = FutureProvider.autoDispose.family<List<CouponDisplayItem>, String>((
  ref,
  String restaurantId,
) async {
  final repository = ref.watch(couponRepositoryProvider);
  return repository.fetchCouponsByRestaurant(restaurantId);
});

// Restaurant Dashboard Providers
final restaurantDashboardServiceProvider = Provider<RestaurantDashboardService>(
  (ref) {
    return RestaurantDashboardService();
  },
);

// Restaurant Dashboard Tab Navigation Provider
final restaurantDashboardTabProvider =
    StateNotifierProvider<RestaurantDashboardTabNotifier, int>((ref) {
      return RestaurantDashboardTabNotifier();
    });

class RestaurantDashboardTabNotifier extends StateNotifier<int> {
  RestaurantDashboardTabNotifier() : super(0);

  void navigateToTab(int index) {
    state = index;
  }
}

// Restaurant owned by current user - FIXED TO USE DIRECT QUERY
final restaurantByOwnerProvider = FutureProvider.autoDispose<Restaurant?>((ref) async {
  final service = ref.watch(restaurantDashboardServiceProvider);
  return await service.getRestaurantByOwner();
});

// Coupons for restaurant owned by current user
final currentRestaurantCouponsProvider =
    FutureProvider.autoDispose<List<Coupon>>((ref) async {
      final service = ref.watch(restaurantDashboardServiceProvider);
      return await service.getRestaurantCoupons();
    });

// Dashboard statistics - Make it reactive to coupon changes
final restaurantDashboardStatsProvider = StreamProvider<Map<String, dynamic>?>((ref) async* {
  final service = ref.watch(restaurantDashboardServiceProvider);
  final restaurant = await service.getRestaurantByOwner();
  
  if (restaurant == null) {
    yield null;
    return;
  }
  
  // Watch coupon stream to update stats when coupons change
  final repository = ref.watch(couponRepositoryProvider);
  final couponsStream = repository.streamCouponsByRestaurant(restaurant.id);
  
  await for (final coupons in couponsStream) {
    // Calculate stats from current coupons
    final totalCoupons = coupons.length;
    final activeCoupons = coupons.where((c) => c.isActive && !c.isExpired).length;
    
    // Get redemptions count
    try {
      final redemptions = await SupabaseService.client
          .from('coupon_redemptions')
          .select('id')
          .inFilter('coupon_id', coupons.map((c) => c.id).toList());
      
      final totalRedemptions = (redemptions as List).length;
      
      yield {
        'total_coupons': totalCoupons,
        'active_coupons': activeCoupons,
        'total_redemptions': totalRedemptions,
      };
    } catch (e) {
      yield {
        'total_coupons': totalCoupons,
        'active_coupons': activeCoupons,
        'total_redemptions': 0,
      };
    }
  }
});

// Analytics data
final restaurantAnalyticsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
      final service = ref.watch(restaurantDashboardServiceProvider);
      return await service.getAnalytics();
    });

// Pagination data class
class CouponsPaginationData {
  final List<Coupon> coupons;
  final bool hasMore;
  final bool isLoadingMore;
  final bool isInitialLoading;
  final int currentOffset;

  CouponsPaginationData({
    required this.coupons,
    required this.hasMore,
    required this.isLoadingMore,
    required this.isInitialLoading,
    required this.currentOffset,
  });
}

// Paginated coupons provider
final couponsProviderWithPagination = StateNotifierProvider.family<CouponsPaginationNotifier, CouponsPaginationData, int>(
  (ref, limit) => CouponsPaginationNotifier(ref.watch(couponRepositoryProvider), limit),
);

class CouponsPaginationNotifier extends StateNotifier<CouponsPaginationData> {
  final CouponRepository _repository;
  final int _limit;
  bool _isLoading = false;

  CouponsPaginationNotifier(this._repository, this._limit)
      : super(CouponsPaginationData(
          coupons: [],
          hasMore: true,
          isLoadingMore: false,
          isInitialLoading: true,
          currentOffset: 0,
        )) {
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    if (_isLoading) return;
    _isLoading = true;
    try {
      final coupons = await _repository.fetchCoupons(limit: _limit, offset: 0);
      state = CouponsPaginationData(
        coupons: coupons,
        hasMore: coupons.length == _limit,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: coupons.length,
      );
    } catch (e) {
      // Handle error - set hasMore to false on error
      state = CouponsPaginationData(
        coupons: [],
        hasMore: false,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: 0,
      );
    } finally {
      _isLoading = false;
    }
  }

  Future<void> loadMore() async {
    if (_isLoading || !state.hasMore) return;
    _isLoading = true;
    state = CouponsPaginationData(
      coupons: state.coupons,
      hasMore: state.hasMore,
      isLoadingMore: true,
      isInitialLoading: false,
      currentOffset: state.currentOffset,
    );
    try {
      final newCoupons = await _repository.fetchCoupons(
        limit: _limit,
        offset: state.currentOffset,
      );
      state = CouponsPaginationData(
        coupons: [...state.coupons, ...newCoupons],
        hasMore: newCoupons.length == _limit,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: state.currentOffset + newCoupons.length,
      );
    } catch (e) {
      state = CouponsPaginationData(
        coupons: state.coupons,
        hasMore: state.hasMore,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: state.currentOffset,
      );
    } finally {
      _isLoading = false;
    }
  }
}

// Restaurants Pagination data class
class RestaurantsPaginationData {
  final List<Restaurant> restaurants;
  final bool hasMore;
  final bool isLoadingMore;
  final bool isInitialLoading;
  final int currentOffset;
  final Object? error;
  final StackTrace? errorStack;

  RestaurantsPaginationData({
    required this.restaurants,
    required this.hasMore,
    required this.isLoadingMore,
    required this.isInitialLoading,
    required this.currentOffset,
    this.error,
    this.errorStack,
  });
  
  bool get hasError => error != null;
  
  /// Get a user-friendly error message from the stored error
  String? getErrorMessage() {
    if (error == null) return null;
    // Import ErrorMessageHelper at the top
    try {
      return ErrorMessageHelper.getUserFriendlyMessage(error, 'loading restaurants');
    } catch (e) {
      return 'Unable to load restaurants. Please try again.';
    }
  }
}

// Paginated restaurants provider
final restaurantsProviderWithPagination = StateNotifierProvider.family<RestaurantsPaginationNotifier, RestaurantsPaginationData, int>(
  (ref, limit) => RestaurantsPaginationNotifier(ref.watch(restaurantRepositoryProvider), limit),
);

class RestaurantsPaginationNotifier extends StateNotifier<RestaurantsPaginationData> {
  final RestaurantRepository _repository;
  final int _limit;
  bool _isLoading = false;

  RestaurantsPaginationNotifier(this._repository, this._limit)
      : super(RestaurantsPaginationData(
          restaurants: [],
          hasMore: true,
          isLoadingMore: false,
          isInitialLoading: true,
          currentOffset: 0,
        )) {
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    if (_isLoading) return;
    _isLoading = true;
    try {
      final restaurants = await _repository.fetchRestaurants(limit: _limit, offset: 0, verifiedOnly: false);
      state = RestaurantsPaginationData(
        restaurants: restaurants,
        hasMore: restaurants.length == _limit,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: restaurants.length,
        error: null,
        errorStack: null,
      );
    } catch (e, stack) {
      // Store error in state so UI can display it
      state = RestaurantsPaginationData(
        restaurants: [],
        hasMore: false,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: 0,
        error: e,
        errorStack: stack,
      );
    } finally {
      _isLoading = false;
    }
  }

  Future<void> loadMore() async {
    if (_isLoading || !state.hasMore) return;
    _isLoading = true;
    state = RestaurantsPaginationData(
      restaurants: state.restaurants,
      hasMore: state.hasMore,
      isLoadingMore: true,
      isInitialLoading: false,
      currentOffset: state.currentOffset,
    );
    try {
      final newRestaurants = await _repository.fetchRestaurants(
        limit: _limit,
        offset: state.currentOffset,
        verifiedOnly: false,
      );
      state = RestaurantsPaginationData(
        restaurants: [...state.restaurants, ...newRestaurants],
        hasMore: newRestaurants.length == _limit,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: state.currentOffset + newRestaurants.length,
        error: null,
        errorStack: null,
      );
    } catch (e, stack) {
      // Store error but keep existing restaurants
      state = RestaurantsPaginationData(
        restaurants: state.restaurants,
        hasMore: state.hasMore,
        isLoadingMore: false,
        isInitialLoading: false,
        currentOffset: state.currentOffset,
        error: e,
        errorStack: stack,
      );
    } finally {
      _isLoading = false;
    }
  }
}