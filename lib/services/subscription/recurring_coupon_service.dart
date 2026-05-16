import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/recurring_coupon.dart';
import '../shared/supabase_service.dart';
import '../shared/logging_service.dart';
import '../../utils/error_message_helper.dart';
import 'subscription_repository.dart';

class RecurringCouponService {
  final SupabaseClient _client = SupabaseService.client;
  final SubscriptionRepository _subscriptionRepo = SubscriptionRepository();

  // Create a recurring coupon template
  Future<RecurringCoupon> createRecurringCoupon({
    required String restaurantId,
    required RecurringCouponTemplate templateData,
    required String recurrenceType, // 'weekly' or 'monthly'
    required int recurrenceDay,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
  }) async {
    try {
      // Validate time window
      if (startTime.hour == endTime.hour && startTime.minute == endTime.minute) {
        throw Exception('Start time and end time cannot be the same');
      }

      // Check if restaurant can create more recurring coupons
      // This function checks for premium subscription OR featured status
      final limitInfo = await _subscriptionRepo.checkRecurringCouponLimit(
        restaurantId,
      );

      if (!limitInfo.canCreate) {
        throw Exception(
          limitInfo.reason == 'no_subscription'
              ? 'You need an active subscription to create recurring coupons. Please subscribe to a plan.'
              : limitInfo.reason == 'plan_limit'
                  ? 'Your current plan does not support recurring coupons. Add recurring coupon slots or upgrade to Premium.'
                  : 'You have reached the limit of ${limitInfo.limit} recurring coupons. Remove an existing one or add more slots.',
        );
      }

      // Convert TimeOfDay to TIME format (HH:MM:SS)
      String timeToStr(TimeOfDay time) {
        return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
      }

      // Calculate next creation date (recurrence day + start_time)
      final nextCreationDate = _calculateNextCreationDate(
        recurrenceType: recurrenceType,
        recurrenceDay: recurrenceDay,
        startTime: startTime,
      );

      // Create recurring coupon template
      final response = await _client.from('recurring_coupons').insert({
        'restaurant_id': restaurantId,
        'template_data': templateData.toJson(),
        'recurrence_type': recurrenceType,
        'recurrence_day': recurrenceDay,
        'start_time': timeToStr(startTime),
        'end_time': timeToStr(endTime),
        'is_active': true,
        'next_creation_date': nextCreationDate.toIso8601String(),
      }).select().maybeSingle();

      if (response == null) {
        throw Exception('Failed to create recurring coupon: No data returned from database');
      }

      return RecurringCoupon.fromJson(response);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create recurring coupon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'creating recurring coupon',
      ));
    }
  }

  // Get all recurring coupons for a restaurant
  Future<List<RecurringCoupon>> getRecurringCoupons(String restaurantId) async {
    try {
      final response = await _client
          .from('recurring_coupons')
          .select()
          .eq('restaurant_id', restaurantId)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => RecurringCoupon.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to get recurring coupons',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading recurring coupons',
      ));
    }
  }

  // Get active recurring coupons
  Future<List<RecurringCoupon>> getActiveRecurringCoupons(
    String restaurantId,
  ) async {
    try {
      final response = await _client
          .from('recurring_coupons')
          .select()
          .eq('restaurant_id', restaurantId)
          .eq('is_active', true)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => RecurringCoupon.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to get active recurring coupons',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'loading active recurring coupons',
      ));
    }
  }

  // Update recurring coupon
  Future<RecurringCoupon> updateRecurringCoupon(
    String recurringCouponId,
    Map<String, dynamic> updates,
  ) async {
    try {
      final response = await _client
          .from('recurring_coupons')
          .update(updates)
          .eq('id', recurringCouponId)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Recurring coupon not found');
      }

      return RecurringCoupon.fromJson(response);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to update recurring coupon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'updating recurring coupon',
      ));
    }
  }

  // Deactivate recurring coupon
  Future<RecurringCoupon> deactivateRecurringCoupon(
    String recurringCouponId,
  ) async {
    try {
      return await updateRecurringCoupon(
        recurringCouponId,
        {'is_active': false},
      );
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to deactivate recurring coupon',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // Delete recurring coupon
  Future<void> deleteRecurringCoupon(String recurringCouponId) async {
    try {
      await _client
          .from('recurring_coupons')
          .delete()
          .eq('id', recurringCouponId);
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to delete recurring coupon',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'deleting recurring coupon',
      ));
    }
  }

  // Manually trigger coupon instance creation (for testing or manual runs)
  Future<Map<String, dynamic>> createCouponInstances() async {
    try {
      final response = await _client.rpc('create_recurring_coupon_instances');

      return response as Map<String, dynamic>;
    } catch (e, stackTrace) {
      LoggingService.error(
        'Failed to create coupon instances',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(
        e,
        'creating coupon instances',
      ));
    }
  }

  // Calculate next creation date based on recurrence type, day, and start time
  DateTime _calculateNextCreationDate({
    required String recurrenceType,
    required int recurrenceDay,
    required TimeOfDay startTime,
  }) {
    final now = DateTime.now();
    final currentTime = TimeOfDay.fromDateTime(now);

    if (recurrenceType == 'weekly') {
      // recurrenceDay is 1-7 (Monday-Sunday)
      final currentDayOfWeek = now.weekday;
      
      // If today is the recurrence day and current time < start time, use today
      if (currentDayOfWeek == recurrenceDay && 
          (currentTime.hour < startTime.hour || 
           (currentTime.hour == startTime.hour && currentTime.minute < startTime.minute))) {
        return DateTime(
          now.year,
          now.month,
          now.day,
          startTime.hour,
          startTime.minute,
        );
      }
      
      // Otherwise, calculate next occurrence
      int daysUntilNext = (recurrenceDay - currentDayOfWeek) % 7;
      if (daysUntilNext == 0) {
        daysUntilNext = 7; // Next week
      }
      final targetDate = now.add(Duration(days: daysUntilNext));
      return DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        startTime.hour,
        startTime.minute,
      );
    } else if (recurrenceType == 'monthly') {
      // recurrenceDay is 1-31 (day of month)
      
      // If today is the recurrence day and current time < start time, use today
      if (now.day == recurrenceDay && 
          (currentTime.hour < startTime.hour || 
           (currentTime.hour == startTime.hour && currentTime.minute < startTime.minute))) {
        return DateTime(
          now.year,
          now.month,
          now.day,
          startTime.hour,
          startTime.minute,
        );
      }
      
      // Otherwise, use next month
      final nextMonth = DateTime(now.year, now.month + 1, 1);
      final lastDayOfMonth = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
      final targetDay = recurrenceDay > lastDayOfMonth ? lastDayOfMonth : recurrenceDay;
      return DateTime(
        nextMonth.year,
        nextMonth.month,
        targetDay,
        startTime.hour,
        startTime.minute,
      );
    }

    // Default: create immediately with start time
    return DateTime(
      now.year,
      now.month,
      now.day,
      startTime.hour,
      startTime.minute,
    );
  }
}

