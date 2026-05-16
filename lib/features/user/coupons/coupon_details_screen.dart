import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:confetti/confetti.dart';
import '../../../models/coupon.dart';
import '../../../models/restaurant.dart';
import '../../../models/recurring_coupon.dart';
import '../../../models/coupon_display_item.dart';
import '../../../services/user/coupon_repository.dart';
import '../../../services/user/restaurant_repository.dart';
import '../../../services/restaurant/analytics_service.dart';
import '../../../services/shared/supabase_service.dart';
import '../saved/saved_providers.dart';
import '../../../core/providers.dart';
import '../../../utils/error_message_helper.dart';

// Provider for fetching coupon details
final couponDetailsProvider = FutureProvider.family<Coupon, String>((ref, couponId) async {
  final repository = CouponRepository();
  return await repository.fetchCouponById(couponId);
});

// New provider to expose a CouponDisplayItem passed via navigation
final displayItemProvider = Provider<CouponDisplayItem?>((ref) => null);

// Provider for fetching restaurant details
final restaurantDetailsProvider = FutureProvider.family<Restaurant, String>((ref, restaurantId) async {
  final repository = RestaurantRepository();
  return await repository.fetchRestaurantById(restaurantId);
});

// Provider for fetching recurring coupon template
final recurringCouponTemplateProvider = FutureProvider.family<RecurringCoupon?, String>((ref, recurringCouponId) async {
  final repository = CouponRepository();
  return await repository.fetchRecurringCouponById(recurringCouponId);
});

class CouponDetailsScreen extends ConsumerStatefulWidget {
  final String? couponId;
  final CouponDisplayItem? displayItem;

  const CouponDetailsScreen({
    super.key,
    this.couponId,
    this.displayItem,
  }) : assert(couponId != null || displayItem != null, 'Either couponId or displayItem must be provided');

  // Factory constructor for display item (recurring templates)
  factory CouponDetailsScreen.fromDisplayItem({required CouponDisplayItem displayItem}) {
    return CouponDetailsScreen(displayItem: displayItem);
  }

  @override
  ConsumerState<CouponDetailsScreen> createState() => _CouponDetailsScreenState();
}

class _CouponDetailsScreenState extends ConsumerState<CouponDetailsScreen> {
  bool _isRedeeming = false;
  Timer? _daysRemainingTimer;
  late ConfettiController _confettiController;
  bool _hasTrackedView = false; // Prevent duplicate view tracking
  AsyncValue<String>? _couponIdAsync; // Cache the async value for resolved coupon ID

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
    // Update days remaining every minute
    _daysRemainingTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) {
        setState(() {}); // Trigger rebuild to recalculate days
      }
    });
    
    // Resolve coupon ID once in initState
    _resolveCouponId();
  }
  
  Future<void> _resolveCouponId() async {
    if (widget.couponId != null) {
      // Direct coupon ID provided
      setState(() {
        _couponIdAsync = AsyncValue.data(widget.couponId!);
      });
    } else if (widget.displayItem != null) {
      // Need to resolve from displayItem
      setState(() {
        _couponIdAsync = const AsyncValue.loading();
      });
      
      try {
        final couponId = await _getOrCreateCouponId();
        if (mounted) {
          setState(() {
            _couponIdAsync = AsyncValue.data(couponId);
          });
        }
      } catch (e, stackTrace) {
        if (mounted) {
          setState(() {
            _couponIdAsync = AsyncValue.error(e, stackTrace);
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _confettiController.dispose();
    _daysRemainingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = SupabaseService.client.auth.currentUser?.id;
    
    // Use cached coupon ID or show loading/error
    final couponIdAsync = _couponIdAsync ?? const AsyncValue.loading();
    
    return couponIdAsync.when(
      data: (couponId) => _buildWithCouponId(context, couponId, currentUserId),
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              const Text('Failed to load coupon'),
              const SizedBox(height: 8),
              Text(
                ErrorMessageHelper.getUserFriendlyMessage(error, 'loading coupon'),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (!mounted) return;
                  Navigator.pop(context);
                },
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  Widget _buildWithCouponId(BuildContext context, String couponId, String? currentUserId) {
    final couponAsync = ref.watch(couponDetailsProvider(couponId));
    
    final hasRedeemedAsync = ref.watch(hasRedeemedProvider((couponId: couponId, userId: currentUserId)));

    // Track view when coupon is loaded (only once per screen instance)
    if (!_hasTrackedView) {
      couponAsync.whenData((coupon) {
        _trackCouponView(coupon);
        _hasTrackedView = true; // Mark as tracked to prevent duplicates
      });
    }

    return Scaffold(
      body: couponAsync.when(
        data: (coupon) => _buildContent(context, coupon, hasRedeemedAsync),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              const Text('Failed to load coupon'),
              const SizedBox(height: 8),
              Text(
                ErrorMessageHelper.getUserFriendlyMessage(error, 'loading coupon'),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (!mounted) return;
                  Navigator.pop(context);
                },
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: couponAsync.when(
        data: (coupon) => _buildRedeemButton(
          context,
          coupon,
          hasRedeemedAsync.value ?? false,
        ),
        loading: () => null,
        error: (_, __) => null,
      ),
    );
  }

  Widget _buildContent(BuildContext context, Coupon coupon, AsyncValue<bool> hasRedeemedAsync) {
    final restaurantAsync = ref.watch(restaurantDetailsProvider(coupon.restaurantId));
    final hasRedeemed = hasRedeemedAsync.value ?? false;
    final isSavedAsync = ref.watch(isCouponSavedProvider(coupon.id));
    final isSaved = isSavedAsync.value ?? false;

    return CustomScrollView(
      slivers: [
        // App Bar with Image
        SliverAppBar(
          expandedHeight: 300,
          pinned: true,
          flexibleSpace: FlexibleSpaceBar(
            background: coupon.imagePath != null
                ? CachedNetworkImage(
                    imageUrl: coupon.imagePath!,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      color: Colors.grey.shade200,
                      child: const Center(child: CircularProgressIndicator()),
                    ),
                    errorWidget: (context, url, error) => Container(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                      child: Icon(
                        Icons.local_offer,
                        size: 100,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  )
                : Container(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    child: Icon(
                      Icons.local_offer,
                      size: 100,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: () => _shareCoupon(coupon),
            ),
            IconButton(
              icon: Icon(
                isSaved ? Icons.bookmark : Icons.bookmark_border,
                color: isSaved ? Colors.amber : null,
              ),
              onPressed: () => _toggleSave(coupon, isSaved),
            ),
          ],
        ),

        // Content
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Discount Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondary,
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Text(
                    coupon.discountText,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                const SizedBox(height: 16),

                // Title
                Text(
                  coupon.title,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 16),

                // Status Row
                Row(
                  children: [
                    _buildStatusChip(
                      context,
                      coupon.isExpired ? 'Expired' : 'Active',
                      coupon.isExpired ? Colors.red : Colors.green,
                    ),
                    const SizedBox(width: 8),
                    if (hasRedeemed)
                      _buildStatusChip(
                        context,
                        'Redeemed',
                        Colors.amber,
                      ),
                  ],
                ),
                const SizedBox(height: 24),

                // Coupons Left Display
                if (coupon.totalLimit != null)
                  _buildSection(
                    context,
                    'Availability',
                    Icons.inventory_2,
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _getCouponsLeftColor(coupon).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.local_offer,
                              color: _getCouponsLeftColor(coupon),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Coupons Left',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_getCouponsLeft(coupon)} of ${coupon.totalLimit} available',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 24),

                // Restaurant Info Section
                restaurantAsync.when(
                  data: (restaurant) => _buildRestaurantSection(context, restaurant),
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (error, stack) => const SizedBox.shrink(),
                ),

                const Divider(height: 32),

                // Description Section
                _buildSection(
                  context,
                  'About This Offer',
                  Icons.description,
                  Text(
                    coupon.description,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                const SizedBox(height: 24),

                // Validity Section - Simple date display
                _buildSection(
                  context,
                  'Valid Period',
                  Icons.calendar_today,
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.play_circle_outline, color: Colors.green, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Start Date',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatDate(coupon.startAt),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Divider(height: 1, color: Colors.grey.shade300),
                        ),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.stop_circle_outlined, color: Colors.red, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'End Date',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatDate(coupon.endAt),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Divider(height: 1, color: Colors.grey.shade300),
                        ),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: coupon.isExpired
                                    ? Colors.grey.withValues(alpha: 0.1)
                                    : Colors.orange.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.timelapse,
                                color: coupon.isExpired ? Colors.grey : Colors.orange,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Days Remaining',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    coupon.isExpired
                                        ? 'Expired'
                                        : '${coupon.endAt.difference(DateTime.now()).inDays} days',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: coupon.isExpired ? Colors.grey : Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Terms & Conditions
                _buildSection(
                  context,
                  'Terms & Conditions',
                  Icons.rule,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTermItem('Valid for dine-in and takeout only'),
                      _buildTermItem('Cannot be combined with other offers'),
                      _buildTermItem('One coupon per customer per visit'),
                      _buildTermItem('Show this coupon to staff before ordering'),
                      _buildTermItem('Management reserves the right to refuse service'),
                    ],
                  ),
                ),

                const Divider(height: 32),

                // Redemption Code Section (show before redemption)
                // if (!hasRedeemed && coupon.couponCode != null)
                //   _buildSection(
                //     context,
                //     'Redemption Code',
                //     Icons.confirmation_number,
                //     Column(
                //       children: [
                //         Container(
                //           padding: const EdgeInsets.all(20),
                //           decoration: BoxDecoration(
                //             color: Colors.grey.shade100,
                //             borderRadius: BorderRadius.circular(12),
                //             border: Border.all(color: Colors.grey.shade300),
                //           ),
                //           child: Column(
                //             children: [
                //               Text(
                //                 coupon.couponCode!,
                //                 style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                //                       fontWeight: FontWeight.bold,
                //                       letterSpacing: 2,
                //                       color: Theme.of(context).colorScheme.primary,
                //                     ),
                //               ),
                //               const SizedBox(height: 8),
                //               Text(
                //                 'Show this code when redeeming',
                //                 style: TextStyle(
                //                   color: Colors.grey.shade600,
                //                   fontSize: 12,
                //                 ),
                //               ),
                //             ],
                //           ),
                //         ),
                //       ],
                //     ),
                //   ),

                const SizedBox(height: 80), // Space for bottom button
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRestaurantSection(BuildContext context, Restaurant restaurant) {
    return InkWell(
      onTap: () {
        if (!mounted) return;
        Navigator.pushNamed(
          context,
          '/restaurant-details',
          arguments: restaurant.id,
        );
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            // Restaurant Image
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: restaurant.imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: restaurant.imageUrl!,
                      width: 60,
                      height: 60,
                      fit: BoxFit.cover,
                      errorWidget: (context, url, error) => Container(
                        width: 60,
                        height: 60,
                        color: Colors.grey.shade300,
                        child: const Icon(Icons.restaurant),
                      ),
                    )
                  : Container(
                      width: 60,
                      height: 60,
                      color: Colors.grey.shade300,
                      child: const Icon(Icons.restaurant),
                    ),
            ),
            const SizedBox(width: 16),
            // Restaurant Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          restaurant.name,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      if (restaurant.verified)
                        Icon(
                          Icons.verified,
                          color: Theme.of(context).colorScheme.primary,
                          size: 20,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (restaurant.cuisineTypes != null && restaurant.cuisineTypes!.isNotEmpty)
                    Text(
                      restaurant.cuisineTypes!.join(' • '),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.grey.shade600,
                          ),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 16, color: Colors.grey),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          restaurant.address,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(BuildContext context, String title, IconData icon, Widget content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        content,
      ],
    );
  }

  Widget _buildStatusChip(BuildContext context, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }

  // ignore: unused_element
  Widget _buildInfoRow(BuildContext context, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.grey.shade600,
              ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }

  Widget _buildTermItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(fontSize: 16)),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  // Bottom Action Button
  Widget _buildRedeemButton(BuildContext context, Coupon coupon, bool hasRedeemed) {
    final isAtLimit = coupon.isAtUsageLimit;
    
    // Check time window for recurring coupons
    bool isOutsideTimeWindow = false;
    String? timeWindowMessage;
    
    if (coupon.isRecurring && coupon.recurringCouponId != null) {
      final recurringTemplateAsync = ref.watch(
        recurringCouponTemplateProvider(coupon.recurringCouponId!),
      );
      
      final template = recurringTemplateAsync.valueOrNull;
      if (template != null) {
        isOutsideTimeWindow = !template.isWithinTimeWindow();
        
        if (isOutsideTimeWindow && template.startTime != null && template.endTime != null) {
          timeWindowMessage = 'Available ${_formatTimeWindow(template.startTime!, template.endTime!)}';
        }
      }
    }
    
    // For recurring coupons with time windows, if we're within the window,
    // allow redemption even if isValid is false (as long as not expired/at limit)
    // This handles cases where endAt might be set incorrectly but we're still in the valid time window
    final isValidForRecurring = coupon.isRecurring && !isOutsideTimeWindow
        ? !coupon.isExpired && !isAtLimit && coupon.isActive
        : coupon.isValid;
    
    final isDisabled = hasRedeemed || 
                      coupon.isExpired || 
                      !isValidForRecurring || 
                      isAtLimit || 
                      _isRedeeming ||
                      isOutsideTimeWindow;
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            onPressed: isDisabled
                ? null
                : () => _redeemCoupon(coupon),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isRedeeming
                ? const CircularProgressIndicator(color: Colors.white)
                : Text(
                    hasRedeemed
                        ? 'Already Redeemed'
                        : coupon.isExpired
                            ? 'Expired'
                            : isAtLimit
                                ? 'Limit Reached'
                                : isOutsideTimeWindow
                                    ? timeWindowMessage ?? 'Not Available Now'
                                    : !isValidForRecurring
                                        ? 'Not Available'
                                        : 'Redeem Coupon',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return DateFormat('MMM dd, yyyy').format(date);
  }

  // Check if current time is within the redemption time window for recurring coupons


  // Format time for display
  String _formatTimeWindow(String startTime, String endTime) {
    final startParts = startTime.split(':');
    final endParts = endTime.split(':');
    if (startParts.length < 2 || endParts.length < 2) return '';
    
    final startHour = int.parse(startParts[0]);
    final startMin = int.parse(startParts[1]);
    final endHour = int.parse(endParts[0]);
    final endMin = int.parse(endParts[1]);
    
    String formatTime(int hour, int min) {
      final period = hour >= 12 ? 'PM' : 'AM';
      final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
      return '${displayHour}:${min.toString().padLeft(2, '0')} $period';
    }
    
    return '${formatTime(startHour, startMin)} - ${formatTime(endHour, endMin)}';
  }

  int _getCouponsLeft(Coupon coupon) {
    if (coupon.totalLimit == null) return 0;
    final used = coupon.usedCount ?? 0;
    final remaining = coupon.totalLimit! - used;
    return remaining > 0 ? remaining : 0;
  }

  Color _getCouponsLeftColor(Coupon coupon) {
    final remaining = _getCouponsLeft(coupon);
    if (coupon.totalLimit == null) return Colors.grey;
    
    final percentage = remaining / coupon.totalLimit!;
    if (percentage <= 0.1) return Colors.red; // Less than 10% left
    if (percentage <= 0.3) return Colors.orange; // Less than 30% left
    return Colors.green; // More than 30% left
  }

  // Add countdown timer widget
  // ignore: unused_element
  Widget _buildCountdownTimer(DateTime endDate) {
    final now = DateTime.now();
    final difference = endDate.difference(now);

    if (difference.isNegative) {
      return const Text(
        'EXPIRED',
        style: TextStyle(
          color: Colors.white,
          fontSize: 32,
          fontWeight: FontWeight.bold,
          letterSpacing: 2,
        ),
      );
    }

    final days = difference.inDays;
    final hours = difference.inHours % 24;
    final minutes = difference.inMinutes % 60;

    return Row(
      children: [
        _buildTimeUnit(days.toString().padLeft(2, '0'), 'days'),
        const SizedBox(width: 8),
        const Text(
          ':',
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(width: 8),
        _buildTimeUnit(hours.toString().padLeft(2, '0'), 'hrs'),
        const SizedBox(width: 8),
        const Text(
          ':',
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(width: 8),
        _buildTimeUnit(minutes.toString().padLeft(2, '0'), 'min'),
      ],
    );
  }

  Widget _buildTimeUnit(String value, String label) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.8),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // ignore: unused_element
  Widget _buildDateRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
    Color iconColor,
  ) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _redeemCoupon(Coupon coupon) async {
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        elevation: 8,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 340,
            maxHeight: MediaQuery.of(context).size.height * 0.90,
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ...existing dialog content...
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(24),
                        topRight: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.qr_code_scanner,
                            color: Colors.white,
                            size: 40,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Redeem Coupon?',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                        ),
                      ],
                    ),
                  ),

                  // Content
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Discount badge
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary, // Use app primary color
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Theme.of(context).colorScheme.primary.withOpacity(0.18),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Text(
                              coupon.discountText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Title
                        Center(
                          child: Text(
                            coupon.title,
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Warning box
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.amber.shade200,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: Colors.amber.shade700,
                                size: 24,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'This coupon can only be redeemed once.',
                                  style: TextStyle(
                                    color: Colors.amber.shade900,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Instructions
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.info_outline,
                                    color: Colors.blue.shade700,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'How to redeem:',
                                    style: TextStyle(
                                      color: Colors.blue.shade900,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _buildInstructionStep(
                                '1',
                                'Show the coupon code to restaurant staff',
                                Colors.blue,
                              ),
                              const SizedBox(height: 8),
                              _buildInstructionStep(
                                '2',
                                'Staff will verify and apply discount',
                                Colors.blue,
                              ),
                              const SizedBox(height: 8),
                              _buildInstructionStep(
                                '3',
                                'Enjoy your discount on your order',
                                Colors.blue,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Action buttons
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              side: BorderSide(
                                color: Colors.grey.shade300,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 2,
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.check_circle_outline, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'Confirm Redemption',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (confirmed != true) return;

    setState(() => _isRedeeming = true);

    try {
      final userId = SupabaseService.client.auth.currentUser?.id;
      if (userId == null) {
        throw Exception('User not logged in');
      }

      final repository = CouponRepository();
      await repository.redeemCoupon(
        couponId: coupon.id,
        userId: userId,
        method: 'code',
      );

      final finalCouponId = widget.couponId ?? await _getOrCreateCouponId();
      ref.invalidate(
        hasRedeemedProvider((couponId: finalCouponId, userId: userId)),
      );
      // Also invalidate coupon details to update used_count
      ref.invalidate(couponDetailsProvider(finalCouponId));
      // Invalidate restaurant dashboard stats so owner sees updated redemption count
      ref.invalidate(restaurantDashboardStatsProvider);

      if (!mounted) return;

      setState(() => _isRedeeming = false);

      await Future<void>.delayed(Duration.zero);

      if (!mounted) return;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => _buildRedemptionSuccessDialog(coupon),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isRedeeming = false);
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'redeeming coupon');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildInstructionStep(String number, String text, MaterialColor color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color.shade100,
            shape: BoxShape.circle,
            border: Border.all(
              color: color.shade300,
              width: 2,
            ),
          ),
          child: Center(
            child: Text(
              number,
              style: TextStyle(
                color: color.shade700,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              text,
              style: TextStyle(
                color: color.shade900,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRedemptionSuccessDialog(Coupon coupon) {
    // Start confetti animation
    _confettiController.play();

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        // Confetti widget
        Positioned(
          top: 0,
          child: ConfettiWidget(
            confettiController: _confettiController,
            blastDirection: 3.14 / 2, // downward
            blastDirectionality: BlastDirectionality.explosive,
            emissionFrequency: 0.05,
            numberOfParticles: 20,
            gravity: 0.3,
            colors: const [
              Colors.green,
              Colors.blue,
              Colors.pink,
              Colors.orange,
              Colors.purple,
              Colors.yellow,
            ],
            maxBlastForce: 15,
            minBlastForce: 8,
          ),
        ),
        // Dialog
        Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: 340,
              maxHeight: MediaQuery.of(context).size.height * 0.90,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.green.shade50,
                  Colors.white,
                ],
              ),
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Success header
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.green.shade100,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(24),
                          topRight: Radius.circular(24),
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.green.withOpacity(0.3),
                                  blurRadius: 12,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.check_circle_outline,
                              color: Colors.white,
                              size: 40,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Redeemed!',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Show this code to restaurant staff',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.green.shade700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),

                    // Coupon code section
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          // Code label
                          Text(
                            'COUPON CODE',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.5,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Code display with copy button
                          GestureDetector(
                            onTap: () async {
                              await Clipboard.setData(ClipboardData(text: coupon.couponCode ?? 'NO-CODE'));
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: const Row(
                                      children: [
                                        Icon(Icons.check_circle, color: Colors.white),
                                        SizedBox(width: 12),
                                        Text('Code copied to clipboard'),
                                      ],
                                    ),
                                    backgroundColor: Colors.green,
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: Colors.orange.shade50,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.orange.shade300,
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.orange.withOpacity(0.1),
                                    blurRadius: 8,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    coupon.couponCode ?? 'NO-CODE',
                                    style: TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange.shade800,
                                      letterSpacing: 4,
                                      fontFamily: 'monospace',
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.copy,
                                        size: 16,
                                        color: Colors.orange.shade600,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Tap to copy',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Colors.orange.shade600,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Timestamp
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.access_time,
                                size: 16,
                                color: Colors.grey.shade600,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Redeemed at ${DateFormat('hh:mm a, MMM dd').format(DateTime.now())}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Warning message
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.orange.shade200,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: Colors.orange.shade700,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'This coupon cannot be redeemed again',
                                    style: TextStyle(
                                      color: Colors.orange.shade900,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Instructions
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.lightbulb_outline,
                                      color: Colors.blue.shade700,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Next steps:',
                                      style: TextStyle(
                                        color: Colors.blue.shade900,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                _buildStep('1', 'Show this code to the staff', Colors.blue),
                                const SizedBox(height: 6),
                                _buildStep('2', 'Staff will verify and apply discount', Colors.blue),
                                const SizedBox(height: 6),
                                _buildStep('3', 'Enjoy your meal!', Colors.blue),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Done button
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20, top: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                _confettiController.stop();
                                Navigator.of(context).pop();
                              },
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                side: BorderSide(
                                  color: Colors.grey.shade300,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                'Done',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep(String number, String text, MaterialColor color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: color.shade100,
            shape: BoxShape.circle,
            border: Border.all(
              color: color.shade300,
              width: 1.5,
            ),
          ),
          child: Center(
            child: Text(
              number,
              style: TextStyle(
                color: color.shade700,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              text,
              style: TextStyle(
                color: color.shade900,
                fontSize: 12,
                height: 1.3,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _shareCoupon(Coupon coupon) async {
    try {
      // Get restaurant name for better context
      final restaurantAsync = ref.read(restaurantDetailsProvider(coupon.restaurantId));
      final restaurantName = restaurantAsync.valueOrNull?.name ?? 'a great restaurant';

      // Format the discount with the restaurant name
      final discountText = '${coupon.discountText} at $restaurantName';

      // Generate the share message
      final message =
          'Check out this offer: $discountText\n\n${coupon.description}\n\nValid from ${_formatDate(coupon.startAt)} to ${_formatDate(coupon.endAt)}';

      // Share the coupon details
      await Share.share(message);
    } catch (e) {
      final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'sharing coupon');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _toggleSave(Coupon coupon, bool isSaved) async {
    try {
      final userId = SupabaseService.client.auth.currentUser?.id;
      if (userId == null) {
        throw Exception('User not logged in');
      }

      final repository = CouponRepository();
      if (isSaved) {
        // Remove from saved
        await repository.unsaveCoupon(coupon.id, userId);
      } else {
        // Save coupon
        await repository.saveCoupon(coupon.id, userId);
      }

      // Trigger a refresh of the saved status
      ref.invalidate(isCouponSavedProvider(coupon.id));
    } catch (e) {
      final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'saving coupon');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _trackCouponView(Coupon coupon) {
    // Track view asynchronously without blocking UI
    final analyticsService = AnalyticsService();
    final currentUserId = SupabaseService.client.auth.currentUser?.id;
    
    // Determine view source based on navigation context
    String viewSource = 'unknown';
    final route = ModalRoute.of(context);
    if (route != null) {
      final settings = route.settings;
      if (settings.arguments != null) {
        viewSource = 'direct';
      } else {
        viewSource = 'home';
      }
    }
    
    analyticsService.trackCouponView(
      couponId: coupon.id,
      userId: currentUserId,
      viewSource: viewSource,
    );
  }

  // Get or create coupon ID from displayItem
  Future<String> _getOrCreateCouponId() async {
    if (widget.displayItem == null) {
      throw Exception('No displayItem provided');
    }

    // If it's an active coupon, use its ID
    if (widget.displayItem!.isActiveCoupon && widget.displayItem!.activeCoupon != null) {
      return widget.displayItem!.activeCoupon!.id;
    }

    // If it's a recurring template, create/get today's instance
    if (widget.displayItem!.isRecurringTemplate && widget.displayItem!.recurringTemplate != null) {
      final repository = CouponRepository();
      return await repository.createOrGetTodayInstance(
        widget.displayItem!.recurringTemplate!.id,
      );
    }

    throw Exception('Unable to determine coupon ID');
  }
}
