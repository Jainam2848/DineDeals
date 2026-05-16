import '../utils/date_time_helper.dart';

class CouponRedemption {
  final String id;
  final String couponId;
  final String userId;
  final DateTime redeemedAt;
  final String redemptionMethod; // 'qr', 'code', 'manual'
  final bool valid;
  
  // Additional fields from joins
  final String? couponTitle;
  final String? restaurantName;

  CouponRedemption({
    required this.id,
    required this.couponId,
    required this.userId,
    required this.redeemedAt,
    required this.redemptionMethod,
    this.valid = true,
    this.couponTitle,
    this.restaurantName,
  });

  factory CouponRedemption.fromJson(Map<String, dynamic> json) {
    return CouponRedemption(
      id: json['id'] as String,
      couponId: json['coupon_id'] as String,
      userId: json['user_id'] as String,
      redeemedAt: DateTimeHelper.parseRequiredDateTime(
        json['redeemed_at'] as String?,
        fieldName: 'redeemed_at',
      ),
      redemptionMethod: json['redemption_method'] as String,
      valid: json['valid'] as bool? ?? true,
      couponTitle: json['coupon_title'] as String?,
      restaurantName: json['restaurant_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'coupon_id': couponId,
      'user_id': userId,
      'redeemed_at': redeemedAt.toIso8601String(),
      'redemption_method': redemptionMethod,
      'valid': valid,
    };
  }
}
