import 'package:flutter/material.dart';

class RecurringCoupon {
  final String id;
  final String restaurantId;
  final String? couponId; // Current active coupon instance
  final RecurringCouponTemplate templateData;
  final String recurrenceType; // 'weekly' or 'monthly'
  final int recurrenceDay; // Day of week (1-7) or day of month (1-31)
  final TimeOfDay startTime; // Start time for coupon activation (e.g., 17:00 for 5pm)
  final TimeOfDay endTime; // End time for coupon deactivation (e.g., 19:00 for 7pm)
  final bool isActive;
  final DateTime nextCreationDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  RecurringCoupon({
    required this.id,
    required this.restaurantId,
    this.couponId,
    required this.templateData,
    required this.recurrenceType,
    required this.recurrenceDay,
    required this.startTime,
    required this.endTime,
    this.isActive = true,
    required this.nextCreationDate,
    required this.createdAt,
    required this.updatedAt,
  });

  factory RecurringCoupon.fromJson(Map<String, dynamic> json) {
    // Parse time strings (HH:MM:SS) to TimeOfDay
    TimeOfDay parseTime(String? timeStr) {
      if (timeStr == null) {
        return const TimeOfDay(hour: 17, minute: 0); // Default 5pm
      }
      try {
        final parts = timeStr.split(':');
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);
        return TimeOfDay(hour: hour, minute: minute);
      } catch (e) {
        return const TimeOfDay(hour: 17, minute: 0); // Default on error
      }
    }

    return RecurringCoupon(
      id: json['id'] as String,
      restaurantId: json['restaurant_id'] as String,
      couponId: json['coupon_id'] as String?,
      templateData: RecurringCouponTemplate.fromJson(
        json['template_data'] as Map<String, dynamic>,
      ),
      recurrenceType: json['recurrence_type'] as String,
      recurrenceDay: json['recurrence_day'] as int,
      startTime: parseTime(json['start_time'] as String?),
      endTime: parseTime(json['end_time'] as String?),
      isActive: json['is_active'] as bool? ?? true,
      nextCreationDate: DateTime.parse(json['next_creation_date'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    // Convert TimeOfDay to TIME format (HH:MM:SS)
    String timeToStr(TimeOfDay time) {
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
    }

    return {
      'id': id,
      'restaurant_id': restaurantId,
      'coupon_id': couponId,
      'template_data': templateData.toJson(),
      'recurrence_type': recurrenceType,
      'recurrence_day': recurrenceDay,
      'start_time': timeToStr(startTime),
      'end_time': timeToStr(endTime),
      'is_active': isActive,
      'next_creation_date': nextCreationDate.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  RecurringCoupon copyWith({
    String? id,
    String? restaurantId,
    String? couponId,
    RecurringCouponTemplate? templateData,
    String? recurrenceType,
    int? recurrenceDay,
    TimeOfDay? startTime,
    TimeOfDay? endTime,
    bool? isActive,
    DateTime? nextCreationDate,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return RecurringCoupon(
      id: id ?? this.id,
      restaurantId: restaurantId ?? this.restaurantId,
      couponId: couponId ?? this.couponId,
      templateData: templateData ?? this.templateData,
      recurrenceType: recurrenceType ?? this.recurrenceType,
      recurrenceDay: recurrenceDay ?? this.recurrenceDay,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      isActive: isActive ?? this.isActive,
      nextCreationDate: nextCreationDate ?? this.nextCreationDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class RecurringCouponTemplate {
  final String title;
  final String description;
  final String discountType; // 'percent', 'fixed', 'bogo'
  final double discountValue;
  final String? imagePath;
  final int? totalLimit;
  final String? couponCode;

  RecurringCouponTemplate({
    required this.title,
    required this.description,
    required this.discountType,
    required this.discountValue,
    this.imagePath,
    this.totalLimit,
    this.couponCode,
  });

  factory RecurringCouponTemplate.fromJson(Map<String, dynamic> json) {
    return RecurringCouponTemplate(
      title: json['title'] as String,
      description: json['description'] as String,
      discountType: json['discount_type'] as String,
      discountValue: (json['discount_value'] as num).toDouble(),
      imagePath: json['image_path'] as String?,
      totalLimit: json['total_limit'] as int?,
      couponCode: json['coupon_code'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'description': description,
      'discount_type': discountType,
      'discount_value': discountValue,
      'image_path': imagePath,
      'total_limit': totalLimit,
      'coupon_code': couponCode,
    };
  }
}

