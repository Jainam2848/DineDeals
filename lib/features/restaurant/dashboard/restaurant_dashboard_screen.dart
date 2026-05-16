import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/shared/supabase_service.dart';
import '../../../core/providers.dart';
import 'dashboard_home_tab.dart';
import 'coupons_management_tab.dart';
import 'restaurant_info_tab.dart';

class RestaurantDashboardScreen extends ConsumerWidget {
  const RestaurantDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(restaurantDashboardTabProvider);
    final restaurantAsync = ref.watch(restaurantByOwnerProvider);
    final subscriptionStatusAsync = ref.watch(subscriptionStatusStreamProvider);

    // Check if restaurant has subscription
    return restaurantAsync.when(
      data: (restaurant) {
        if (restaurant == null) {
          // No restaurant created yet, show normal dashboard
          // But require subscription before creating restaurant
          return subscriptionStatusAsync.when(
            data: (status) {
              // Even without restaurant, check if user should see subscription screen
              // For now, allow restaurant creation but will require subscription for features
              return _buildDashboard(context, ref, currentIndex);
            },
            loading: () => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => _buildDashboard(context, ref, currentIndex),
          );
        }

        // Check subscription status using provider
        return subscriptionStatusAsync.when(
          data: (status) {
            if (status == null) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            // Always show dashboard, but features will be disabled if no subscription
            // Only show subscription screen when explicitly navigated to it
            // This allows users to see their dashboard and navigate around
            return _buildDashboard(context, ref, currentIndex);
          },
          loading: () => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          error: (error, stack) {
            debugPrint('Subscription check error: $error');
            // On error, still show dashboard but with warning
            return _buildDashboard(context, ref, currentIndex);
          },
        );
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Scaffold(
        body: Center(child: Text('Error: $error')),
      ),
    );
  }

  Widget _buildDashboard(BuildContext context, WidgetRef ref, int currentIndex) {
    final List<Widget> tabs = [
      const DashboardHomeTab(),
      const CouponsManagementTab(),
      const RestaurantInfoTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Restaurant Dashboard'),
        actions: [
          // Remove the search button - restaurant owners don't need to search for other restaurants
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await SupabaseService.signOut();
              // Navigation will be handled by AuthChecker
            },
            tooltip: 'Logout',
          ),
        ],
      ),
      body: tabs[currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (index) {
          ref
              .read(restaurantDashboardTabProvider.notifier)
              .navigateToTab(index);
        },
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.local_offer_outlined),
            activeIcon: Icon(Icons.local_offer),
            label: 'Coupons',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.restaurant_outlined),
            activeIcon: Icon(Icons.restaurant),
            label: 'Restaurant',
          ),
        ],
      ),
    );
  }
}
