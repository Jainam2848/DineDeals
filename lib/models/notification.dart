import 'package:flutter/material.dart';
import '../utils/date_time_helper.dart';

enum NotificationType {
  newCoupon('new_coupon', 'New Coupon', Icons.local_offer, Colors.green),
  expiringSoon('expiring_soon', 'Expiring Soon', Icons.access_time, Colors.orange),
  favoriteRestaurant('favorite_restaurant', 'Favorite Restaurant', Icons.favorite, Colors.red),
  locationBased('location_based', 'Nearby Offer', Icons.location_on, Colors.blue),
  system('system', 'System', Icons.info, Colors.grey);

  final String value;
  final String displayName;
  final IconData icon;
  final Color color;

  const NotificationType(this.value, this.displayName, this.icon, this.color);

  static NotificationType fromString(String value) {
    return NotificationType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => NotificationType.system,
    );
  }
}

enum NotificationPriority {
  low('low'),
  normal('normal'),
  high('high'),
  urgent('urgent');

  final String value;

  const NotificationPriority(this.value);

  static NotificationPriority fromString(String value) {
    return NotificationPriority.values.firstWhere(
      (priority) => priority.value == value,
      orElse: () => NotificationPriority.normal,
    );
  }
}

class AppNotification {
  final String id;
  final String userId;
  final NotificationType type;
  final String title;
  final String body;
  final String? imageUrl;
  final String? couponId;
  final String? restaurantId;
  final String? actionType;
  final Map<String, dynamic>? actionData;
  final NotificationPriority priority;
  final bool isRead;
  final DateTime? readAt;
  final bool isSent;
  final DateTime? sentAt;
  final String deliveryStatus;
  final DateTime createdAt;
  final DateTime? expiresAt;

  AppNotification({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    this.imageUrl,
    this.couponId,
    this.restaurantId,
    this.actionType,
    this.actionData,
    this.priority = NotificationPriority.normal,
    this.isRead = false,
    this.readAt,
    this.isSent = false,
    this.sentAt,
    this.deliveryStatus = 'pending',
    required this.createdAt,
    this.expiresAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      type: NotificationType.fromString(json['type'] as String),
      title: json['title'] as String,
      body: json['body'] as String,
      imageUrl: json['image_url'] as String?,
      couponId: json['coupon_id'] as String?,
      restaurantId: json['restaurant_id'] as String?,
      actionType: json['action_type'] as String?,
      actionData: json['action_data'] != null
          ? Map<String, dynamic>.from(json['action_data'] as Map)
          : null,
      priority: NotificationPriority.fromString(
        json['priority'] as String? ?? 'normal',
      ),
      isRead: json['is_read'] as bool? ?? false,
      readAt: DateTimeHelper.parseOptionalDateTime(
        json['read_at'] as String?,
        fieldName: 'read_at',
      ),
      isSent: json['is_sent'] as bool? ?? false,
      sentAt: DateTimeHelper.parseOptionalDateTime(
        json['sent_at'] as String?,
        fieldName: 'sent_at',
      ),
      deliveryStatus: json['delivery_status'] as String? ?? 'pending',
      createdAt: DateTimeHelper.parseRequiredDateTime(
        json['created_at'] as String?,
        fieldName: 'created_at',
      ),
      expiresAt: DateTimeHelper.parseOptionalDateTime(
        json['expires_at'] as String?,
        fieldName: 'expires_at',
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'type': type.value,
      'title': title,
      'body': body,
      'image_url': imageUrl,
      'coupon_id': couponId,
      'restaurant_id': restaurantId,
      'action_type': actionType,
      'action_data': actionData,
      'priority': priority.value,
      'is_read': isRead,
      'read_at': readAt?.toIso8601String(),
      'is_sent': isSent,
      'sent_at': sentAt?.toIso8601String(),
      'delivery_status': deliveryStatus,
      'created_at': createdAt.toIso8601String(),
      'expires_at': expiresAt?.toIso8601String(),
    };
  }

  AppNotification copyWith({
    String? id,
    String? userId,
    NotificationType? type,
    String? title,
    String? body,
    String? imageUrl,
    String? couponId,
    String? restaurantId,
    String? actionType,
    Map<String, dynamic>? actionData,
    NotificationPriority? priority,
    bool? isRead,
    DateTime? readAt,
    bool? isSent,
    DateTime? sentAt,
    String? deliveryStatus,
    DateTime? createdAt,
    DateTime? expiresAt,
  }) {
    return AppNotification(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      type: type ?? this.type,
      title: title ?? this.title,
      body: body ?? this.body,
      imageUrl: imageUrl ?? this.imageUrl,
      couponId: couponId ?? this.couponId,
      restaurantId: restaurantId ?? this.restaurantId,
      actionType: actionType ?? this.actionType,
      actionData: actionData ?? this.actionData,
      priority: priority ?? this.priority,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      isSent: isSent ?? this.isSent,
      sentAt: sentAt ?? this.sentAt,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  String get timeAgo {
    final now = DateTime.now();
    final difference = now.difference(createdAt);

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

class DeviceToken {
  final String id;
  final String userId;
  final String deviceToken;
  final String deviceType;
  final String? deviceName;
  final bool isActive;
  final DateTime lastUsedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  DeviceToken({
    required this.id,
    required this.userId,
    required this.deviceToken,
    required this.deviceType,
    this.deviceName,
    this.isActive = true,
    required this.lastUsedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DeviceToken.fromJson(Map<String, dynamic> json) {
    return DeviceToken(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      deviceToken: json['device_token'] as String,
      deviceType: json['device_type'] as String,
      deviceName: json['device_name'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      lastUsedAt: DateTimeHelper.parseRequiredDateTime(
        json['last_used_at'] as String?,
        fieldName: 'last_used_at',
      ),
      createdAt: DateTimeHelper.parseRequiredDateTime(
        json['created_at'] as String?,
        fieldName: 'created_at',
      ),
      updatedAt: DateTimeHelper.parseRequiredDateTime(
        json['updated_at'] as String?,
        fieldName: 'updated_at',
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'device_token': deviceToken,
      'device_type': deviceType,
      'device_name': deviceName,
      'is_active': isActive,
      'last_used_at': lastUsedAt.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}
