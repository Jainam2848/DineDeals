import 'coupon.dart';
import 'recurring_coupon.dart';
import 'package:intl/intl.dart';

/// Unified model to represent both active coupons and recurring templates
/// for display to users. This allows users to see recurring coupons for awareness
/// but only redeem them when the coupon instance is active.
class CouponDisplayItem {
  final Coupon? activeCoupon;
  final RecurringCoupon? recurringTemplate;
  
  // Optional restaurant info for recurring templates (when activeCoupon is null)
  final String? _restaurantName;
  final String? _restaurantImageUrl;
  final String? _restaurantCoverImageUrl;
  final String? _restaurantAddress;
  final String? _restaurantCity;
  final String? _restaurantState;
  final String? _restaurantCuisineType;
  final List<String>? _restaurantCategories;
  final bool _restaurantIsFeatured;
  final bool _restaurantVerified;
  
  // Computed properties
  bool get isRecurringTemplate => recurringTemplate != null && activeCoupon == null;
  bool get isActiveCoupon => activeCoupon != null;
  bool get canRedeem => isActiveCoupon && activeCoupon!.isValid;
  
  // Get display data (from active coupon if available, otherwise from template)
  String get title => activeCoupon?.title ?? recurringTemplate?.templateData.title ?? '';
  String get description => activeCoupon?.description ?? recurringTemplate?.templateData.description ?? '';
  String get discountType => activeCoupon?.discountType ?? recurringTemplate?.templateData.discountType ?? '';
  double get discountValue => activeCoupon?.discountValue ?? recurringTemplate?.templateData.discountValue ?? 0.0;
  String? get imagePath => activeCoupon?.imagePath ?? recurringTemplate?.templateData.imagePath;
  int? get totalLimit => activeCoupon?.totalLimit ?? recurringTemplate?.templateData.totalLimit;
  String? get couponCode => activeCoupon?.couponCode ?? recurringTemplate?.templateData.couponCode;
  
  // Restaurant info (from active coupon or stored restaurant info)
  String? get restaurantName => activeCoupon?.restaurantName ?? _restaurantName;
  String? get restaurantImageUrl => activeCoupon?.restaurantImageUrl ?? _restaurantImageUrl;
  String? get restaurantCoverImageUrl => activeCoupon?.restaurantCoverImageUrl ?? _restaurantCoverImageUrl;
  String? get restaurantAddress => activeCoupon?.restaurantAddress ?? _restaurantAddress;
  String? get restaurantCity => activeCoupon?.restaurantCity ?? _restaurantCity;
  String? get restaurantState => activeCoupon?.restaurantState ?? _restaurantState;
  String? get restaurantCuisineType => activeCoupon?.restaurantCuisineType ?? _restaurantCuisineType;
  List<String>? get restaurantCategories => activeCoupon?.restaurantCategories ?? _restaurantCategories;
  bool get restaurantIsFeatured => activeCoupon?.restaurantIsFeatured ?? _restaurantIsFeatured;
  bool get restaurantVerified => activeCoupon?.restaurantVerified ?? _restaurantVerified;
  
  // Recurring-specific info
  String? get recurrenceSchedule {
    if (recurringTemplate == null) return null;
    if (recurringTemplate!.recurrenceType == 'weekly') {
      final days = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      return 'Every ${days[recurringTemplate!.recurrenceDay]}';
    } else {
      return 'Monthly on day ${recurringTemplate!.recurrenceDay}';
    }
  }
  
  DateTime? get nextAvailableDate {
    if (recurringTemplate == null) return null;
    return recurringTemplate!.nextCreationDate;
  }
  
  String get nextAvailableDateText {
    final date = nextAvailableDate;
    if (date == null) return '';
    
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDate = DateTime(date.year, date.month, date.day);
    final difference = targetDate.difference(today).inDays;
    
    if (difference == 0) return 'Available Today';
    if (difference == 1) return 'Available Tomorrow';
    if (difference <= 7) return 'Available in $difference days';
    
    return 'Available ${DateFormat('MMM dd, yyyy').format(date)}';
  }
  
  // For CouponCard compatibility - create a pseudo Coupon if needed
  Coupon? get couponForDisplay {
    if (activeCoupon != null) return activeCoupon;
    
    // Create a pseudo coupon from template for display purposes
    if (recurringTemplate == null) return null;
    
    final template = recurringTemplate!.templateData;
    final nextDate = recurringTemplate!.nextCreationDate;
    // Calculate end date: same day as start date + end_time
    // Handle midnight wrap if end_time < start_time
    final startTime = recurringTemplate!.startTime;
    final endTime = recurringTemplate!.endTime;
    DateTime endDate;
    if (endTime.hour * 60 + endTime.minute < startTime.hour * 60 + startTime.minute) {
      // Spans midnight - end date is next day
      endDate = DateTime(
        nextDate.year,
        nextDate.month,
        nextDate.day + 1,
        endTime.hour,
        endTime.minute,
      );
    } else {
      // Same day
      endDate = DateTime(
        nextDate.year,
        nextDate.month,
        nextDate.day,
        endTime.hour,
        endTime.minute,
      );
    }
    
    // Include restaurant info if available
    return Coupon(
      id: recurringTemplate!.id, // Use recurring template ID
      restaurantId: recurringTemplate!.restaurantId,
      title: template.title,
      description: template.description,
      discountType: template.discountType,
      discountValue: template.discountValue,
      startAt: nextDate,
      endAt: endDate,
      imagePath: template.imagePath,
      totalLimit: template.totalLimit,
      usedCount: 0,
      isActive: false, // Mark as inactive so redemption is blocked
      isRecurring: true,
      recurringCouponId: recurringTemplate!.id,
      createdAt: recurringTemplate!.createdAt,
      couponCode: template.couponCode,
      restaurantName: _restaurantName,
      restaurantImageUrl: _restaurantImageUrl,
      restaurantCoverImageUrl: _restaurantCoverImageUrl,
      restaurantAddress: _restaurantAddress,
      restaurantCity: _restaurantCity,
      restaurantState: _restaurantState,
      restaurantCuisineType: _restaurantCuisineType,
      restaurantCategories: _restaurantCategories,
      restaurantIsFeatured: _restaurantIsFeatured,
      restaurantVerified: _restaurantVerified,
    );
  }
  
  CouponDisplayItem({
    this.activeCoupon,
    this.recurringTemplate,
    String? restaurantName,
    String? restaurantImageUrl,
    String? restaurantCoverImageUrl,
    String? restaurantAddress,
    String? restaurantCity,
    String? restaurantState,
    String? restaurantCuisineType,
    List<String>? restaurantCategories,
    bool restaurantIsFeatured = false,
    bool restaurantVerified = false,
  }) : _restaurantName = restaurantName,
       _restaurantImageUrl = restaurantImageUrl,
       _restaurantCoverImageUrl = restaurantCoverImageUrl,
       _restaurantAddress = restaurantAddress,
       _restaurantCity = restaurantCity,
       _restaurantState = restaurantState,
       _restaurantCuisineType = restaurantCuisineType,
       _restaurantCategories = restaurantCategories,
       _restaurantIsFeatured = restaurantIsFeatured,
       _restaurantVerified = restaurantVerified,
       assert(
         activeCoupon != null || recurringTemplate != null,
         'Either activeCoupon or recurringTemplate must be provided',
       );
}

