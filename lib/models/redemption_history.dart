import '../utils/date_time_helper.dart';

class RedemptionHistory {
  final String redemptionId;
  final String couponId;
  final String couponTitle;
  final String couponDiscountType;
  final double couponDiscountValue;
  final String restaurantId;
  final String restaurantName;
  final String? restaurantImageUrl;
  final DateTime redeemedAt;
  final double savingsAmount;

  RedemptionHistory({
    required this.redemptionId,
    required this.couponId,
    required this.couponTitle,
    required this.couponDiscountType,
    required this.couponDiscountValue,
    required this.restaurantId,
    required this.restaurantName,
    this.restaurantImageUrl,
    required this.redeemedAt,
    required this.savingsAmount,
  });

  factory RedemptionHistory.fromJson(Map<String, dynamic> json) {
    return RedemptionHistory(
      redemptionId: json['redemption_id'] as String,
      couponId: json['coupon_id'] as String,
      couponTitle: json['coupon_title'] as String,
      couponDiscountType: json['coupon_discount_type'] as String,
      couponDiscountValue: (json['coupon_discount_value'] as num).toDouble(),
      restaurantId: json['restaurant_id'] as String,
      restaurantName: json['restaurant_name'] as String,
      restaurantImageUrl: json['restaurant_image_url'] as String?,
      redeemedAt: DateTimeHelper.parseRequiredDateTime(
        json['redeemed_at'] as String?,
        fieldName: 'redeemed_at',
      ),
      savingsAmount: (json['savings_amount'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'redemption_id': redemptionId,
      'coupon_id': couponId,
      'coupon_title': couponTitle,
      'coupon_discount_type': couponDiscountType,
      'coupon_discount_value': couponDiscountValue,
      'restaurant_id': restaurantId,
      'restaurant_name': restaurantName,
      'restaurant_image_url': restaurantImageUrl,
      'redeemed_at': redeemedAt.toIso8601String(),
      'savings_amount': savingsAmount,
    };
  }

  String get discountText {
    switch (couponDiscountType) {
      case 'percent':
        return '${couponDiscountValue.toInt()}% OFF';
      case 'fixed':
        return '\$${couponDiscountValue.toStringAsFixed(2)} OFF';
      case 'bogo':
        return 'BOGO';
      case 'free_item':
        return 'FREE ITEM';
      default:
        return '';
    }
  }

  String get timeAgo {
    final now = DateTime.now();
    final difference = now.difference(redeemedAt);

    if (difference.inDays > 365) {
      final years = (difference.inDays / 365).floor();
      return '$years ${years == 1 ? 'year' : 'years'} ago';
    } else if (difference.inDays > 30) {
      final months = (difference.inDays / 30).floor();
      return '$months ${months == 1 ? 'month' : 'months'} ago';
    } else if (difference.inDays > 0) {
      return '${difference.inDays} ${difference.inDays == 1 ? 'day' : 'days'} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} ${difference.inHours == 1 ? 'hour' : 'hours'} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} ${difference.inMinutes == 1 ? 'minute' : 'minutes'} ago';
    } else {
      return 'Just now';
    }
  }
}
