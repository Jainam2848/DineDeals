import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/user_profile.dart';
import '../../models/redemption_history.dart';
import '../shared/supabase_service.dart';
import '../shared/logging_service.dart';

class ProfileRepository {
  final SupabaseClient _client = SupabaseService.client;

  // Get current user's profile
  // If createIfMissing is true, will create a default profile if none exists
  Future<UserProfile?> getUserProfile({bool createIfMissing = false}) async {
    try {
      final userId = _client.auth.currentUser?.id;
      
      if (userId == null) {
        if (kDebugMode) {
          debugPrint('❌ getUserProfile: No authenticated user');
        }
        return null;
      }

      if (kDebugMode) {
        LoggingService.debug('Fetching profile for user: $userId');
      }
      
      final response = await _client
          .from('user_profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();

      if (response == null) {
        // Profile doesn't exist - create if requested
        if (createIfMissing) {
          LoggingService.debug('Profile not found, attempting to create default profile...');
          return await createDefaultProfile();
        }
        return null;
      }

      LoggingService.info('Profile fetched successfully for user: $userId');
      return UserProfile.fromJson(response);
    } catch (e) {
      LoggingService.error('Error fetching user profile', error: e);
      
      // Check if the error is because profile doesn't exist
      if (e.toString().contains('PGRST116') || e.toString().contains('0 rows')) {
        LoggingService.warning('Profile does not exist in database for user');
        
        // Auto-create profile if requested
        if (createIfMissing) {
          LoggingService.debug('Attempting to create default profile...');
          return await createDefaultProfile();
        }
        
        // Return null for non-existent profiles (not an error, just missing data)
        return null;
      }
      
      // For other errors, rethrow to let the caller handle it
      rethrow;
    }
  }
  
  // Create a default profile for the current user
  Future<UserProfile?> createDefaultProfile() async {
    try {
      final userId = _client.auth.currentUser?.id;
      final userEmail = _client.auth.currentUser?.email;
      
      if (userId == null || userEmail == null) {
        if (kDebugMode) {
          debugPrint('❌ Cannot create profile: No authenticated user');
        }
        return null;
      }
      
      // CRITICAL: Verify user actually exists in auth.users before creating profile
      // This prevents auto-creation for deleted accounts
      try {
        final exists = await _client.rpc('user_exists_in_auth', params: {'user_uuid': userId});
        if (exists == false) {
          if (kDebugMode) {
            debugPrint('❌ Cannot create profile: User does not exist in auth.users');
            debugPrint('   Account was likely deleted. Profile will not be auto-created.');
          }
          return null;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ Could not verify user existence: $e');
          debugPrint('   Proceeding with caution - profile creation may fail if user was deleted');
        }
        // If verification fails, we'll attempt creation but it will fail if user doesn't exist
      }
      
      if (kDebugMode) {
        debugPrint('🔨 Creating default profile for user: $userId');
      }
      
      final now = DateTime.now();
      final profileData = {
        'id': userId,
        'email': userEmail,
        'user_type': 'user', // Default to regular user
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
        'member_since': now.toIso8601String(),
      };
      
      final response = await _client
          .from('user_profiles')
          .insert(profileData)
          .select()
          .maybeSingle();
      
      if (response == null) {
        throw Exception('Failed to create default profile: No data returned from database');
      }
      
      LoggingService.info('Default profile created successfully');
      return UserProfile.fromJson(response);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error creating default profile: $e');
      }
      rethrow;
    }
  }

  // Get profile by user ID
  Future<UserProfile?> getProfileById(String userId) async {
    try {
      final response = await _client
          .from('user_profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();

      // Return null if profile not found (not an error)
      if (response == null) {
        return null;
      }

      return UserProfile.fromJson(response);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error fetching profile by ID: $e');
      }
      return null;
    }
  }

  // Create or update user profile
  Future<UserProfile?> upsertProfile(UserProfile profile) async {
    try {
      final profileJson = profile.toJson();
      // Ensure user_type is included
      if (!profileJson.containsKey('user_type') || profileJson['user_type'] == null) {
        profileJson['user_type'] = profile.userType.value;
      }
      
      final response = await _client
          .from('user_profiles')
          .upsert(profileJson)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Failed to upsert profile: No data returned from database');
      }

      return UserProfile.fromJson(response);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error upserting profile: $e');
      }
      rethrow;
    }
  }

  // Update specific profile fields
  Future<UserProfile?> updateProfile({
    String? fullName,
    String? phone,
    String? bio,
    DateTime? dateOfBirth,
    List<String>? favoriteCuisines,
    List<String>? dietaryRestrictions,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final Map<String, dynamic> updates = {};
      if (fullName != null) updates['full_name'] = fullName;
      if (phone != null) updates['phone'] = phone;
      if (bio != null) updates['bio'] = bio;
      if (dateOfBirth != null) updates['date_of_birth'] = dateOfBirth.toIso8601String();
      if (favoriteCuisines != null) updates['favorite_cuisines'] = favoriteCuisines;
      if (dietaryRestrictions != null) updates['dietary_restrictions'] = dietaryRestrictions;

      final response = await _client
          .from('user_profiles')
          .update(updates)
          .eq('id', userId)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Failed to update profile: Profile not found or no data returned');
      }

      return UserProfile.fromJson(response);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error updating profile: $e');
      }
      rethrow;
    }
  }

  // Update notification settings
  Future<UserProfile?> updateNotificationSettings({
    bool? notificationNewCoupons,
    bool? notificationExpiringSoon,
    bool? notificationFavorites,
    bool? notificationMarketing,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final Map<String, dynamic> updates = {};
      if (notificationNewCoupons != null) {
        updates['notification_new_coupons'] = notificationNewCoupons;
      }
      if (notificationExpiringSoon != null) {
        updates['notification_expiring_soon'] = notificationExpiringSoon;
      }
      if (notificationFavorites != null) {
        updates['notification_favorites'] = notificationFavorites;
      }
      if (notificationMarketing != null) {
        updates['notification_marketing'] = notificationMarketing;
      }

      final response = await _client
          .from('user_profiles')
          .update(updates)
          .eq('id', userId)
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception('Failed to update profile: Profile not found or no data returned');
      }

      return UserProfile.fromJson(response);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error updating notification settings: $e');
      }
      rethrow;
    }
  }

  // Upload profile photo
  Future<String?> uploadProfilePhoto(Uint8List fileBytes, String fileName) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      // Create unique file path
      final filePath = '$userId/$fileName';

      // Upload to storage
      await _client.storage
          .from('profile-photos')
          .uploadBinary(filePath, fileBytes);

      // Get public URL
      final publicUrl = _client.storage
          .from('profile-photos')
          .getPublicUrl(filePath);

      // Update profile with new photo URL
      await _client
          .from('user_profiles')
          .update({'photo_url': publicUrl})
          .eq('id', userId);

      return publicUrl;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error uploading profile photo: $e');
      }
      rethrow;
    }
  }

  // Delete profile photo
  Future<void> deleteProfilePhoto() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      // Get current photo URL
      final profile = await getUserProfile();
      if (profile?.photoUrl == null) return;

      // Extract file path from URL
      final uri = Uri.parse(profile!.photoUrl!);
      final pathSegments = uri.pathSegments;
      final bucketIndex = pathSegments.indexOf('profile-photos');
      if (bucketIndex == -1) return;

      final filePath = pathSegments.sublist(bucketIndex + 1).join('/');

      // Delete from storage
      await _client.storage
          .from('profile-photos')
          .remove([filePath]);

      // Update profile to remove photo URL
      await _client
          .from('user_profiles')
          .update({'photo_url': null})
          .eq('id', userId);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error deleting profile photo: $e');
      }
      rethrow;
    }
  }

  // Get redemption history
  Future<List<RedemptionHistory>> getRedemptionHistory({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return [];

      final response = await _client.rpc(
        'get_user_redemption_history',
        params: {
          'user_id': userId,
          'limit_count': limit,
          'offset_count': offset,
        },
      ) as List;

      return response
          .map((item) => RedemptionHistory.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error fetching redemption history: $e');
      }
      return [];
    }
  }

  // Update user stats (call after redemption)
  Future<void> updateUserStats() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;

      await _client.rpc('update_user_profile_stats', params: {
        'user_id': userId,
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error updating user stats: $e');
      }
    }
  }

  // Delete user profile (account deletion)
  Future<void> deleteProfile() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      // Delete profile photo if exists
      await deleteProfilePhoto();

      // Delete profile (cascades to related data)
      await _client
          .from('user_profiles')
          .delete()
          .eq('id', userId);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error deleting profile: $e');
      }
      rethrow;
    }
  }

  // Get user statistics
  Future<Map<String, dynamic>> getUserStats() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return {};

      final profile = await getUserProfile();
      if (profile == null) return {};

      // Get saved coupons count
      final savedResponse = await _client
          .from('saved_coupons')
          .select()
          .eq('user_id', userId);
      
      final savedCount = savedResponse.length;

      return {
        'total_redemptions': profile.totalRedemptions,
        'total_savings': profile.totalSavings,
        'saved_coupons': savedCount,
        'member_since': profile.memberSince,
      };
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error fetching user stats: $e');
      }
      return {};
    }
  }
}
