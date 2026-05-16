import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../widgets/user/coupon_card.dart';
import '../../../../widgets/user/restaurant_card.dart';
import '../../../../widgets/shared/network_error_widget.dart';
import '../../../core/providers.dart';
import '../home/home_screen.dart';
import 'saved_providers.dart';
import '../../../utils/error_message_helper.dart';

class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _unsaveCoupon(String couponId) async {
    final repository = ref.read(savedRepositoryProvider);
    try {
      await repository.unsaveCoupon(couponId);

      if (mounted) {
        ref.invalidate(savedCouponsProvider);
        ref.invalidate(isCouponSavedProvider(couponId));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Coupon removed from saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'removing coupon from saved');
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage)));
      }
    }
  }

  Future<void> _unsaveRestaurant(String restaurantId) async {
    final repository = ref.read(savedRepositoryProvider);
    try {
      await repository.unsaveRestaurant(restaurantId);

      if (mounted) {
        ref.invalidate(savedRestaurantsProvider);
        ref.invalidate(isRestaurantSavedProvider(restaurantId));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Restaurant removed from saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'removing restaurant from saved');
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Colors.grey,
          indicatorColor: Theme.of(context).colorScheme.primary,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
          tabs: const [
            Tab(icon: Icon(Icons.local_offer, size: 20), text: 'Coupons'),
            Tab(icon: Icon(Icons.restaurant, size: 20), text: 'Restaurants'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildSavedCouponsTab(), _buildSavedRestaurantsTab()],
      ),
    );
  }

  Widget _buildSavedCouponsTab() {
    final savedCouponsAsync = ref.watch(savedCouponsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(savedCouponsProvider);
      },
      child: savedCouponsAsync.when(
        data: (coupons) {
          if (coupons.isEmpty) {
            return _buildEmptyState(
              icon: Icons.bookmark_border,
              title: 'No Saved Coupons',
              message:
                  'Tap the bookmark icon on any coupon to save it for later',
              isCoupons: true,
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: coupons.length,
            itemBuilder: (context, index) {
              final coupon = coupons[index];
              return Dismissible(
                key: Key(coupon.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  color: Colors.red,
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                onDismissed: (_) => _unsaveCoupon(coupon.id),
                child: CouponCard(coupon: coupon),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => NetworkAwareErrorWidget(
          error: error,
          customTitle: 'Error loading saved coupons',
          onRetry: () => ref.invalidate(savedCouponsProvider),
        ),
      ),
    );
  }

  Widget _buildSavedRestaurantsTab() {
    final savedRestaurantsAsync = ref.watch(savedRestaurantsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(savedRestaurantsProvider);
      },
      child: savedRestaurantsAsync.when(
        data: (restaurants) {
          if (restaurants.isEmpty) {
            return _buildEmptyState(
              icon: Icons.restaurant_outlined,
              title: 'No Saved Restaurants',
              message:
                  'Tap the bookmark icon on any restaurant to save it for later',
              isCoupons: false,
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: restaurants.length,
            itemBuilder: (context, index) {
              final restaurant = restaurants[index];
              return Dismissible(
                key: Key(restaurant.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  color: Colors.red,
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                onDismissed: (_) => _unsaveRestaurant(restaurant.id),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: RestaurantCard(restaurant: restaurant),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => NetworkAwareErrorWidget(
          error: error,
          customTitle: 'Error loading saved restaurants',
          onRetry: () => ref.invalidate(savedRestaurantsProvider),
        ),
      ),
    );
  }


  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String message,
    bool isCoupons = true,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Large animated icon
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 32),

            // Title
            Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 24,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),

            // Message
            Text(
              message,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Colors.grey.shade600,
                fontSize: 16,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 40),

            // Find Coupons/Restaurants Button
            // Navigate to HomeScreen with the appropriate tab (Coupons = 1, Restaurants = 2)
            if (isCoupons)
              FilledButton.icon(
                onPressed: () {
                  if (!mounted) return;
                  // Navigate to HomeScreen with Coupons tab (index 1)
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const HomeScreen(initialTab: 1),
                    ),
                  );
                },
                icon: const Icon(Icons.search, size: 22),
                label: const Text(
                  'Find Coupons',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              )
            else
              FilledButton.icon(
                onPressed: () {
                  if (!mounted) return;
                  // Navigate to HomeScreen with Restaurants tab (index 2)
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const HomeScreen(initialTab: 2),
                    ),
                  );
                },
                icon: const Icon(Icons.restaurant_menu, size: 22),
                label: const Text(
                  'Find Restaurants',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
