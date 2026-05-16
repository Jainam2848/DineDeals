class Subscription {
  final String id;
  final String restaurantId;
  final String stripeSubscriptionId;
  final String stripeCustomerId;
  final String planType; // 'basic' or 'premium'
  final String status; // 'active', 'canceled', 'past_due', 'trialing', etc.
  final DateTime currentPeriodStart;
  final DateTime currentPeriodEnd;
  final bool cancelAtPeriodEnd;
  final DateTime? canceledAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  Subscription({
    required this.id,
    required this.restaurantId,
    required this.stripeSubscriptionId,
    required this.stripeCustomerId,
    required this.planType,
    required this.status,
    required this.currentPeriodStart,
    required this.currentPeriodEnd,
    this.cancelAtPeriodEnd = false,
    this.canceledAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Subscription.fromJson(Map<String, dynamic> json) {
    // Handle null values with proper defaults
    final now = DateTime.now();
    
    // Validate required fields
    final id = json['id'] as String?;
    final restaurantId = json['restaurant_id'] as String?;
    final stripeSubscriptionId = json['stripe_subscription_id'] as String?;
    
    if (id == null || id.isEmpty) {
      throw FormatException('Subscription id is required but was null or empty');
    }
    if (restaurantId == null || restaurantId.isEmpty) {
      throw FormatException('Subscription restaurant_id is required but was null or empty');
    }
    if (stripeSubscriptionId == null || stripeSubscriptionId.isEmpty) {
      throw FormatException('Subscription stripe_subscription_id is required but was null or empty');
    }
    
    return Subscription(
      id: id,
      restaurantId: restaurantId,
      stripeSubscriptionId: stripeSubscriptionId,
      stripeCustomerId: json['stripe_customer_id'] as String? ?? '',
      planType: json['plan_type'] as String? ?? 'basic',
      status: json['status'] as String? ?? 'incomplete',
      currentPeriodStart: json['current_period_start'] != null
          ? DateTime.parse(json['current_period_start'] as String)
          : now,
      currentPeriodEnd: json['current_period_end'] != null
          ? DateTime.parse(json['current_period_end'] as String)
          : now.add(const Duration(days: 30)),
      cancelAtPeriodEnd: json['cancel_at_period_end'] as bool? ?? false,
      canceledAt: json['canceled_at'] != null
          ? DateTime.parse(json['canceled_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : now,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : now,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'restaurant_id': restaurantId,
      'stripe_subscription_id': stripeSubscriptionId,
      'stripe_customer_id': stripeCustomerId,
      'plan_type': planType,
      'status': status,
      'current_period_start': currentPeriodStart.toIso8601String(),
      'current_period_end': currentPeriodEnd.toIso8601String(),
      'cancel_at_period_end': cancelAtPeriodEnd,
      'canceled_at': canceledAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  bool get isActive => status == 'active' || status == 'trialing';
  bool get isPremium => planType == 'premium';
  bool get isBasic => planType == 'basic';

  Subscription copyWith({
    String? id,
    String? restaurantId,
    String? stripeSubscriptionId,
    String? stripeCustomerId,
    String? planType,
    String? status,
    DateTime? currentPeriodStart,
    DateTime? currentPeriodEnd,
    bool? cancelAtPeriodEnd,
    DateTime? canceledAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Subscription(
      id: id ?? this.id,
      restaurantId: restaurantId ?? this.restaurantId,
      stripeSubscriptionId: stripeSubscriptionId ?? this.stripeSubscriptionId,
      stripeCustomerId: stripeCustomerId ?? this.stripeCustomerId,
      planType: planType ?? this.planType,
      status: status ?? this.status,
      currentPeriodStart: currentPeriodStart ?? this.currentPeriodStart,
      currentPeriodEnd: currentPeriodEnd ?? this.currentPeriodEnd,
      cancelAtPeriodEnd: cancelAtPeriodEnd ?? this.cancelAtPeriodEnd,
      canceledAt: canceledAt ?? this.canceledAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class SubscriptionAddon {
  final String id;
  final String subscriptionId;
  final String addonType;
  final int quantity;
  final String stripeSubscriptionItemId;
  final bool cancelAtPeriodEnd;
  final DateTime createdAt;
  final DateTime updatedAt;

  SubscriptionAddon({
    required this.id,
    required this.subscriptionId,
    required this.addonType,
    required this.quantity,
    required this.stripeSubscriptionItemId,
    this.cancelAtPeriodEnd = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SubscriptionAddon.fromJson(Map<String, dynamic> json) {
    return SubscriptionAddon(
      id: json['id'] as String,
      subscriptionId: json['subscription_id'] as String,
      addonType: json['addon_type'] as String,
      quantity: json['quantity'] as int,
      stripeSubscriptionItemId: json['stripe_subscription_item_id'] as String,
      cancelAtPeriodEnd: json['cancel_at_period_end'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'subscription_id': subscriptionId,
      'addon_type': addonType,
      'quantity': quantity,
      'stripe_subscription_item_id': stripeSubscriptionItemId,
      'cancel_at_period_end': cancelAtPeriodEnd,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

class CouponLimitInfo {
  final bool hasSubscription;
  final String? planType;
  final int? limit; // null means unlimited
  final int used;
  final int? remaining; // null means unlimited
  final bool canCreate;

  CouponLimitInfo({
    required this.hasSubscription,
    this.planType,
    this.limit,
    required this.used,
    this.remaining,
    required this.canCreate,
  });

  factory CouponLimitInfo.fromJson(Map<String, dynamic> json) {
    return CouponLimitInfo(
      hasSubscription: json['has_subscription'] as bool,
      planType: json['plan_type'] as String?,
      limit: json['limit'] as int?,
      used: json['used'] as int,
      remaining: json['remaining'] as int?,
      canCreate: json['can_create'] as bool,
    );
  }
}

class RecurringCouponLimitInfo {
  final bool canCreate;
  final String reason;
  final int limit;
  final int used;
  final int remaining;

  RecurringCouponLimitInfo({
    required this.canCreate,
    required this.reason,
    required this.limit,
    required this.used,
    required this.remaining,
  });

  factory RecurringCouponLimitInfo.fromJson(Map<String, dynamic> json) {
    return RecurringCouponLimitInfo(
      canCreate: json['can_create'] as bool,
      reason: json['reason'] as String,
      limit: json['limit'] as int,
      used: json['used'] as int,
      remaining: json['remaining'] as int,
    );
  }
}

