import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../core/constants/cuisine_types.dart';
import '../../../models/user_profile.dart'; // Add this import
import '../../../../widgets/user/coupon_card.dart';
import '../../../../widgets/user/restaurant_card.dart';
import '../../../../widgets/shared/category_chip.dart';
import '../../../../widgets/shared/network_error_widget.dart';
import '../../../../widgets/common/skeleton_loader.dart';
import '../../../../widgets/common/empty_state.dart';
import '../profile/profile_screen.dart';
import '../search/advanced_search_screen.dart';
import '../saved/saved_screen.dart';
import '../coupons/all_premium_deals_screen.dart';
import '../coupons/all_recurring_deals_screen.dart';
import '../../../../services/shared/supabase_service.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final int initialTab;
  
  const HomeScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late int _currentIndex;
  String? _selectedCategory;
  
  // Search controllers
  final TextEditingController _couponsSearchController = TextEditingController();
  final TextEditingController _restaurantsSearchController = TextEditingController();
  final TextEditingController _homeSearchController = TextEditingController();
  
  // Search query states
  String _couponsSearchQuery = '';
  String _restaurantsSearchQuery = '';
  String _homeSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    
    // Add listeners to search controllers
    _couponsSearchController.addListener(() {
      setState(() {
        _couponsSearchQuery = _couponsSearchController.text.toLowerCase();
      });
    });
    
    _restaurantsSearchController.addListener(() {
      setState(() {
        _restaurantsSearchQuery = _restaurantsSearchController.text.toLowerCase();
      });
    });
    
    _homeSearchController.addListener(() {
      setState(() {
        _homeSearchQuery = _homeSearchController.text.toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _couponsSearchController.dispose();
    _restaurantsSearchController.dispose();
    _homeSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Fetch user profile for the welcome message
    final userProfileAsync = ref.watch(currentUserProfileProvider);
    
    return Scaffold(
      appBar: _buildAppBar(userProfileAsync),
      body: _buildBody(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() => _currentIndex = index);
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.local_offer_outlined),
            activeIcon: Icon(Icons.local_offer),
            label: 'Coupons',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.restaurant_outlined),
            activeIcon: Icon(Icons.restaurant),
            label: 'Restaurants',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.bookmark_outline),
            activeIcon: Icon(Icons.bookmark),
            label: 'Saved',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget? _buildAppBar(AsyncValue<UserProfile?> userProfileAsync) {
    // Hide AppBar for Saved and Profile tabs (they have their own)
    if (_currentIndex == 3 || _currentIndex == 4) {
      return null;
    }

    // Home tab - Welcome message
    if (_currentIndex == 0) {
      return AppBar(
        titleSpacing: 16, // Add spacing from the left edge
        title: Align(
          alignment: Alignment.centerLeft,
          child: userProfileAsync.when(
            data: (profile) {
              final meta = SupabaseService.currentUser?.userMetadata ?? {};
              final metaName = (meta['full_name'] ?? meta['name'] ?? meta['display_name']) as String?;
              final fullName = (profile?.fullName?.trim().isNotEmpty ?? false)
                  ? profile!.fullName!
                  : (metaName?.toString().trim().isNotEmpty ?? false)
                      ? metaName!.toString()
                      : null;
              final firstName = fullName?.split(RegExp(r'\s+')).first
                  ?? SupabaseService.currentUser?.email?.split('@').first
                  ?? 'User';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Welcome,',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  Text(
                    firstName,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              );
            },
            loading: () => const Text('Welcome'),
            error: (_, __) => const Text('Welcome'),
          ),
        ),
      );
    }

    // Coupons tab (index 1)
    if (_currentIndex == 1) {
      return AppBar(
        title: const Text('Coupons'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              if (!mounted) return;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const AdvancedSearchScreen(
                    couponOnly: true,
                    initialTabIndex: 0,
                  ),
                ),
              );
            },
            tooltip: 'Search Coupons',
          ),
        ],
      );
    }

    // Restaurants tab (index 2)
    if (_currentIndex == 2) {
      return AppBar(
        title: const Text('Restaurants'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              if (!mounted) return;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const AdvancedSearchScreen(
                    restaurantOnly: true,
                    initialTabIndex: 1,
                  ),
                ),
              );
            },
            tooltip: 'Search Restaurants',
          ),
        ],
      );
    }

    return null;
  }

  Widget _buildBody() {
    switch (_currentIndex) {
      case 0:
        return _buildHomeTab();
      case 1:
        return _buildCouponsTab();
      case 2:
        return _buildRestaurantsTab();
      case 3:
        return _buildSavedTab();
      case 4:
        return _buildProfileTab();
      default:
        return _buildHomeTab();
    }
  }

  Widget _buildHomeTab() {
    // Use featured coupons for homepage, filtered by category if selected
    final couponsAsync = _selectedCategory != null
        ? ref.watch(filteredCouponsProvider(_selectedCategory))
        : ref.watch(featuredCouponsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        if (_selectedCategory != null) {
          ref.invalidate(filteredCouponsProvider(_selectedCategory));
        } else {
          ref.invalidate(featuredCouponsProvider);
        }
      },
      child: CustomScrollView(
        slivers: [
          // Pinned Search Bar
          SliverPersistentHeader(
            pinned: true,
            delegate: _SearchBarHeaderDelegate(
              child: Container(
                color: Theme.of(context).scaffoldBackgroundColor,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: _buildLiveSearchField(
                  controller: _homeSearchController,
                  hint: 'Search for restaurants or deals...',
                ),
              ),
            ),
          ),
          // Welcome Section
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Find Great Deals',
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 32,
                          letterSpacing: -0.5,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Discover amazing discounts at restaurants near you',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Colors.grey.shade700,
                          fontSize: 16,
                          height: 1.4,
                        ),
                  ),
                ],
              ),
            ),
          ),
          // Premium Deals Section - smooth carousel
          SliverToBoxAdapter(
            child: _buildPremiumFeaturedSection(),
          ),

          // Featured Restaurants Section
          SliverToBoxAdapter(
            child: _buildFeaturedRestaurantsSection(),
          ),

          // Recurring Deals Section (All Recurring - includes premium)
          SliverToBoxAdapter(
            child: _buildRecurringCouponsSection(),
          ),

          // Category Filters - above All Deals section
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildCategoryFilters(),
            ),
          ),

          // Regular Deals Section
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 32),
                  // Section Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              Icons.local_offer,
                              color: Theme.of(context).colorScheme.primary,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedCategory != null
                                    ? '$_selectedCategory Deals'
                                    : 'All Deals',
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 22,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Discover great offers',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Colors.grey.shade600,
                                      fontSize: 13,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      _buildSeeAllButton(),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),

          // Regular Coupons List
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: couponsAsync.when(
              data: (coupons) {
                // Filter out premium coupons from the regular list to avoid duplication
                final nonPremiumCoupons = coupons.where((c) => !c.restaurantIsFeatured).toList();
                
                // Filter coupons based on search query
                final filteredCoupons = _homeSearchQuery.isEmpty
                    ? nonPremiumCoupons
                    : nonPremiumCoupons.where((coupon) {
                        final titleMatch = coupon.title.toLowerCase().contains(_homeSearchQuery);
                        final descMatch = coupon.description.toLowerCase().contains(_homeSearchQuery);
                        final restaurantMatch = coupon.restaurantName?.toLowerCase().contains(_homeSearchQuery) ?? false;
                        final cuisineMatch = coupon.restaurantCuisineType?.toLowerCase().contains(_homeSearchQuery) ?? false;
                        return titleMatch || descMatch || restaurantMatch || cuisineMatch;
                      }).toList();

                if (filteredCoupons.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _homeSearchQuery.isNotEmpty
                                ? Icons.search_off
                                : Icons.local_offer_outlined,
                            size: 64,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _homeSearchQuery.isNotEmpty
                                ? 'No results found'
                                : (_selectedCategory != null
                                    ? 'No $_selectedCategory coupons available'
                                    : 'No coupons available'),
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  color: Colors.grey,
                                ),
                          ),
                          if (_homeSearchQuery.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Try adjusting your search',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Colors.grey.shade600,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            TextButton.icon(
                              onPressed: () {
                                _homeSearchController.clear();
                              },
                              icon: const Icon(Icons.clear, size: 18),
                              label: const Text('Clear Search'),
                            ),
                          ] else if (_selectedCategory != null) ...[
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () {
                                setState(() => _selectedCategory = null);
                              },
                              icon: const Icon(Icons.clear, size: 18),
                              label: const Text('Clear Filter'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: index == filteredCoupons.length - 1 ? 32 : 20,
                        ),
                        child: CouponCard(coupon: filteredCoupons[index]),
                      );
                    },
                    childCount: filteredCoupons.length,
                  ),
                );
              },
              loading: () => SliverFillRemaining(
                hasScrollBody: false,
                child: const Center(
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (error, stack) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 80),
                  child: NetworkAwareErrorWidget(
                    error: error,
                    customTitle: 'Failed to load coupons',
                    onRetry: () {
                      ref.invalidate(featuredCouponsProvider);
                      if (_selectedCategory != null) {
                        ref.invalidate(filteredCouponsProvider(_selectedCategory));
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCouponsTab() {
    // Use paginated provider - loads 10 coupons initially
    final couponsPaginationNotifier = ref.watch(couponsProviderWithPagination(10).notifier);
    final couponsPaginationState = ref.watch(couponsProviderWithPagination(10));

    return RefreshIndicator(
      onRefresh: () async {
        // Reset pagination by invalidating and recreating
        ref.invalidate(couponsProviderWithPagination(10));
      },
      child: Builder(
        builder: (context) {
          final coupons = couponsPaginationState.coupons;
          final hasMore = couponsPaginationState.hasMore;
          final isLoadingMore = couponsPaginationState.isLoadingMore;

          // Filter coupons based on search query
          final filteredCoupons = _couponsSearchQuery.isEmpty
              ? coupons
              : coupons.where((coupon) {
                  final titleMatch = coupon.title.toLowerCase().contains(_couponsSearchQuery);
                  final descMatch = coupon.description.toLowerCase().contains(_couponsSearchQuery);
                  final restaurantMatch = coupon.restaurantName?.toLowerCase().contains(_couponsSearchQuery) ?? false;
                  final cuisineMatch = coupon.restaurantCuisineType?.toLowerCase().contains(_couponsSearchQuery) ?? false;
                  return titleMatch || descMatch || restaurantMatch || cuisineMatch;
                }).toList();

          // Show loading state on initial load
          if (couponsPaginationState.isInitialLoading) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          // Show empty state if no coupons after initial load
          if (coupons.isEmpty) {
            return CustomScrollView(
              slivers: [
                // Pinned Search Bar
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _SearchBarHeaderDelegate(
                    child: Container(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: _buildLiveSearchField(
                        controller: _couponsSearchController,
                        hint: 'Search coupons, restaurants...',
                      ),
                    ),
                  ),
                ),
                SliverFillRemaining(
                  child: EmptyStateWidget(
                    icon: Icons.local_offer_outlined,
                    title: 'No Coupons Available',
                    message: 'Check back later for new deals!',
                  ),
                ),
              ],
            );
          }

          return CustomScrollView(
            slivers: [
              // Pinned Search Bar
              SliverPersistentHeader(
                pinned: true,
                delegate: _SearchBarHeaderDelegate(
                  child: Container(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _buildLiveSearchField(
                      controller: _couponsSearchController,
                      hint: 'Search coupons, restaurants...',
                    ),
                  ),
                ),
              ),
              // Results count
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_offer,
                        color: Theme.of(context).primaryColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _couponsSearchQuery.isEmpty
                            ? '${filteredCoupons.length} ${filteredCoupons.length == 1 ? 'Coupon' : 'Coupons'} Available'
                            : '${filteredCoupons.length} ${filteredCoupons.length == 1 ? 'Result' : 'Results'} Found',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      if (_couponsSearchQuery.isNotEmpty) ...[
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            _couponsSearchController.clear();
                          },
                          icon: const Icon(Icons.clear, size: 18),
                          label: const Text('Clear'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Results
              if (filteredCoupons.isEmpty && _couponsSearchQuery.isNotEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No coupons found',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Try adjusting your search',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.grey.shade600,
                              ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index < filteredCoupons.length) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: CouponCard(coupon: filteredCoupons[index]),
                          );
                        } else if (hasMore && !isLoadingMore) {
                          // Load More button
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  couponsPaginationNotifier.loadMore();
                                },
                                icon: const Icon(Icons.expand_more),
                                label: const Text('Load More Coupons'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                ),
                              ),
                            ),
                          );
                        } else if (isLoadingMore) {
                          return const Padding(
                            padding: EdgeInsets.all(16.0),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                      childCount: filteredCoupons.length + (hasMore && !isLoadingMore ? 1 : 0) + (isLoadingMore ? 1 : 0),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),
            ],
          );
        },
      ),
    );
  }

  // Removed _buildSearchBar() - now using _buildLiveSearchField() for live search

  Widget _buildCategoryFilters() {
    // Use predefined cuisine types from constants
    final categories = CuisineTypes.all.map((cuisine) => {
      'name': cuisine.name,
      'icon': cuisine.icon,
      'color': cuisine.color,
    }).toList();

    // Determine if "All" is selected (when _selectedCategory is null)
    final isAllSelected = _selectedCategory == null;

    return SizedBox(
      height: 50,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(left: 16, right: 16), // Changed from left: 0
        itemCount: categories.length + 1, // +1 for "All" chip
        itemBuilder: (context, index) {
          // First item is "All" chip
          if (index == 0) {
            return CategoryChip(
              category: 'All',
              icon: Icons.apps,
              color: Theme.of(context).colorScheme.primary,
              isSelected: isAllSelected,
              onTap: () {
                setState(() {
                  _selectedCategory = null;
                });
                ref.invalidate(couponsProvider);
              },
            );
          }
          
          // Regular category chips
          final category = categories[index - 1];
          final isSelected = _selectedCategory == category['name'];
          return CategoryChip(
            category: category['name'] as String,
            icon: category['icon'] as IconData,
            color: category['color'] as Color,
            isSelected: isSelected,
            onTap: () {
              setState(() {
                _selectedCategory = category['name'] as String;
              });
              ref.invalidate(filteredCouponsProvider(category['name'] as String));
            },
          );
        },
      ),
    );
  }

  Widget _buildSeeAllButton() {
    return TextButton.icon(
      onPressed: () {
        setState(() => _currentIndex = 1);
      },
      icon: const Icon(Icons.arrow_forward, size: 18),
      label: const Text(
        'See All',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Widget _buildRestaurantsTab() {
    // Use paginated provider - loads 10 restaurants initially
    final restaurantsPaginationNotifier = ref.watch(restaurantsProviderWithPagination(10).notifier);
    final restaurantsPaginationState = ref.watch(restaurantsProviderWithPagination(10));

    return RefreshIndicator(
      onRefresh: () async {
        // Reset pagination by invalidating and recreating
        ref.invalidate(restaurantsProviderWithPagination(10));
      },
      child: Builder(
        builder: (context) {
          final restaurants = restaurantsPaginationState.restaurants;
          final hasMore = restaurantsPaginationState.hasMore;
          final isLoadingMore = restaurantsPaginationState.isLoadingMore;

          // Filter restaurants based on search query
          final filteredRestaurants = _restaurantsSearchQuery.isEmpty
              ? restaurants
              : restaurants.where((restaurant) {
                  final nameMatch = restaurant.name.toLowerCase().contains(_restaurantsSearchQuery);
                  final descMatch = restaurant.description.toLowerCase().contains(_restaurantsSearchQuery);
                  final addressMatch = restaurant.address.toLowerCase().contains(_restaurantsSearchQuery);
                  final cityMatch = restaurant.city?.toLowerCase().contains(_restaurantsSearchQuery) ?? false;
                  final cuisineMatch = restaurant.cuisineType?.toLowerCase().contains(_restaurantsSearchQuery) ?? false;
                  final categoryMatch = restaurant.categories.any((cat) => cat.toLowerCase().contains(_restaurantsSearchQuery));
                  return nameMatch || descMatch || addressMatch || cityMatch || cuisineMatch || categoryMatch;
                }).toList();

          // Show loading state on initial load
          if (restaurantsPaginationState.isInitialLoading) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          // Show error state if there's an error and no restaurants
          if (restaurantsPaginationState.hasError && restaurants.isEmpty) {
            return NetworkAwareErrorWidget(
              error: restaurantsPaginationState.error,
              customMessage: restaurantsPaginationState.getErrorMessage(),
              onRetry: () {
                ref.invalidate(restaurantsProviderWithPagination(10));
              },
            );
          }

          // Show empty state if no restaurants after initial load
          if (restaurants.isEmpty) {
            return CustomScrollView(
              slivers: [
                // Pinned Search Bar
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _SearchBarHeaderDelegate(
                    child: Container(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: _buildLiveSearchField(
                        controller: _restaurantsSearchController,
                        hint: 'Search restaurants...',
                      ),
                    ),
                  ),
                ),
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.restaurant_outlined,
                          size: 80,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'No Restaurants Available',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Check back later for new restaurants!',
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: Colors.grey.shade600,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          return CustomScrollView(
            slivers: [
              // Pinned Search Bar
              SliverPersistentHeader(
                pinned: true,
                delegate: _SearchBarHeaderDelegate(
                  child: Container(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _buildLiveSearchField(
                      controller: _restaurantsSearchController,
                      hint: 'Search restaurants...',
                    ),
                  ),
                ),
              ),
              // Results count
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.restaurant,
                        color: Theme.of(context).primaryColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _restaurantsSearchQuery.isEmpty
                            ? '${filteredRestaurants.length} ${filteredRestaurants.length == 1 ? 'Restaurant' : 'Restaurants'} Available'
                            : '${filteredRestaurants.length} ${filteredRestaurants.length == 1 ? 'Result' : 'Results'} Found',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      if (_restaurantsSearchQuery.isNotEmpty) ...[
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            _restaurantsSearchController.clear();
                          },
                          icon: const Icon(Icons.clear, size: 18),
                          label: const Text('Clear'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Results
              if (filteredRestaurants.isEmpty && _restaurantsSearchQuery.isNotEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No restaurants found',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Try adjusting your search',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.grey.shade600,
                              ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index < filteredRestaurants.length) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: RestaurantCard(restaurant: filteredRestaurants[index]),
                          );
                        } else if (hasMore && !isLoadingMore) {
                          // Load More button
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  restaurantsPaginationNotifier.loadMore();
                                },
                                icon: const Icon(Icons.expand_more),
                                label: const Text('Load More Restaurants'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                ),
                              ),
                            ),
                          );
                        } else if (isLoadingMore) {
                          return const Padding(
                            padding: EdgeInsets.all(16.0),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                      childCount: filteredRestaurants.length + (hasMore && !isLoadingMore ? 1 : 0) + (isLoadingMore ? 1 : 0),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLiveSearchField({
    required TextEditingController controller,
    required String hint,
  }) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        return TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 16,
            ),
            prefixIcon: Icon(
              Icons.search,
              color: Colors.grey.shade600,
              size: 24,
            ),
            suffixIcon: value.text.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear,
                      color: Colors.grey.shade600,
                      size: 20,
                    ),
                    onPressed: () {
                      controller.clear();
                    },
                  )
                : null,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).primaryColor,
                width: 2,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          style: const TextStyle(
            fontSize: 16,
          ),
        );
      },
    );
  }

  Widget _buildSavedTab() {
    return const SavedScreen();
  }

  Widget _buildProfileTab() {
    return const ProfileScreen();
  }

  Widget _buildPremiumFeaturedSection() {
    final premiumCouponsAsync = ref.watch(premiumCouponsProvider);

    return premiumCouponsAsync.when(
      data: (coupons) {
        if (coupons.isEmpty) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              // Section Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.star,
                            color: Theme.of(context).colorScheme.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Premium Deals',
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 22,
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Exclusive offers from featured restaurants',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Colors.grey.shade600,
                                      fontSize: 13,
                                    ),
                                maxLines: 2,
                                overflow: TextOverflow.visible,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // View All button
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AllPremiumDealsScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.arrow_forward, size: 18),
                      label: const Text(
                        'View All',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // Smooth Carousel with PageView
              SizedBox(
                height: 314, // Reduced from 380 to fix 66px overflow (380 - 66 = 314)
                child: PageView.builder(
                  controller: PageController(
                    viewportFraction: 0.80,
                    initialPage: 0,
                  ),
                  physics: const ClampingScrollPhysics(),
                  padEnds: false,
                  itemCount: coupons.length,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: CouponCard(coupon: coupons[index]),
                    );
                  },
                ),
              ),
              const SizedBox(height: 32), // Spacing before Recurring Deals section
            ],
          ),
        );
      },
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.star,
                    color: Theme.of(context).colorScheme.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'Premium Deals',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 22,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ...List.generate(3, (index) => const CouponCardSkeleton()),
          ],
        ),
      ),
      error: (error, stack) => const SizedBox.shrink(),
    );
  }

  Widget _buildRecurringCouponsSection() {
    final recurringCouponsAsync = ref.watch(recurringCouponsProvider);

    return recurringCouponsAsync.when(
      data: (displayItems) {
        // Always show section header, even if empty
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Section Header - matching All Deals style
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.repeat,
                            color: Theme.of(context).colorScheme.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Recurring Deals',
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 22,
                                    ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Deals that come back regularly',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Colors.grey.shade600,
                                      fontSize: 13,
                                    ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // View All button
                  TextButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const AllRecurringDealsScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text(
                      'View All',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (displayItems.isEmpty)
                Container(
                  height: 120,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.schedule_outlined, size: 32, color: Colors.grey.shade400),
                        const SizedBox(height: 8),
                        Text(
                          'No recurring deals available',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.grey.shade600,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Check back soon for recurring deals',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Colors.grey.shade500,
                              ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 380,
                  child: PageView.builder(
                    controller: PageController(
                      viewportFraction: 0.80,
                      initialPage: 0,
                    ),
                    physics: const ClampingScrollPhysics(),
                    padEnds: false,
                    itemCount: displayItems.length,
                    itemBuilder: (context, index) {
                      final displayItem = displayItems[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: CouponCard(displayItem: displayItem),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.repeat,
                    color: Theme.of(context).colorScheme.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'Recurring Deals',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 22,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ...List.generate(3, (index) => const CouponCardSkeleton()),
          ],
        ),
      ),
      error: (error, stack) {
        debugPrint('❌ Error loading recurring coupons: $error');
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.repeat,
                      color: Theme.of(context).colorScheme.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    'Recurring Deals',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 22,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              NetworkAwareErrorWidget(
                error: error,
                customTitle: 'Failed to load recurring deals',
                onRetry: () => ref.invalidate(recurringCouponsProvider),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFeaturedRestaurantsSection() {
    final featuredRestaurantsAsync = ref.watch(featuredRestaurantsProvider);

    return featuredRestaurantsAsync.when(
      data: (restaurants) {
        if (restaurants.isEmpty) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Reduced top spacing to minimize gap
              // Section Header - matching Premium/Recurring style
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.restaurant,
                          color: Theme.of(context).colorScheme.primary,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Featured Restaurants',
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 22,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Top-rated dining destinations',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.grey.shade600,
                                  fontSize: 13,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 200,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.zero,
                  itemCount: restaurants.length,
                  separatorBuilder: (context, index) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final restaurant = restaurants[index];
                    return SizedBox(
                      width: 160,
                      child: RestaurantCard(
                        restaurant: restaurant,
                      ),
                    );
                  },
                ),
              ),
              // Removed bottom spacing to reduce gap to Recurring Deals
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (error, stack) => const SizedBox.shrink(),
    );
  }
}

// Delegate class for pinned search bar header
class _SearchBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;

  _SearchBarHeaderDelegate({required this.child});

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return SizedBox.expand(
      child: child,
    );
  }

  @override
  double get maxExtent => 72; // Height of search bar + padding

  @override
  double get minExtent => 72; // Same as maxExtent for fixed height

  @override
  bool shouldRebuild(_SearchBarHeaderDelegate oldDelegate) {
    return oldDelegate.child != child;
  }
}
