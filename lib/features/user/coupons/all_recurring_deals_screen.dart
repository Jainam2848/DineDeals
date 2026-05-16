import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../../widgets/user/coupon_card.dart';
import '../../../../widgets/shared/network_error_widget.dart';
import '../../../models/coupon_display_item.dart';

class AllRecurringDealsScreen extends ConsumerStatefulWidget {
  const AllRecurringDealsScreen({super.key});

  @override
  ConsumerState<AllRecurringDealsScreen> createState() => _AllRecurringDealsScreenState();
}

class _AllRecurringDealsScreenState extends ConsumerState<AllRecurringDealsScreen> {
  final List<CouponDisplayItem> _allDisplayItems = [];
  final List<CouponDisplayItem> _allDisplayItemsForSearch = []; // All items for search (fetched once)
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
      final newItems = await repository.fetchAllRecurringCouponsForHome(limit: _limit * 2);
      
      // Filter to get only new items (avoid duplicates)
      final existingIds = _allDisplayItems.map((item) {
        return item.activeCoupon?.id ?? item.recurringTemplate?.id ?? '';
      }).toSet();
      final uniqueNewItems = newItems.where((item) {
        final id = item.activeCoupon?.id ?? item.recurringTemplate?.id ?? '';
        return id.isNotEmpty && !existingIds.contains(id);
      }).toList();

      setState(() {
        _allDisplayItems.addAll(uniqueNewItems);
        _hasMore = uniqueNewItems.length >= _limit;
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
      _allDisplayItems.clear();
      _allDisplayItemsForSearch.clear();
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadAllForSearch() async {
    if (_isLoadingSearch || _allDisplayItemsForSearch.isNotEmpty) return;

    setState(() {
      _isLoadingSearch = true;
    });

    try {
      final repository = ref.read(couponRepositoryProvider);
      // Fetch a large batch for search (100 items)
      final allItems = await repository.fetchAllRecurringCouponsForHome(limit: 100);
      
      setState(() {
        _allDisplayItemsForSearch.clear();
        _allDisplayItemsForSearch.addAll(allItems);
        _isLoadingSearch = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingSearch = false;
      });
    }
  }

  List<CouponDisplayItem> get _filteredDisplayItems {
    if (_searchQuery.isEmpty) {
      return _allDisplayItems;
    }
    
    // Load all items for search if not already loaded
    if (_allDisplayItemsForSearch.isEmpty && !_isLoadingSearch) {
      _loadAllForSearch();
      return _allDisplayItems.where((item) {
        final titleMatch = item.title.toLowerCase().contains(_searchQuery);
        final descMatch = item.description.toLowerCase().contains(_searchQuery);
        final restaurantMatch = item.restaurantName?.toLowerCase().contains(_searchQuery) ?? false;
        final cuisineMatch = item.restaurantCuisineType?.toLowerCase().contains(_searchQuery) ?? false;
        return titleMatch || descMatch || restaurantMatch || cuisineMatch;
      }).toList();
    }

    // Use all items for search when available
    final searchList = _allDisplayItemsForSearch.isNotEmpty ? _allDisplayItemsForSearch : _allDisplayItems;
    return searchList.where((item) {
      final titleMatch = item.title.toLowerCase().contains(_searchQuery);
      final descMatch = item.description.toLowerCase().contains(_searchQuery);
      final restaurantMatch = item.restaurantName?.toLowerCase().contains(_searchQuery) ?? false;
      final cuisineMatch = item.restaurantCuisineType?.toLowerCase().contains(_searchQuery) ?? false;
      return titleMatch || descMatch || restaurantMatch || cuisineMatch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filteredItems = _filteredDisplayItems;
    final isSearching = _searchQuery.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('All Recurring Deals'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search recurring deals...',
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
        child: _error != null && _allDisplayItems.isEmpty
            ? NetworkAwareErrorWidget(
                error: _error!,
                customTitle: 'Failed to load recurring deals',
                onRetry: _refresh,
              )
            : filteredItems.isEmpty && (_isLoading || _isLoadingSearch)
                ? const Center(child: CircularProgressIndicator())
                : filteredItems.isEmpty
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
                              isSearching ? 'No results found' : 'No recurring deals available',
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
                        itemCount: filteredItems.length + (!isSearching && _hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index < filteredItems.length) {
                            final displayItem = filteredItems[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: CouponCard(displayItem: displayItem),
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

