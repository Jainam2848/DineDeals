import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/notification.dart';
import '../shared/supabase_service.dart';
import '../../utils/error_message_helper.dart';

class NotificationRepository {
  final SupabaseClient _client = SupabaseService.client;

  // Get user notifications with pagination
  Future<List<AppNotification>> getNotifications({
    int limit = 50,
    int offset = 0,
    NotificationType? type,
    bool? isRead,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return [];

      var query = _client
          .from('user_notifications')
          .select()
          .eq('user_id', userId);

      // Apply filters
      if (type != null) {
        query = query.eq('type', type.value);
      }
      if (isRead != null) {
        query = query.eq('is_read', isRead);
      }

      final response = await query
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      return (response as List)
          .map((json) => AppNotification.fromJson(json as Map<String, dynamic>))
          .where((notification) => !notification.isExpired)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error fetching notifications: $e');
      }
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading notifications'));
    }
  }

  // Get unread notification count
  Future<int> getUnreadCount() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return 0;

      final response = await _client.rpc('get_unread_notification_count', params: {
        'p_user_id': userId,
      });

      return response as int;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error getting unread count: $e');
      }
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading notification count'));
    }
  }

  // Mark notification as read
  Future<void> markAsRead(String notificationId) async {
    try {
      await _client.rpc('mark_notification_as_read', params: {
        'notification_id': notificationId,
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error marking notification as read: $e');
      }
      rethrow;
    }
  }

  // Mark all notifications as read
  Future<void> markAllAsRead() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;

      await _client.rpc('mark_all_notifications_as_read', params: {
        'p_user_id': userId,
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error marking all as read: $e');
      }
      rethrow;
    }
  }

  // Delete notification
  Future<void> deleteNotification(String notificationId) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;

      await _client
          .from('user_notifications')
          .delete()
          .eq('id', notificationId)
          .eq('user_id', userId);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error deleting notification: $e');
      }
      rethrow;
    }
  }

  // Delete all notifications
  Future<void> deleteAllNotifications() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;

      await _client
          .from('user_notifications')
          .delete()
          .eq('user_id', userId);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error deleting all notifications: $e');
      }
      rethrow;
    }
  }

  // Create notification (typically used by backend, but can be used for testing)
  Future<String?> createNotification({
    required NotificationType type,
    required String title,
    required String body,
    String? couponId,
    String? restaurantId,
    String? imageUrl,
    String? actionType,
    Map<String, dynamic>? actionData,
    NotificationPriority priority = NotificationPriority.normal,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return null;

      final response = await _client.rpc('create_notification', params: {
        'p_user_id': userId,
        'p_type': type.value,
        'p_title': title,
        'p_body': body,
        'p_coupon_id': couponId,
        'p_restaurant_id': restaurantId,
        'p_image_url': imageUrl,
        'p_action_type': actionType ?? 'none',
        'p_action_data': actionData,
        'p_priority': priority.value,
      });

      return response as String?;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error creating notification: $e');
      }
      rethrow;
    }
  }

  // Save or update device token
  // Silently handles errors to prevent backend errors from showing to users
  // Token will be saved when user logs in successfully
  Future<void> saveDeviceToken({
    required String token,
    required String deviceType,
    String? deviceName,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        // User not authenticated - silently skip saving token
        // This is expected when user is not logged in
        if (kDebugMode) {
          debugPrint('Skipping device token save: User not authenticated');
        }
        return;
      }

      // Check if token already exists
      final existing = await _client
          .from('user_device_tokens')
          .select()
          .eq('device_token', token)
          .maybeSingle();

      if (existing != null) {
        // Update existing token
        await _client
            .from('user_device_tokens')
            .update({
              'is_active': true,
              'last_used_at': DateTime.now().toIso8601String(),
            })
            .eq('device_token', token);
      } else {
        // Insert new token
        await _client.from('user_device_tokens').insert({
          'user_id': userId,
          'device_token': token,
          'device_type': deviceType,
          'device_name': deviceName,
          'is_active': true,
          'last_used_at': DateTime.now().toIso8601String(),
        });
      }
      
      if (kDebugMode) {
        debugPrint('✅ Device token saved successfully');
      }
    } catch (e) {
      // Silently handle errors - don't throw to prevent showing backend errors to users
      // Common causes: RLS policy violations (user not authenticated), network errors
      // Token can be saved later when user successfully logs in
      if (kDebugMode) {
        debugPrint('⚠️ Error saving device token (handled silently): $e');
        debugPrint('   Token will be saved when user logs in successfully');
      }
      // Don't rethrow - this is not critical for app functionality
    }
  }

  // Deactivate device token
  Future<void> deactivateDeviceToken(String token) async {
    try {
      await _client
          .from('user_device_tokens')
          .update({'is_active': false})
          .eq('device_token', token);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error deactivating device token: $e');
      }
      rethrow;
    }
  }

  // Get active device tokens for user
  Future<List<DeviceToken>> getDeviceTokens() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return [];

      final response = await _client
          .from('user_device_tokens')
          .select()
          .eq('user_id', userId)
          .eq('is_active', true);

      return (response as List)
          .map((json) => DeviceToken.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error getting device tokens: $e');
      }
      throw Exception(ErrorMessageHelper.getUserFriendlyMessage(e, 'loading device information'));
    }
  }

  // Listen to new notifications in real-time
  Stream<AppNotification> listenToNotifications() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return const Stream.empty();
    }

    return _client
        .from('user_notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .map((data) => data.map((json) => AppNotification.fromJson(json)).toList())
        .expand((notifications) => notifications);
  }

  // Get notifications by type
  Future<List<AppNotification>> getNotificationsByType(NotificationType type) async {
    return getNotifications(type: type);
  }

  // Get unread notifications
  Future<List<AppNotification>> getUnreadNotifications() async {
    return getNotifications(isRead: false);
  }

  // Cleanup old notifications (call periodically)
  Future<void> cleanupOldNotifications() async {
    try {
      await _client.rpc('cleanup_old_notifications');
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error cleaning up notifications: $e');
      }
    }
  }
}
