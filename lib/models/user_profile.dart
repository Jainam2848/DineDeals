import 'user_type.dart';
import '../utils/date_time_helper.dart';

class UserProfile {
  final String id;
  final String email;
  final String? fullName;
  final String? phone;
  final String? photoUrl;
  final String? bio;
  final DateTime? dateOfBirth;
  
  // Account Type
  final UserType userType;
  final String? restaurantId;
  
  // Preferences
  final List<String> favoriteCuisines;
  final List<String> dietaryRestrictions;
  
  // Notification Settings
  final bool notificationNewCoupons;
  final bool notificationExpiringSoon;
  final bool notificationFavorites;
  final bool notificationMarketing;
  
  // Stats
  final int totalRedemptions;
  final double totalSavings;
  final DateTime memberSince;
  
  // Terms of Service tracking
  final String? termsVersion;
  final DateTime? termsApprovedAt;
  
  final DateTime createdAt;
  final DateTime updatedAt;

  UserProfile({
    required this.id,
    required this.email,
    this.fullName,
    this.phone,
    this.photoUrl,
    this.bio,
    this.dateOfBirth,
    this.userType = UserType.user,
    this.restaurantId,
    this.favoriteCuisines = const [],
    this.dietaryRestrictions = const [],
    this.notificationNewCoupons = true,
    this.notificationExpiringSoon = true,
    this.notificationFavorites = true,
    this.notificationMarketing = false,
    this.totalRedemptions = 0,
    this.totalSavings = 0.0,
    required this.memberSince,
    this.termsVersion,
    this.termsApprovedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  // Backward compatibility getters
  String? get displayName => fullName;
  String? get avatarUrl => photoUrl;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['full_name'] as String?,
      phone: json['phone'] as String?,
      photoUrl: json['photo_url'] as String?,
      bio: json['bio'] as String?,
      dateOfBirth: DateTimeHelper.parseOptionalDateTime(
        json['date_of_birth'] as String?,
        fieldName: 'date_of_birth',
      ),
      userType: json['user_type'] != null
          ? UserType.fromString(json['user_type'] as String)
          : UserType.user,
      restaurantId: json['restaurant_id'] as String?,
      favoriteCuisines: json['favorite_cuisines'] != null
          ? List<String>.from(json['favorite_cuisines'] as List)
          : [],
      dietaryRestrictions: json['dietary_restrictions'] != null
          ? List<String>.from(json['dietary_restrictions'] as List)
          : [],
      notificationNewCoupons: json['notification_new_coupons'] as bool? ?? true,
      notificationExpiringSoon: json['notification_expiring_soon'] as bool? ?? true,
      notificationFavorites: json['notification_favorites'] as bool? ?? true,
      notificationMarketing: json['notification_marketing'] as bool? ?? false,
      totalRedemptions: json['total_redemptions'] as int? ?? 0,
      totalSavings: (json['total_savings'] as num?)?.toDouble() ?? 0.0,
      memberSince: DateTimeHelper.parseRequiredDateTime(
        json['member_since'] as String?,
        fieldName: 'member_since',
      ),
      termsVersion: json['terms_version'] as String?,
      termsApprovedAt: DateTimeHelper.parseOptionalDateTime(
        json['terms_approved_at'] as String?,
        fieldName: 'terms_approved_at',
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
      'email': email,
      'full_name': fullName,
      'phone': phone,
      'photo_url': photoUrl,
      'bio': bio,
      'date_of_birth': dateOfBirth?.toIso8601String(),
      'user_type': userType.value,
      'restaurant_id': restaurantId,
      'favorite_cuisines': favoriteCuisines,
      'dietary_restrictions': dietaryRestrictions,
      'notification_new_coupons': notificationNewCoupons,
      'notification_expiring_soon': notificationExpiringSoon,
      'notification_favorites': notificationFavorites,
      'notification_marketing': notificationMarketing,
      'total_redemptions': totalRedemptions,
      'total_savings': totalSavings,
      'member_since': memberSince.toIso8601String(),
      'terms_version': termsVersion,
      'terms_approved_at': termsApprovedAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  UserProfile copyWith({
    String? id,
    String? email,
    String? fullName,
    String? phone,
    String? photoUrl,
    String? bio,
    DateTime? dateOfBirth,
    UserType? userType,
    String? restaurantId,
    List<String>? favoriteCuisines,
    List<String>? dietaryRestrictions,
    bool? notificationNewCoupons,
    bool? notificationExpiringSoon,
    bool? notificationFavorites,
    bool? notificationMarketing,
    int? totalRedemptions,
    double? totalSavings,
    DateTime? memberSince,
    String? termsVersion,
    DateTime? termsApprovedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      photoUrl: photoUrl ?? this.photoUrl,
      bio: bio ?? this.bio,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      userType: userType ?? this.userType,
      restaurantId: restaurantId ?? this.restaurantId,
      favoriteCuisines: favoriteCuisines ?? this.favoriteCuisines,
      dietaryRestrictions: dietaryRestrictions ?? this.dietaryRestrictions,
      notificationNewCoupons: notificationNewCoupons ?? this.notificationNewCoupons,
      notificationExpiringSoon: notificationExpiringSoon ?? this.notificationExpiringSoon,
      notificationFavorites: notificationFavorites ?? this.notificationFavorites,
      notificationMarketing: notificationMarketing ?? this.notificationMarketing,
      totalRedemptions: totalRedemptions ?? this.totalRedemptions,
      totalSavings: totalSavings ?? this.totalSavings,
      memberSince: memberSince ?? this.memberSince,
      termsVersion: termsVersion ?? this.termsVersion,
      termsApprovedAt: termsApprovedAt ?? this.termsApprovedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // Helper methods
  int get age {
    if (dateOfBirth == null) return 0;
    final now = DateTime.now();
    int age = now.year - dateOfBirth!.year;
    if (now.month < dateOfBirth!.month ||
        (now.month == dateOfBirth!.month && now.day < dateOfBirth!.day)) {
      age--;
    }
    return age;
  }

  String get initials {
    if (fullName == null || fullName!.isEmpty) {
      return email[0].toUpperCase();
    }
    final parts = fullName!.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return fullName![0].toUpperCase();
  }

  bool get hasCompletedProfile {
    return fullName != null && 
           fullName!.isNotEmpty && 
           phone != null && 
           phone!.isNotEmpty;
  }
}
