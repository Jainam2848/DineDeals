import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/search_providers.dart';
import '../../../models/search_filters.dart';
import '../../../../widgets/user/filter_bottom_sheet.dart';
import '../../../../widgets/user/coupon_card.dart';
import '../../../../widgets/user/restaurant_card.dart';
import '../coupons/coupon_details_screen.dart';
import '../../../utils/error_message_helper.dart';

class AdvancedSearchScreen extends ConsumerStatefulWidget {
  final bool restaurantOnly;
  final bool couponOnly;
  final int? initialTabIndex; // 0 for Coupons, 1 for Restaurants
  
  const AdvancedSearchScreen({
    super.key,
    this.restaurantOnly = false,
    this.couponOnly = false,
    this.initialTabIndex,
  });

  @override
  ConsumerState<AdvancedSearchScreen> createState() =>
      _AdvancedSearchScreenState();
}

class _AdvancedSearchScreenState extends ConsumerState<AdvancedSearchScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    // Determine initial tab index:
    // 1. Use initialTabIndex if provided
    // 2. Otherwise use restaurantOnly/couponOnly logic
    // 3. Default to 0 (Coupons)
    final initialIndex = widget.initialTabIndex ?? 
        (widget.restaurantOnly ? 1 : (widget.couponOnly ? 0 : 0));
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: initialIndex,
    );
    _tabController.addListener(() {
      ref.read(activeSearchTabProvider.notifier).state = _tabController.index;
    });
    // Set initial tab state for single-mode or when initialTabIndex is provided
    if (widget.restaurantOnly || widget.couponOnly || widget.initialTabIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final tabIndex = widget.initialTabIndex ?? (widget.restaurantOnly ? 1 : 0);
        ref.read(activeSearchTabProvider.notifier).state = tabIndex;
        // Animate to the correct tab if needed
        if (_tabController.index != tabIndex) {
          _tabController.animateTo(tabIndex);
        }
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _showFilterSheet() async {
    final currentFilters = ref.read(searchFiltersProvider);
    final result = await showModalBottomSheet<SearchFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FilterBottomSheet(
        initialFilters: currentFilters,
      ),
    );

    if (result != null && mounted) {
      ref.read(searchFiltersProvider.notifier).state = result;
      _performSearch();
    }
  }

  void _performSearch() {
    final query = _searchController.text.trim();
    final filters = ref.read(searchFiltersProvider);
    
    // Update query in filters
    ref.read(searchFiltersProvider.notifier).state = filters.copyWith(
      searchQuery: query.isEmpty ? null : query,
    );
  }

  void _applyHistorySearch(String query) {
    _searchController.text = query;
    _performSearch();
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(searchFiltersProvider.notifier).state = SearchFilters();
    ref.read(searchQueryProvider.notifier).state = '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filters = ref.watch(searchFiltersProvider);
    final searchHistory = ref.watch(searchHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight((widget.restaurantOnly || widget.couponOnly) ? 80 : 120),
          child: Column(
            children: [
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: widget.restaurantOnly
                        ? 'Search restaurants...'
                        : widget.couponOnly
                            ? 'Search coupons...'
                            : 'Search coupons or restaurants...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_searchController.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: _clearSearch,
                          ),
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.tune),
                              onPressed: _showFilterSheet,
                            ),
                            if (filters.hasActiveFilters)
                              Positioned(
                                right: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                    minHeight: 16,
                                  ),
                                  child: Text(
                                    '${filters.activeFilterCount}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: theme.cardColor,
                  ),
                  focusNode: _searchFocusNode,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) {
                    _showSuggestions = false;
                    _performSearch();
                  },
                  onChanged: (value) {
                    setState(() {
                      _showSuggestions = value.isNotEmpty;
                      ref.read(searchQueryProvider.notifier).state = value;
                    });
                  },
                  onTap: () {
                    if (_searchController.text.isNotEmpty) {
                      setState(() => _showSuggestions = true);
                    }
                  },
                ),
              ),

              // Active filters
              if (filters.hasActiveFilters)
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ..._buildFilterChips(filters),
                    ],
                  ),
                ),

              // Tabs (hidden if single-mode)
              if (!widget.restaurantOnly && !widget.couponOnly)
                TabBar(
                  controller: _tabController,
                  tabs: const [
                    Tab(text: 'Coupons'),
                    Tab(text: 'Restaurants'),
                  ],
                ),
            ],
          ),
        ),
      ),
      body: GestureDetector(
        onTap: () {
          if (_showSuggestions) {
            setState(() => _showSuggestions = false);
            _searchFocusNode.unfocus();
          }
        },
        child: Stack(
          children: [
            // Main content
            widget.restaurantOnly
                ? _buildRestaurantsTab(filters, searchHistory)
                : widget.couponOnly
                    ? _buildCouponsTab(filters, searchHistory)
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          _buildCouponsTab(filters, searchHistory),
                          _buildRestaurantsTab(filters, searchHistory),
                        ],
                      ),
          // Search suggestions overlay
          if (_showSuggestions && _searchController.text.isNotEmpty)
            _buildSuggestionsOverlay(),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionsOverlay() {
    final query = _searchController.text.trim();
    // Create a stable key to avoid infinite loops
    final suggestionsKey = '$query|${widget.restaurantOnly}|${widget.couponOnly}';
    final suggestionsAsync = ref.watch(
      searchSuggestionsProvider(suggestionsKey),
    );

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: GestureDetector(
        onTap: () {}, // Prevent tap from propagating to parent
        child: Material(
          elevation: 8,
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 300),
            child: suggestionsAsync.when(
              data: (suggestions) {
                if (suggestions.isEmpty) {
                  return const SizedBox.shrink();
                }
                return ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: suggestions.length,
                  itemBuilder: (context, index) {
                    final suggestion = suggestions[index];
                    return ListTile(
                      leading: const Icon(Icons.search, size: 20),
                      title: Text(suggestion),
                      onTap: () {
                        _searchController.text = suggestion;
                        setState(() {
                          _showSuggestions = false;
                        });
                        _performSearch();
                        _searchFocusNode.unfocus();
                      },
                    );
                  },
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.all(16.0),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, __) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildFilterChips(SearchFilters filters) {
    final chips = <Widget>[];

    // Cuisines
    for (final cuisine in filters.cuisines) {
      chips.add(
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Chip(
            label: Text(cuisine, style: const TextStyle(fontSize: 12)),
            deleteIcon: const Icon(Icons.close, size: 16),
            onDeleted: () {
              final updatedCuisines = filters.cuisines.toList()..remove(cuisine);
              ref.read(searchFiltersProvider.notifier).state =
                  filters.copyWith(cuisines: updatedCuisines);
            },
          ),
        ),
      );
    }

    // Discount
    if (filters.minDiscount > 0 || filters.maxDiscount < 100) {
      chips.add(
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Chip(
            label: Text(
              '${filters.minDiscount.toInt()}-${filters.maxDiscount.toInt()}%',
              style: const TextStyle(fontSize: 12),
            ),
            deleteIcon: const Icon(Icons.close, size: 16),
            onDeleted: () {
              ref.read(searchFiltersProvider.notifier).state = filters.copyWith(
                minDiscount: 0,
                maxDiscount: 100,
              );
            },
          ),
        ),
      );
    }


    // Rating filter removed (reviews feature removed)

    // Price levels
    for (final priceLevel in filters.priceLevels) {
      chips.add(
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Chip(
            label: Text(priceLevel.symbol, style: const TextStyle(fontSize: 12)),
            deleteIcon: const Icon(Icons.close, size: 16),
            onDeleted: () {
              final updatedLevels = filters.priceLevels.toList()
                ..remove(priceLevel);
              ref.read(searchFiltersProvider.notifier).state =
                  filters.copyWith(priceLevels: updatedLevels);
            },
          ),
        ),
      );
    }

    // Open Now
    if (filters.openNow) {
      chips.add(
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Chip(
            label: const Text('Open Now', style: TextStyle(fontSize: 12)),
            deleteIcon: const Icon(Icons.close, size: 16),
            onDeleted: () {
              ref.read(searchFiltersProvider.notifier).state =
                  filters.copyWith(openNow: false);
            },
          ),
        ),
      );
    }

    return chips;
  }

  Widget _buildCouponsTab(
    SearchFilters filters,
    AsyncValue<List> searchHistory,
  ) {
    // Show search history only if no query AND no active filters
    if ((filters.searchQuery == null || filters.searchQuery!.isEmpty) && !filters.hasActiveFilters) {
      return _buildSearchHistory(searchHistory);
    }

    final searchResults = ref.watch(searchCouponsResultsProvider(filters));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(searchCouponsResultsProvider(filters));
      },
      child: searchResults.when(
        data: (coupons) {
          if (coupons.isEmpty) {
            return _buildEmptyState('No coupons found', Icons.local_offer);
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: coupons.length,
            itemBuilder: (context, index) {
              final coupon = coupons[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: CouponCard(
                  coupon: coupon,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            CouponDetailsScreen(couponId: coupon.id),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) {
          final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(error, 'searching coupons');
          return _buildErrorState(errorMessage);
        },
      ),
    );
  }

  Widget _buildRestaurantsTab(
    SearchFilters filters,
    AsyncValue<List> searchHistory,
  ) {
    // Show search history only if no query AND no active filters
    if ((filters.searchQuery == null || filters.searchQuery!.isEmpty) && !filters.hasActiveFilters) {
      return _buildSearchHistory(searchHistory);
    }

    final searchResults = ref.watch(searchRestaurantsResultsProvider(filters));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(searchRestaurantsResultsProvider(filters));
      },
      child: searchResults.when(
        data: (restaurants) {
          if (restaurants.isEmpty) {
            return _buildEmptyState('No restaurants found', Icons.restaurant);
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: restaurants.length,
            itemBuilder: (context, index) {
              final restaurant = restaurants[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: RestaurantCard(restaurant: restaurant),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) {
          final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(error, 'searching restaurants');
          return _buildErrorState(errorMessage);
        },
      ),
    );
  }

  Widget _buildSearchHistory(AsyncValue<List> searchHistory) {
    return searchHistory.when(
      data: (history) {
        if (history.isEmpty) {
          return _buildEmptyState(
            'Start searching',
            Icons.search,
            subtitle: 'Search for coupons and restaurants',
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final item = history[index];
            final timeAgo = _formatTimeAgo(item.searchedAt);
            return ListTile(
              leading: const Icon(Icons.history),
              title: Text(item.query),
              subtitle: Text(
                '${item.resultCount} results • $timeAgo',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  ref
                      .read(searchHistoryServiceProvider)
                      .deleteHistoryItem(item);
                  ref.invalidate(searchHistoryProvider);
                },
              ),
              onTap: () => _applyHistorySearch(item.query),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  String _formatTimeAgo(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'just now';
    }
  }

  Widget _buildEmptyState(
    String message,
    IconData icon, {
    String? subtitle,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 80, color: Colors.grey),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 80, color: Colors.red),
          const SizedBox(height: 16),
          const Text(
            'Something went wrong',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error,
            style: const TextStyle(color: Colors.grey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

