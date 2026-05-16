import '../utils/date_time_helper.dart';
import 'package:flutter/foundation.dart' show debugPrint;

class Coupon {
  final String id;
  final String restaurantId;
  final String title;
  final String description;
  final String discountType; // 'percent', 'fixed', 'bogo'
  final double discountValue;
  final DateTime startAt;
  final DateTime endAt;
  final String? imagePath;
  final int? totalLimit;
  final int? usedCount;
  final bool isActive;
  final bool isRecurring;
  final String? recurringCouponId;
  final DateTime createdAt;
  final String? couponCode; // Add this field
  
  // Additional fields for UI (from join)
  final String? restaurantName;
  final String? restaurantImageUrl;
  final String? restaurantCoverImageUrl; // Cover image for coupon background
  final String? restaurantAddress; // Restaurant full address
  final String? restaurantCity; // Restaurant location (from restaurant details)
  final String? restaurantState; // Restaurant location (from restaurant details)
  final String? restaurantCuisineType; // Restaurant cuisine type for filtering
  final List<String>? restaurantCategories; // Restaurant categories for filtering
  final bool restaurantIsFeatured; // Whether restaurant has premium subscription (is_featured)
  final bool restaurantVerified; // Whether the restaurant is verified

  Coupon({
    required this.id,
    required this.restaurantId,
    required this.title,
    required this.description,
    required this.discountType,
    required this.discountValue,
    required this.startAt,
    required this.endAt,
    this.imagePath,
    this.totalLimit,
    this.usedCount,
    required this.isActive,
    this.isRecurring = false,
    this.recurringCouponId,
    required this.createdAt,
    this.couponCode, // Add this
    this.restaurantName,
    this.restaurantImageUrl,
    this.restaurantCoverImageUrl,
    this.restaurantAddress,
    this.restaurantCity,
    this.restaurantState,
    this.restaurantCuisineType,
    this.restaurantCategories,
    this.restaurantIsFeatured = false,
    this.restaurantVerified = false,
  });

  factory Coupon.fromJson(Map<String, dynamic> json) {
    // Validate required fields with proper error messages
    final id = json['id'] as String?;
    if (id == null) throw Exception('Missing required field: id');
    
    final restaurantId = json['restaurant_id'] as String?;
    if (restaurantId == null) throw Exception('Missing required field: restaurant_id');
    
    final title = json['title'] as String?;
    if (title == null) throw Exception('Missing required field: title');
    
    final description = json['description'] as String?;
    if (description == null) throw Exception('Missing required field: description');
    
    final discountType = json['discount_type'] as String?;
    if (discountType == null) throw Exception('Missing required field: discount_type');
    
    final discountValue = json['discount_value'];
    if (discountValue == null) throw Exception('Missing required field: discount_value');
    final discountValueNum = (discountValue as num).toDouble();
    
    return Coupon(
      id: id,
      restaurantId: restaurantId,
      title: title,
      description: description,
      discountType: discountType,
      discountValue: discountValueNum,
      startAt: DateTimeHelper.parseRequiredDateTime(
        json['start_at'] as String?,
        fieldName: 'start_at',
      ),
      endAt: DateTimeHelper.parseRequiredDateTime(
        json['end_at'] as String?,
        fieldName: 'end_at',
      ),
      imagePath: json['image_path'] as String?,
      totalLimit: json['total_limit'] as int?,
      usedCount: json['used_count'] as int?,
      isActive: json['is_active'] as bool? ?? false,
      isRecurring: json['is_recurring'] as bool? ?? false,
      recurringCouponId: json['recurring_coupon_id'] as String?,
      createdAt: DateTimeHelper.parseRequiredDateTime(
        json['created_at'] as String?,
        fieldName: 'created_at',
      ),
      couponCode: json['coupon_code'] as String?, // Add this
      restaurantName: json['restaurant_name'] as String?,
      restaurantImageUrl: json['restaurant_image_url'] as String?,
      restaurantCoverImageUrl: json['restaurant_cover_image_url'] as String?,
      restaurantAddress: json['restaurant_address'] as String?,
      restaurantCity: json['restaurant_city'] as String?,
      restaurantState: json['restaurant_state'] as String?,
      restaurantCuisineType: json['restaurant_cuisine_type'] as String?,
      restaurantCategories: json['restaurant_categories'] != null
          ? List<String>.from(json['restaurant_categories'] as List)
          : null,
      restaurantIsFeatured: json['restaurant_is_featured'] as bool? ?? false,
      restaurantVerified: json['restaurant_verified'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'restaurant_id': restaurantId,
      'title': title,
      'description': description,
      'discount_type': discountType,
      'discount_value': discountValue,
      'start_at': startAt.toIso8601String(),
      'end_at': endAt.toIso8601String(),
      'image_path': imagePath,
      'total_limit': totalLimit,
      'used_count': usedCount,
      'is_active': isActive,
      'is_recurring': isRecurring,
      'recurring_coupon_id': recurringCouponId,
      'created_at': createdAt.toIso8601String(),
      'coupon_code': couponCode, // Add this
    };
  }

  bool get isValid {
    final now = DateTime.now();
    return isActive &&
        !isAtUsageLimit &&
        !now.isBefore(startAt) &&  // Fixed: use !isBefore to include exact start time
        now.isBefore(endAt);
  }

  bool get isAtUsageLimit {
    if (totalLimit == null) return false;
    return (usedCount ?? 0) >= totalLimit!;
  }

  bool get isExpired {
    return DateTime.now().isAfter(endAt);
  }

  String get discountText {
    // Handle null or empty discountType
    if (discountType.isEmpty) {
      debugPrint('⚠️ Empty discountType for coupon $id');
      return '';
    }
    
    // Normalize discountType to lowercase for case-insensitive matching
    final normalizedType = discountType.toLowerCase().trim();
    
    switch (normalizedType) {
      case 'percent':
        // Don't show if discountValue is 0 or negative
        if (discountValue <= 0) {
          debugPrint('⚠️ Invalid discountValue ($discountValue) for percent coupon $id');
          return '';
        }
        return '${discountValue.toInt()}% OFF';
      case 'fixed':
        // Don't show if discountValue is 0 or negative
        if (discountValue <= 0) {
          debugPrint('⚠️ Invalid discountValue ($discountValue) for fixed coupon $id');
          return '';
        }
        return '\$${discountValue.toStringAsFixed(2)} OFF';
      case 'bogo':
        return 'BOGO';
      case 'free_item':
        return 'FREE ITEM';
      default:
        // Log unknown discount type for debugging
        debugPrint('⚠️ Unknown discount type: "$discountType" (normalized: "$normalizedType") for coupon $id');
        return '';
    }
  }

  Coupon copyWith({
    String? id,
    String? restaurantId,
    String? title,
    String? description,
    String? discountType,
    double? discountValue,
    DateTime? startAt,
    DateTime? endAt,
    String? imagePath,
    int? totalLimit,
    int? usedCount,
    bool? isActive,
    bool? isRecurring,
    String? recurringCouponId,
    DateTime? createdAt,
    String? couponCode, // Add this
    String? restaurantName,
    String? restaurantImageUrl,
    String? restaurantCoverImageUrl,
    String? restaurantAddress,
    String? restaurantCity,
    String? restaurantState,
    String? restaurantCuisineType,
    List<String>? restaurantCategories,
    bool? restaurantIsFeatured,
    bool? restaurantVerified,
  }) {
    return Coupon(
      id: id ?? this.id,
      restaurantId: restaurantId ?? this.restaurantId,
      title: title ?? this.title,
      description: description ?? this.description,
      discountType: discountType ?? this.discountType,
      discountValue: discountValue ?? this.discountValue,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      imagePath: imagePath ?? this.imagePath,
      totalLimit: totalLimit ?? this.totalLimit,
      usedCount: usedCount ?? this.usedCount,
      isActive: isActive ?? this.isActive,
      isRecurring: isRecurring ?? this.isRecurring,
      recurringCouponId: recurringCouponId ?? this.recurringCouponId,
      createdAt: createdAt ?? this.createdAt,
      couponCode: couponCode ?? this.couponCode, // Add this
      restaurantName: restaurantName ?? this.restaurantName,
      restaurantImageUrl: restaurantImageUrl ?? this.restaurantImageUrl,
      restaurantCoverImageUrl: restaurantCoverImageUrl ?? this.restaurantCoverImageUrl,
      restaurantAddress: restaurantAddress ?? this.restaurantAddress,
      restaurantCity: restaurantCity ?? this.restaurantCity,
      restaurantState: restaurantState ?? this.restaurantState,
      restaurantCuisineType: restaurantCuisineType ?? this.restaurantCuisineType,
      restaurantCategories: restaurantCategories ?? this.restaurantCategories,
      restaurantIsFeatured: restaurantIsFeatured ?? this.restaurantIsFeatured,
      restaurantVerified: restaurantVerified ?? this.restaurantVerified,
    );
  }
}
