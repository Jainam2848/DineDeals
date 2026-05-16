import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../../models/coupon.dart';
import 'create_coupon_screen.dart';
import 'edit_coupon_screen.dart';
import 'recurring_coupons_tab.dart';
import '../../../utils/error_message_helper.dart';
import '../../../utils/subscription_navigation_helper.dart';

class CouponsManagementTab extends ConsumerStatefulWidget {
  const CouponsManagementTab({super.key});

  @override
  ConsumerState<CouponsManagementTab> createState() => _CouponsManagementTabState();
}

class _CouponsManagementTabState extends ConsumerState<CouponsManagementTab> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedFilter = 'All Coupons';
  String _selectedSort = 'Newest First';
  bool _isPremium = false;
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      setState(() {}); // Rebuild when tab changes to update FAB
    });
    _checkPremiumStatus();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _checkPremiumStatus() async {
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        final subscriptionRepo = ref.read(subscriptionRepositoryProvider);
        final subscription = await subscriptionRepo.getActiveSubscription(restaurant.id);
        if (mounted) {
          setState(() {
            _isPremium = subscription?.planType == 'premium';
          });
        }
      }
    } catch (e) {
      // Silently fail
    }
  }

  @override
  Widget build(BuildContext context) {
    final restaurantCouponsAsync = ref.watch(currentRestaurantCouponsProvider);
    final subscriptionStatusAsync = ref.watch(subscriptionStatusStreamProvider);
    final canPerformActions = subscriptionStatusAsync.when(
      data: (status) => status?['can_perform_actions'] ?? false,
      loading: () => false,
      error: (e, s) => false,
    );

    return Scaffold(
      appBar: TabBar(
        controller: _tabController,
        tabs: [
          const Tab(
            icon: Icon(Icons.local_offer),
            text: 'Regular',
          ),
          Tab(
            icon: Icon(_isPremium ? Icons.star : Icons.repeat),
            text: _isPremium ? 'Recurring (Premium)' : 'Recurring',
          ),
        ],
        labelColor: Theme.of(context).primaryColor,
        unselectedLabelColor: Colors.grey,
        indicatorColor: Theme.of(context).primaryColor,
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Regular Coupons Tab
          restaurantCouponsAsync.when(
        data: (coupons) {
          if (coupons.isEmpty) {
            return _buildEmptyState(context, canPerformActions);
          }

          final filteredCoupons = _filterAndSortCoupons(coupons);

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(currentRestaurantCouponsProvider);
            },
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildFilterBar(context),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final coupon = filteredCoupons[index];
                        return _CouponManagementCard(
                          coupon: coupon,
                          onEdit: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => EditCouponScreen(couponId: coupon.id),
                              ),
                            );
                          },
                          onDelete: () => _deleteCoupon(context, coupon),
                        );
                      },
                      childCount: filteredCoupons.length,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error loading coupons: $error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  ref.invalidate(currentRestaurantCouponsProvider);
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
          ),
          // Recurring Coupons Tab
          const RecurringCouponsTab(),
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? (canPerformActions
              ? FloatingActionButton.extended(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const CreateCouponScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add),
                  label: const Text(
                    'Create Coupon',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  elevation: 4,
                )
              : FloatingActionButton.extended(
                  onPressed: () {
                    _showSubscriptionRequiredDialog(context, ref);
                  },
                  icon: const Icon(Icons.lock),
                  label: const Text(
                    'Subscribe to Create',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  backgroundColor: Colors.orange,
                  elevation: 4,
                ))
          : null, // RecurringCouponsTab has its own FAB
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Widget _buildEmptyState(BuildContext context, bool canPerformActions) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.local_offer_outlined,
              size: 80,
              color: Colors.grey.shade400,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No Coupons Yet',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create your first coupon to start\nattracting customers',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: _buildFilterChip(
              label: _selectedFilter,
              icon: Icons.filter_list,
              onTap: () => _showFilterMenu(context),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildFilterChip(
              label: _selectedSort,
              icon: Icons.sort,
              onTap: () => _showSortMenu(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: Colors.grey.shade700),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down, size: 20, color: Colors.grey.shade700),
          ],
        ),
      ),
    );
  }

  void _showFilterMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Filter Coupons',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ...['All Coupons', 'Active Only', 'Inactive Only', 'Expired Only'].map(
              (filter) => ListTile(
                title: Text(filter),
                trailing: _selectedFilter == filter ? const Icon(Icons.check) : null,
                onTap: () {
                  setState(() => _selectedFilter = filter);
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSortMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Sort Coupons',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ...['Newest First', 'Oldest First', 'Most Used', 'Expiring Soon'].map(
              (sort) => ListTile(
                title: Text(sort),
                trailing: _selectedSort == sort ? const Icon(Icons.check) : null,
                onTap: () {
                  setState(() => _selectedSort = sort);
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Coupon> _filterAndSortCoupons(List<Coupon> coupons) {
    final now = DateTime.now();
    var filtered = coupons.where((coupon) {
      final isExpired = coupon.endAt.isBefore(now);
      switch (_selectedFilter) {
        case 'Active Only':
          return coupon.isActive && !isExpired;
        case 'Inactive Only':
          return !coupon.isActive && !isExpired;
        case 'Expired Only':
          return isExpired;
        default:
          return true;
      }
    }).toList();

    switch (_selectedSort) {
      case 'Oldest First':
        filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case 'Most Used':
        filtered.sort((a, b) => (b.usedCount ?? 0).compareTo(a.usedCount ?? 0));
        break;
      case 'Expiring Soon':
        filtered.sort((a, b) => a.endAt.compareTo(b.endAt));
        break;
      default: // Newest First
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    return filtered;
  }

  Future<void> _deleteCoupon(BuildContext context, Coupon coupon) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Coupon'),
        content: Text('Are you sure you want to delete "${coupon.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && context.mounted) {
      try {
        final repository = ref.read(couponRepositoryProvider);
        await repository.deleteCoupon(coupon.id);
        ref.invalidate(currentRestaurantCouponsProvider);
        ref.invalidate(restaurantDashboardStatsProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Coupon deleted successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'deleting coupon');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showSubscriptionRequiredDialog(BuildContext context, WidgetRef ref) {
    SubscriptionNavigationHelper.showSubscriptionRequiredDialog(
      context,
      ref,
      message: 'You need an active subscription to create coupons. Please subscribe to a plan to start creating and managing coupons.',
    );
  }
}

class _CouponManagementCard extends StatelessWidget {
  final Coupon coupon;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CouponManagementCard({
    required this.coupon,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isExpired = coupon.endAt.isBefore(DateTime.now());
    final daysLeft = coupon.endAt.difference(DateTime.now()).inDays;
    final isActive = coupon.isActive && !isExpired;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.grey.shade200,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Discount Badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isExpired
                                  ? Colors.grey
                                  : const Color(0xFFFF6B35),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.local_offer,
                                  color: Colors.white,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _getDiscountText(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          
                          // Title
                          Text(
                            coupon.title,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isExpired ? Colors.grey.shade600 : Colors.black87,
                              decoration: isExpired ? TextDecoration.lineThrough : null,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          
                          // Description
                          Text(
                            coupon.description,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                              height: 1.3,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _buildStatusBadge(context, isActive, isExpired),
                  ],
                ),
                
                const SizedBox(height: 16),
                
                // Stats Row
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoChip(
                        context: context,
                        icon: Icons.calendar_today,
                        label: 'Expires',
                        value: _formatDate(coupon.endAt),
                        color: daysLeft <= 3 ? Colors.red : Colors.blue,
                        isExpired: isExpired,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildInfoChip(
                        context: context,
                        icon: Icons.confirmation_number,
                        label: 'Used',
                        value: '${coupon.usedCount ?? 0}/${coupon.totalLimit ?? '∞'}',
                        color: Colors.green,
                        isExpired: isExpired,
                      ),
                    ),
                  ],
                ),
                
                // Days remaining badge
                if (!isExpired && daysLeft <= 7) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: daysLeft <= 3
                          ? const Color(0xFFFFF3E0)
                          : const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.access_time,
                          size: 14,
                          color: const Color(0xFFFF6B35),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$daysLeft days remaining',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFFF6B35),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                
                const SizedBox(height: 16),
                
                // Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          foregroundColor: const Color(0xFFFF6B35),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: IconButton(
                        onPressed: onDelete,
                        icon: const Icon(Icons.delete_outline),
                        color: Colors.red,
                        padding: const EdgeInsets.all(12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          
          // Expired Stamp
          if (isExpired)
            Positioned(
              top: 16,
              right: 16,
              child: Transform.rotate(
                angle: -0.2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade700, width: 2),
                  ),
                  child: const Text(
                    'EXPIRED',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(BuildContext context, bool isActive, bool isExpired) {
    Color color;
    String text;
    IconData icon;

    if (isExpired) {
      color = Colors.red;
      text = 'Expired';
      icon = Icons.cancel;
    } else if (isActive) {
      color = Colors.green;
      text = 'Active';
      icon = Icons.check_circle;
    } else {
      color = Colors.orange;
      text = 'Inactive';
      icon = Icons.pause_circle;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required bool isExpired,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isExpired ? Colors.grey.shade50 : color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 14,
                color: isExpired ? Colors.grey.shade600 : color,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: isExpired ? Colors.grey.shade600 : color,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: isExpired ? Colors.grey.shade700 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  String _getDiscountText() {
    // Use the coupon's discountText getter for consistency
    return coupon.discountText.isEmpty ? 'N/A' : coupon.discountText;
  }

  String _formatDate(DateTime date) {
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}