import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../../widgets/user/coupon_card.dart';
import '../../../../widgets/shared/network_error_widget.dart';
import '../../../models/coupon.dart';

class AllPremiumDealsScreen extends ConsumerStatefulWidget {
  const AllPremiumDealsScreen({super.key});

  @override
  ConsumerState<AllPremiumDealsScreen> createState() => _AllPremiumDealsScreenState();
}

class _AllPremiumDealsScreenState extends ConsumerState<AllPremiumDealsScreen> {
  final List<Coupon> _allCoupons = [];
  final List<Coupon> _allCouponsForSearch = []; // All coupons for search (fetched once)
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isLoading = false;
  bool _isLoadingSearch = false;
  bool _hasMore = true;
  final int _limit = 10;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
    _loadMore();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMore() async {
    if (_isLoading || !_hasMore) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final repository = ref.read(couponRepositoryProvider);
      final newCoupons = await repository.fetchPremiumCoupons(limit: _limit * 2);
      
      // Filter to get only new coupons (avoid duplicates)
      final existingIds = _allCoupons.map((c) => c.id).toSet();
      final uniqueNewCoupons = newCoupons.where((c) => !existingIds.contains(c.id)).toList();

      setState(() {
        _allCoupons.addAll(uniqueNewCoupons);
        _hasMore = uniqueNewCoupons.length >= _limit;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e;
        _isLoading = false;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _allCoupons.clear();
      _allCouponsForSearch.clear();
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadAllForSearch() async {
    if (_isLoadingSearch || _allCouponsForSearch.isNotEmpty) return;

    setState(() {
      _isLoadingSearch = true;
    });

    try {
      final repository = ref.read(couponRepositoryProvider);
      // Fetch a large batch for search (100 items)
      final allCoupons = await repository.fetchPremiumCoupons(limit: 100);
      
      setState(() {
        _allCouponsForSearch.clear();
        _allCouponsForSearch.addAll(allCoupons);
        _isLoadingSearch = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingSearch = false;
      });
    }
  }

  List<Coupon> get _filteredCoupons {
    if (_searchQuery.isEmpty) {
      return _allCoupons;
    }
    
    // Load all coupons for search if not already loaded
    if (_allCouponsForSearch.isEmpty && !_isLoadingSearch) {
      _loadAllForSearch();
      return _allCoupons.where((coupon) {
        final titleMatch = coupon.title.toLowerCase().contains(_searchQuery);
        final descMatch = coupon.description.toLowerCase().contains(_searchQuery);
        final restaurantMatch = coupon.restaurantName?.toLowerCase().contains(_searchQuery) ?? false;
        final cuisineMatch = coupon.restaurantCuisineType?.toLowerCase().contains(_searchQuery) ?? false;
        return titleMatch || descMatch || restaurantMatch || cuisineMatch;
      }).toList();
    }

    // Use all coupons for search when available
    final searchList = _allCouponsForSearch.isNotEmpty ? _allCouponsForSearch : _allCoupons;
    return searchList.where((coupon) {
      final titleMatch = coupon.title.toLowerCase().contains(_searchQuery);
      final descMatch = coupon.description.toLowerCase().contains(_searchQuery);
      final restaurantMatch = coupon.restaurantName?.toLowerCase().contains(_searchQuery) ?? false;
      final cuisineMatch = coupon.restaurantCuisineType?.toLowerCase().contains(_searchQuery) ?? false;
      return titleMatch || descMatch || restaurantMatch || cuisineMatch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filteredCoupons = _filteredCoupons;
    final isSearching = _searchQuery.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('All Premium Deals'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search premium deals...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => _searchController.clear(),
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
              ),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: _error != null && _allCoupons.isEmpty
            ? NetworkAwareErrorWidget(
                error: _error!,
                customTitle: 'Failed to load premium deals',
                onRetry: _refresh,
              )
            : filteredCoupons.isEmpty && (_isLoading || _isLoadingSearch)
                ? const Center(child: CircularProgressIndicator())
                : filteredCoupons.isEmpty
                    ? Center(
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
                              isSearching ? 'No results found' : 'No premium deals available',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: Colors.grey,
                                  ),
                            ),
                            if (isSearching) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Try adjusting your search',
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: Colors.grey.shade600,
                                    ),
                              ),
                            ],
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filteredCoupons.length + (!isSearching && _hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index < filteredCoupons.length) {
                            final coupon = filteredCoupons[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: CouponCard(coupon: coupon),
                            );
                          } else {
                            // Load More button (only show when not searching)
                            if (_isLoading) {
                              return const Padding(
                                padding: EdgeInsets.all(16.0),
                                child: Center(child: CircularProgressIndicator()),
                              );
                            }
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: ElevatedButton.icon(
                                  onPressed: _loadMore,
                                  icon: const Icon(Icons.expand_more),
                                  label: const Text('Load More Deals'),
                                  style: ElevatedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      ),
      ),
    );
  }
}

