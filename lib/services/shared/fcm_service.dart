import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io' show Platform;
import '../user/notification_repository.dart';
import 'supabase_service.dart';
import '../../main.dart'; // For navigatorKey

/// Firebase Cloud Messaging Service
/// Handles push notifications for iOS, Android, and Web
class FCMService {
  static final FCMService _instance = FCMService._internal();
  factory FCMService() => _instance;
  FCMService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  NotificationRepository? _repository;
  
  // Local notifications plugin
  final FlutterLocalNotificationsPlugin _localNotifications = 
      FlutterLocalNotificationsPlugin();

  /// Get notification repository (lazy initialization)
  NotificationRepository get _notificationRepository {
    _repository ??= NotificationRepository();
    return _repository!;
  }

  String? _fcmToken;
  bool _tokenNeedsSaving = false;
  String? get fcmToken => _fcmToken;

  /// Initialize FCM and request permissions
  Future<void> initialize() async {
    try {
      // Initialize local notifications
      await _initializeLocalNotifications();
      
      // Request notification permission based on platform
      bool hasPermission = false;
      
      if (Platform.isAndroid) {
        // For Android 13+ (API 33+), request POST_NOTIFICATIONS permission
        final status = await Permission.notification.status;
        if (status.isDenied) {
          final result = await Permission.notification.request();
          hasPermission = result.isGranted;
          debugPrint('FCM: Android notification permission requested: $result');
        } else {
          hasPermission = status.isGranted;
          debugPrint('FCM: Android notification permission already: $status');
        }
      } else if (Platform.isIOS) {
        // For iOS, use Firebase Messaging permission request
        final settings = await _messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        hasPermission = settings.authorizationStatus == AuthorizationStatus.authorized;
        debugPrint('FCM: iOS notification permission status: ${settings.authorizationStatus}');
      } else {
        // Web or other platforms
        final settings = await _messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        hasPermission = settings.authorizationStatus == AuthorizationStatus.authorized;
        debugPrint('FCM: Web/Other platform notification permission status: ${settings.authorizationStatus}');
      }

      if (hasPermission) {
        debugPrint('FCM: User granted permission');

        // Get FCM token
        _fcmToken = await _messaging.getToken(
          vapidKey: kIsWeb ? _getVapidKey() : null,
        );

        if (_fcmToken != null) {
          debugPrint('FCM Token: $_fcmToken');
          await _saveToken(_fcmToken!);
        }

        // Listen for token refresh
        _messaging.onTokenRefresh.listen(
          _saveToken,
          onError: (error) {
            debugPrint('FCM: Token refresh error: $error');
          },
        );

        // Setup message handlers
        _setupMessageHandlers();
      } else {
        debugPrint('FCM: User declined or has not accepted permission');
      }
    } catch (e, stackTrace) {
      debugPrint('FCM: Error initializing: $e');
      debugPrint('FCM: Stack trace: $stackTrace');
    }
  }

  /// Initialize local notifications plugin
  Future<void> _initializeLocalNotifications() async {
    if (kIsWeb) return; // Local notifications not supported on web
    
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    // Create notification channels for Android
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _createNotificationChannels();
    }
  }

  /// Create Android notification channels
  Future<void> _createNotificationChannels() async {
    const couponChannel = AndroidNotificationChannel(
      'coupon_notifications',
      'Coupon Notifications',
      description: 'Notifications about new coupons and offers',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    );

    const generalChannel = AndroidNotificationChannel(
      'general_notifications',
      'General Notifications',
      description: 'General app notifications',
      importance: Importance.defaultImportance,
      playSound: true,
    );

    try {
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(couponChannel);
      debugPrint('FCM: Created notification channel: coupon_notifications');
    } catch (e) {
      debugPrint('FCM: Error creating coupon_notifications channel: $e');
    }
    
    try {
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(generalChannel);
      debugPrint('FCM: Created notification channel: general_notifications');
    } catch (e) {
      debugPrint('FCM: Error creating general_notifications channel: $e');
    }
  }

  /// Handle notification tap
  void _onNotificationTapped(NotificationResponse response) {
    debugPrint('FCM: Notification tapped: ${response.payload}');
    if (response.payload != null) {
      _handleNotificationNavigationFromPayload(response.payload!);
    }
  }

  /// Save FCM token to database
  Future<void> _saveToken(String token) async {
    try {
      // Check if Supabase is initialized before trying to save
      if (!SupabaseService.isInitialized) {
        debugPrint('FCM: Supabase not initialized yet, will retry later');
        _tokenNeedsSaving = true;
        _fcmToken = token; // Store token for later saving
        return;
      }

      final deviceType = kIsWeb
          ? 'web'
          : defaultTargetPlatform == TargetPlatform.iOS
              ? 'ios'
              : 'android';

      await _notificationRepository.saveDeviceToken(
        token: token,
        deviceType: deviceType,
        deviceName: _getDeviceName(),
      );

      debugPrint('FCM: Token saved to database');
      _tokenNeedsSaving = false;
    } catch (e) {
      debugPrint('FCM: Error saving token: $e');
      _tokenNeedsSaving = true; // Mark for retry
      // Don't throw - token saving failure shouldn't break FCM initialization
    }
  }

  /// Retry saving FCM token if Supabase is now available
  /// Call this after Supabase initialization completes
  /// This ensures the token is saved even if it was obtained before Supabase was ready
  Future<void> retrySaveToken() async {
    if (_fcmToken == null) {
      debugPrint('FCM: No token available to save');
      return;
    }

    if (!SupabaseService.isInitialized) {
      debugPrint('FCM: Supabase not initialized yet, cannot save token');
      return;
    }

    // Always try to save if we have a token and Supabase is ready
    // This ensures the token is saved even if it was obtained before Supabase initialization
    debugPrint('FCM: Retrying to save token now that Supabase is initialized');
    await _saveToken(_fcmToken!);
  }

  /// Setup handlers for different message scenarios
  void _setupMessageHandlers() {
    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('FCM: Foreground message received');
      debugPrint('FCM: Message ID: ${message.messageId}');
      debugPrint('FCM: Notification: ${message.notification?.title} - ${message.notification?.body}');
      debugPrint('FCM: Data: ${message.data}');
      _handleMessage(message, showLocalNotification: true);
    });

    // Handle background message clicks
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('FCM: Message opened app');
      debugPrint('FCM: Message ID: ${message.messageId}');
      debugPrint('FCM: Notification: ${message.notification?.title} - ${message.notification?.body}');
      debugPrint('FCM: Data: ${message.data}');
      _handleMessage(message, showLocalNotification: false);
      _handleNotificationNavigation(message);
    });

    // Handle initial message (app opened from terminated state)
    _messaging.getInitialMessage().then((message) {
      if (message != null) {
        debugPrint('FCM: App opened from terminated state');
        debugPrint('FCM: Message ID: ${message.messageId}');
        debugPrint('FCM: Notification: ${message.notification?.title} - ${message.notification?.body}');
        debugPrint('FCM: Data: ${message.data}');
        _handleMessage(message, showLocalNotification: false);
        _handleNotificationNavigation(message);
      }
    });
  }

  /// Handle incoming message
  void _handleMessage(RemoteMessage message, {required bool showLocalNotification}) {
    debugPrint('FCM: Handling message - ${message.messageId}');
    debugPrint('FCM: Title - ${message.notification?.title}');
    debugPrint('FCM: Body - ${message.notification?.body}');
    debugPrint('FCM: Data - ${message.data}');

    // Show local notification for foreground messages
    if (showLocalNotification && !kIsWeb) {
      _showLocalNotification(message);
    }
  }

  /// Show local notification
  Future<void> _showLocalNotification(RemoteMessage message) async {
    if (kIsWeb) {
      debugPrint('FCM: Skipping local notification on web');
      return;
    }
    
    final notification = message.notification;
    if (notification == null) {
      debugPrint('FCM: No notification payload in message');
      return;
    }

    debugPrint('FCM: Showing local notification - ${notification.title}');

    // Determine notification channel based on data
    final channelId = message.data['type'] == 'new_coupon' 
        ? 'coupon_notifications' 
        : 'general_notifications';

    debugPrint('FCM: Using notification channel: $channelId');

    // Build payload for navigation
    final payload = _buildNavigationPayload(message.data);

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelId == 'coupon_notifications' 
          ? 'Coupon Notifications' 
          : 'General Notifications',
      channelDescription: channelId == 'coupon_notifications'
          ? 'Notifications about new coupons and offers'
          : 'General app notifications',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@mipmap/ic_launcher',
      largeIcon: notification.android?.imageUrl != null
          ? DrawableResourceAndroidBitmap('@mipmap/ic_launcher')
          : null,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _localNotifications.show(
        message.hashCode,
        notification.title,
        notification.body,
        details,
        payload: payload,
      );
      debugPrint('FCM: Local notification shown successfully');
    } catch (e, stackTrace) {
      debugPrint('FCM: Error showing local notification: $e');
      debugPrint('FCM: Stack trace: $stackTrace');
    }
  }

  /// Build navigation payload from message data
  String _buildNavigationPayload(Map<String, dynamic> data) {
    // Create a JSON-like string for navigation
    if (data.containsKey('coupon_id')) {
      return 'coupon:${data['coupon_id']}';
    } else if (data.containsKey('restaurant_id')) {
      return 'restaurant:${data['restaurant_id']}';
    } else if (data.containsKey('action_type')) {
      return 'action:${data['action_type']}';
    }
    return '';
  }

  /// Handle navigation based on notification data
  void _handleNotificationNavigation(RemoteMessage message) {
    _navigateFromPayload(message.data);
  }

  /// Handle navigation from payload string
  void _handleNotificationNavigationFromPayload(String payload) {
    if (payload.isEmpty) return;
    
    final parts = payload.split(':');
    if (parts.length != 2) return;

    final type = parts[0];
    final id = parts[1];

    switch (type) {
      case 'coupon':
        _navigateToCoupon(id);
        break;
      case 'restaurant':
        _navigateToRestaurant(id);
        break;
      case 'action':
        _navigateToAction(id);
        break;
    }
  }

  /// Navigate based on data payload
  void _navigateFromPayload(Map<String, dynamic> data) {
    if (data.containsKey('coupon_id')) {
      _navigateToCoupon(data['coupon_id'] as String);
    } else if (data.containsKey('restaurant_id')) {
      _navigateToRestaurant(data['restaurant_id'] as String);
    } else if (data.containsKey('action_type')) {
      _navigateToAction(data['action_type'] as String);
    }
  }

  /// Navigate to coupon details
  void _navigateToCoupon(String couponId) {
    final navigator = MyApp.navigatorKey.currentState;
    if (navigator != null) {
      navigator.pushNamed(
        '/coupon-details',
        arguments: couponId,
      );
    }
  }

  /// Navigate to restaurant details
  void _navigateToRestaurant(String restaurantId) {
    final navigator = MyApp.navigatorKey.currentState;
    if (navigator != null) {
      navigator.pushNamed(
        '/restaurant-details',
        arguments: restaurantId,
      );
    }
  }

  /// Navigate to action (e.g., notifications screen)
  void _navigateToAction(String actionType) {
    final navigator = MyApp.navigatorKey.currentState;
    if (navigator != null) {
      switch (actionType) {
        case 'notifications':
          navigator.pushNamed('/notifications');
          break;
        case 'saved':
          navigator.pushNamed('/saved-coupons');
          break;
        default:
          debugPrint('FCM: Unknown action type: $actionType');
      }
    }
  }

  /// Get VAPID key for web push notifications
  /// Replace with your actual VAPID key from Firebase Console
  String? _getVapidKey() {
    // TODO: Add your VAPID key from Firebase Console
    // Go to: Project Settings > Cloud Messaging > Web Push certificates
    return null; // Replace with actual key like: 'BCYp...'
  }

  /// Get device name for identification
  String _getDeviceName() {
    if (kIsWeb) {
      return 'Web Browser';
    }
    // For mobile, you could use device_info_plus package
    return defaultTargetPlatform == TargetPlatform.iOS
        ? 'iPhone'
        : 'Android Device';
  }

  /// Subscribe to topic for targeted notifications
  Future<void> subscribeToTopic(String topic) async {
    try {
      await _messaging.subscribeToTopic(topic);
      debugPrint('FCM: Subscribed to topic: $topic');
    } catch (e) {
      debugPrint('FCM: Error subscribing to topic: $e');
    }
  }

  /// Unsubscribe from topic
  Future<void> unsubscribeFromTopic(String topic) async {
    try {
      await _messaging.unsubscribeFromTopic(topic);
      debugPrint('FCM: Unsubscribed from topic: $topic');
    } catch (e) {
      debugPrint('FCM: Error unsubscribing from topic: $e');
    }
  }

  /// Get FCM token (refresh if needed)
  Future<String?> getToken({bool refresh = false}) async {
    try {
      if (refresh || _fcmToken == null) {
        _fcmToken = await _messaging.getToken(
          vapidKey: kIsWeb ? _getVapidKey() : null,
        );
        if (_fcmToken != null) {
          debugPrint('FCM Token: $_fcmToken');
          await _saveToken(_fcmToken!);
        }
      }
      return _fcmToken;
    } catch (e) {
      debugPrint('FCM: Error getting token: $e');
      return null;
    }
  }

  /// Delete FCM token (useful for logout)
  Future<void> deleteToken() async {
    try {
      if (_fcmToken != null && SupabaseService.isInitialized) {
        try {
          await _notificationRepository.deactivateDeviceToken(_fcmToken!);
        } catch (e) {
          debugPrint('FCM: Error deactivating token in database: $e');
          // Continue with token deletion even if DB operation fails
        }
      }
      await _messaging.deleteToken();
      _fcmToken = null;
      debugPrint('FCM: Token deleted');
    } catch (e) {
      debugPrint('FCM: Error deleting token: $e');
    }
  }
}

/// Background message handler (must be top-level function)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(); // Initialize Firebase in background isolate
  debugPrint('FCM: Background message - ${message.messageId}');
  debugPrint('FCM: Title - ${message.notification?.title}');
  debugPrint('FCM: Body - ${message.notification?.body}');
  debugPrint('FCM: Data - ${message.data}');
  // Background notifications are automatically shown by FCM
  // You can add additional processing here if needed
}
