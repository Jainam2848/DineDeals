import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import '../../models/coupon.dart';
import '../../models/coupon_display_item.dart';
import '../../core/providers.dart';
import '../../features/user/saved/saved_providers.dart';
import '../../services/shared/supabase_service.dart';

class CouponCard extends ConsumerStatefulWidget {
  final Coupon? coupon; // For backward compatibility
  final CouponDisplayItem? displayItem; // New preferred way
  final VoidCallback? onTap;

  const CouponCard({
    super.key,
    this.coupon,
    this.displayItem,
    this.onTap,
  }) : assert(coupon != null || displayItem != null, 'Either coupon or displayItem must be provided');

  // Factory constructor for backward compatibility
  const CouponCard.fromCoupon({
    super.key,
    required Coupon coupon,
    this.onTap,
  }) : coupon = coupon, displayItem = null;

  @override
  ConsumerState<CouponCard> createState() => _CouponCardState();
}

class _CouponCardState extends ConsumerState<CouponCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  // Get the coupon to display (from displayItem or direct coupon)
  Coupon get _coupon {
    if (widget.displayItem != null) {
      return widget.displayItem!.couponForDisplay ?? widget.displayItem!.activeCoupon!;
    }
    return widget.coupon!;
  }

  // Check if this is a recurring template (not yet active)
  bool get _isRecurringTemplate => widget.displayItem?.isRecurringTemplate ?? false;
  bool get _canRedeem => widget.displayItem?.canRedeem ?? _coupon.isValid;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: GestureDetector(
        onTapDown: (_) => _animationController.forward(),
        onTapUp: (_) => _animationController.reverse(),
        onTapCancel: () => _animationController.reverse(),
        onTap: _canRedeem
            ? (widget.onTap ??
                () {
                  Navigator.pushNamed(
                    context,
                    '/coupon-details',
                    arguments: widget.displayItem ?? _coupon.id,
                  );
                })
            : () {
                // Show message that coupon is not yet available
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.white),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.displayItem?.nextAvailableDateText ?? 'This coupon is not yet available',
                          ),
                        ),
                      ],
                    ),
                    backgroundColor: Colors.blue.shade700,
                    duration: const Duration(seconds: 3),
                  ),
                );
              },
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                children: [
                  // Background Image Section (160-180px height)
                  _buildBackgroundImage(),

                  // Content Section
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hero Image Section with Discount Badge
                      SizedBox(
                        height: _isRecurringTemplate ? 176 : 178,
                        child: Builder(
                          builder: (context) {
                            final urgencyWidget = _buildUrgencyTags();
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                // Background image is handled in _buildBackgroundImage
                                // Dark gradient overlay for better readability
                                Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.2),
                                        Colors.black.withValues(alpha: 0.6),
                                      ],
                                      stops: const [0.0, 0.6, 1.0],
                                    ),
                                  ),
                                ),

                                // Discount overlay text (bottom-left)
                                Positioned(
                                  left: 16,
                                  bottom: 16,
                                  child: _buildDiscountOverlay(),
                                ),

                                // Premium Badge, Coming Soon Badge, or Active Badge (top-left)
                                if (_coupon.restaurantIsFeatured || _isRecurringTemplate)
                                  Positioned(
                                    top: 12,
                                    left: 12,
                                    child: _isRecurringTemplate
                                        ? (widget.displayItem?.shouldShowComingSoon ?? true)
                                            ? Container(
                                                // COMING SOON badge - shown when not redeemable
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    colors: [Colors.blue.shade600, Colors.blue.shade800],
                                                    begin: Alignment.topLeft,
                                                    end: Alignment.bottomRight,
                                                  ),
                                                  borderRadius: BorderRadius.circular(20),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: Colors.black.withOpacity(0.2),
                                                      blurRadius: 4,
                                                      offset: const Offset(0, 2),
                                                    ),
                                                  ],
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const Icon(Icons.schedule, color: Colors.white, size: 16),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      'COMING SOON',
                                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                            color: Colors.white,
                                                            fontWeight: FontWeight.bold,
                                                            letterSpacing: 0.5,
                                                          ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            : (widget.displayItem?.canRedeem ?? false)
                                                ? Container(
                                                    // ACTIVE badge - shown when redeemable
                                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        colors: [Colors.green.shade600, Colors.green.shade800],
                                                        begin: Alignment.topLeft,
                                                        end: Alignment.bottomRight,
                                                      ),
                                                      borderRadius: BorderRadius.circular(20),
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: Colors.black.withOpacity(0.2),
                                                          blurRadius: 4,
                                                          offset: const Offset(0, 2),
                                                        ),
                                                      ],
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        const Icon(Icons.check_circle, color: Colors.white, size: 16),
                                                        const SizedBox(width: 6),
                                                        Text(
                                                          'ACTIVE',
                                                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                                color: Colors.white,
                                                                fontWeight: FontWeight.bold,
                                                                letterSpacing: 0.5,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  )
                                                : const SizedBox.shrink()
                                        : Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [Colors.amber.shade600, Colors.orange.shade600],
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                              ),
                                              borderRadius: BorderRadius.circular(20),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black.withOpacity(0.2),
                                                  blurRadius: 4,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.star, color: Colors.white, size: 16),
                                                const SizedBox(width: 6),
                                                Text(
                                                  'PREMIUM',
                                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                        color: Colors.white,
                                                        fontWeight: FontWeight.bold,
                                                        letterSpacing: 0.5,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                  ),

                                // Bookmark + urgency tags (top-right)
                                Positioned(
                                  top: 12,
                                  right: 12,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      _buildBookmarkButton(),
                                      if (urgencyWidget != null) ...[
                                        const SizedBox(height: 12),
                                        urgencyWidget,
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),

                      // Info Section
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: _isRecurringTemplate ? 12 : 14,
                        ),
                        color: Colors.white,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Restaurant Name - Enhanced and More Visible
                            if (_coupon.restaurantName != null)
                              Text(
                                _coupon.restaurantName!,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                      letterSpacing: -0.2,
                                      height: 1.3,
                                      color: Colors.grey.shade900,
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),

                            const SizedBox(height: 6),

                            // Coupon Title - Enhanced and More Visible
                            Text(
                              _coupon.title,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                    color: Colors.grey.shade700,
                                    height: 1.4,
                                  ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),

                            const SizedBox(height: 10),

                            // Validity - Enhanced visibility
                            Row(
                              children: [
                                // Days remaining with subtle color coding
                                _buildDaysRemaining(),

                                const SizedBox(width: 8),

                                // Recurrence schedule or End date
                                Expanded(
                                  child: Row(
                                    children: [
                                      Icon(
                                        _isRecurringTemplate ? Icons.repeat : Icons.calendar_today,
                                        size: 12,
                                        color: Colors.grey.shade700,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          _isRecurringTemplate && widget.displayItem?.recurrenceSchedule != null
                                              ? widget.displayItem!.recurrenceSchedule!
                                              : _formatDate(_coupon.endAt),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Colors.grey.shade700,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                height: 1.3,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Remaining Count (only show for active coupons)
                                if (!_isRecurringTemplate && _coupon.totalLimit != null) ...[
                                  const SizedBox(width: 8),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.local_fire_department,
                                        size: 12,
                                        color: _getRemainingColor(),
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        '${_remainingGlobalRedemptions()}',
                                        style: TextStyle(
                                          color: _getRemainingColor(),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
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
        ),
      ),
    );
  }

  Widget _buildBackgroundImage() {
    // Priority: coupon-specific cover image > restaurant cover image > fallback
    String? imageUrl;

    if (_coupon.imagePath != null &&
        _coupon.imagePath!.isNotEmpty) {
      imageUrl = _coupon.imagePath;
    } else if (_coupon.restaurantCoverImageUrl != null &&
        _coupon.restaurantCoverImageUrl!.isNotEmpty) {
      imageUrl = _coupon.restaurantCoverImageUrl;
    }

    final imageHeight = _isRecurringTemplate ? 176.0 : 178.0;

    if (imageUrl != null) {
      return Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: imageHeight, // Constrain to image section height
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.cover,
            placeholder: (context, url) => Container(
              color: Colors.grey.shade200,
              child: const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            errorWidget: (context, url, error) => _buildFallbackImage(),
          ),
        ),
      );
    } else {
      return Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: imageHeight,
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
          child: _buildFallbackImage(),
        ),
      );
    }
  }

  Widget _buildFallbackImage() {
    return Container(
      // Height is now constrained by the Positioned widget in _buildBackgroundImage
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
            Theme.of(context).colorScheme.secondary.withValues(alpha: 0.3),
          ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.restaurant,
          size: 64,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  Widget _buildDiscountOverlay() {
    final discountText = _coupon.discountText.trim();
    if (discountText.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_offer, size: 20, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            discountText,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              shadows: [
                Shadow(
                  color: Colors.black54,
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookmarkButton() {
    // Only show bookmark for active coupons (not recurring templates)
    if (_isRecurringTemplate) return const SizedBox.shrink();
    
    final isSavedAsync = ref.watch(isCouponSavedProvider(_coupon.id));
    final isSaved = isSavedAsync.asData?.value ?? false;
    final isLoading = isSavedAsync.isLoading;

    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(16),
      child: IconButton(
        icon: Icon(
          isSaved ? Icons.bookmark : Icons.bookmark_outline,
          color: Colors.white,
          size: 22,
        ),
        tooltip: isSaved ? 'Remove from saved' : 'Save for later',
        onPressed: isLoading ? null : () => _toggleBookmark(isSaved),
      ),
    );
  }

  Future<void> _toggleBookmark(bool isSaved) async {
    if (!SupabaseService.isAuthenticated) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign in to save coupons.')),
        );
      }
      return;
    }

    final repository = ref.read(savedRepositoryProvider);
    try {
      if (isSaved) {
        await repository.unsaveCoupon(_coupon.id);
      } else {
        await repository.saveCoupon(_coupon.id);
      }
      ref.invalidate(isCouponSavedProvider(_coupon.id));
      ref.invalidate(savedCouponsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isSaved ? 'Removed from saved coupons' : 'Saved to your coupons',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to update bookmark right now.')),
        );
      }
    }
  }

  Widget _buildDaysRemaining() {
    // For recurring templates, show availability with time window
    if (_isRecurringTemplate && widget.displayItem?.nextAvailableDate != null) {
      final nextDate = widget.displayItem!.nextAvailableDate!;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final targetDate = DateTime(nextDate.year, nextDate.month, nextDate.day);
      final daysUntil = targetDate.difference(today).inDays;
      
      Color textColor;
      String displayText;
      
      if (daysUntil == 0) {
        // Today - show time window if available
        final displayItem = widget.displayItem;
        if (displayItem != null && displayItem.recurringTemplate != null) {
          final startTime = displayItem.recurringTemplate!.startTime;
          final endTime = displayItem.recurringTemplate!.endTime;
          if (startTime != null && endTime != null) {
            // Parse and format time in 12-hour format
            final startParts = startTime.split(':');
            final endParts = endTime.split(':');
            if (startParts.length >= 2 && endParts.length >= 2) {
              final startHour = int.parse(startParts[0]);
              final startMin = int.parse(startParts[1]);
              final endHour = int.parse(endParts[0]);
              final endMin = int.parse(endParts[1]);
              
              String formatTime(int hour, int min) {
                final period = hour >= 12 ? 'PM' : 'AM';
                final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
                return '${displayHour}:${min.toString().padLeft(2, '0')} $period';
              }
              
              // Check if currently within time window
              final isWithinWindow = displayItem.canRedeem;
              textColor = isWithinWindow ? Colors.green.shade700 : Colors.orange.shade700;
              displayText = '${formatTime(startHour, startMin)} - ${formatTime(endHour, endMin)}';
            } else {
              textColor = Colors.green.shade700;
              displayText = 'Today';
            }
          } else {
            textColor = Colors.green.shade700;
            displayText = 'Today';
          }
        } else {
          textColor = Colors.green.shade700;
          displayText = 'Today';
        }
      } else if (daysUntil == 1) {
        textColor = Colors.blue.shade700;
        displayText = 'Tomorrow';
      } else if (daysUntil <= 7) {
        textColor = Colors.blue.shade700;
        displayText = 'In $daysUntil days';
      } else {
        textColor = Colors.blue.shade700;
        displayText = 'In $daysUntil days';
      }
      
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: textColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: textColor.withValues(alpha: 0.3), width: 1),
        ),
        child: Text(
          displayText,
          style: TextStyle(
            color: textColor,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
      );
    }
    
    // For active coupons, show days until expiry
    final now = DateTime.now();
    final daysUntilExpiry = _coupon.endAt.difference(now).inDays;
    final isExpired = daysUntilExpiry < 0;

    Color textColor;
    String displayText;

    if (isExpired) {
      textColor = Colors.grey.shade600;
      displayText = 'Expired';
    } else if (daysUntilExpiry == 0) {
      textColor = Colors.orange.shade700;
      displayText = 'Today';
    } else if (daysUntilExpiry == 1) {
      textColor = Colors.orange.shade700;
      displayText = '1 day';
    } else if (daysUntilExpiry <= 3) {
      textColor = Colors.orange.shade700;
      displayText = '$daysUntilExpiry days';
    } else {
      textColor = Colors.grey.shade700;
      displayText = '$daysUntilExpiry days';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: textColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: textColor.withValues(alpha: 0.3), width: 1),
      ),
      child: Text(
        displayText,
        style: TextStyle(
          color: textColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }

  Widget? _buildUrgencyTags() {
    // Don't show urgency tags for recurring templates
    if (_isRecurringTemplate) return null;
    
    final tags = <Widget>[];

    // Check for "Almost Gone" (remaining < 10)
    if (_coupon.totalLimit != null) {
      final remaining = _remainingGlobalRedemptions();
      if (remaining < 10 && remaining > 0) {
        tags.add(_buildUrgencyTag('Almost Gone!', Colors.red));
      }
    }

    // Check for "Ending Soon" (expiring within last 3 days only)
    final daysUntilExpiry = _coupon.endAt
        .difference(DateTime.now())
        .inDays;
    if (daysUntilExpiry <= 3 && daysUntilExpiry > 0) {
      tags.add(_buildUrgencyTag('Ending Soon', Colors.orange));
    }

    // Check for "New" (created < 2 days ago)
    final daysSinceCreation = DateTime.now()
        .difference(_coupon.createdAt)
        .inDays;
    if (daysSinceCreation < 2) {
      tags.add(_buildUrgencyTag('New', Colors.green));
    }

    if (tags.isEmpty) return null;

    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: tags);
  }

  Widget _buildUrgencyTag(String label, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Color _getRemainingColor() {
    if (_coupon.totalLimit == null) return Colors.grey.shade600;

    final remaining = _remainingGlobalRedemptions();
    if (remaining < 10) return Colors.red;
    if (remaining < 25) return Colors.orange;
    return Colors.grey.shade600;
  }

  String _formatDate(DateTime date) {
    return DateFormat('MM/dd/yyyy').format(date);
  }

  int _remainingGlobalRedemptions() {
    if (_coupon.totalLimit == null) return 0;
    final total = _coupon.totalLimit!;
    final used = _coupon.usedCount ?? 0;
    final remaining = total - used;
    return math.max(0, remaining);
  }
}
