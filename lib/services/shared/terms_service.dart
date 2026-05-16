import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'supabase_service.dart';
import '../../utils/date_time_helper.dart';

class TermsService {
  // Current version of terms - increment this when terms are updated
  // IMPORTANT: When updating this version, all users will be required to re-accept terms
  static const String currentVersion = '1.0.0';
  
  // Legacy SharedPreferences keys (kept for migration purposes)
  static const String _termsApprovedKeyPrefix = 'terms_of_service_approved_';
  static const String _termsApprovedDateKeyPrefix = 'terms_of_service_approved_date_';
  static const String _termsVersionKeyPrefix = 'terms_of_service_version_';

  /// Get user-specific key for terms approval
  static String _getApprovedKey(String? userId) {
    if (userId == null) {
      throw Exception('User must be authenticated to check terms approval');
    }
    return '$_termsApprovedKeyPrefix$userId';
  }

  /// Get user-specific key for approval date
  static String _getApprovedDateKey(String? userId) {
    if (userId == null) {
      throw Exception('User must be authenticated to get approval date');
    }
    return '$_termsApprovedDateKeyPrefix$userId';
  }

  /// Get user-specific key for terms version
  static String _getVersionKey(String? userId) {
    if (userId == null) {
      throw Exception('User must be authenticated to check terms version');
    }
    return '$_termsVersionKeyPrefix$userId';
  }

  /// Check if user has approved the current version of terms
  /// First checks database, then falls back to SharedPreferences for migration
  static Future<bool> hasApprovedTerms() async {
    try {
      final userId = SupabaseService.currentUserId;
      if (userId == null) {
        return false;
      }

      // First, try to get from database (server-side, cannot be bypassed)
      try {
        final client = SupabaseService.client;
        final response = await client
            .from('user_profiles')
            .select('terms_version, terms_approved_at')
            .eq('id', userId)
            .maybeSingle();
        
        if (response != null) {
          final dbVersion = response['terms_version'] as String?;
          final dbApprovedAt = response['terms_approved_at'];
          
          // If database has terms version, use it (server-side is authoritative)
          if (dbVersion != null && dbVersion == currentVersion && dbApprovedAt != null) {
            debugPrint('✅ Terms approved in database: version $dbVersion');
            return true;
          }
          
          // If database version exists but doesn't match, user needs to re-approve
          if (dbVersion != null && dbVersion != currentVersion) {
            debugPrint('⚠️ Terms version mismatch: DB=$dbVersion, Current=$currentVersion');
            return false;
          }
        }
      } catch (e) {
        debugPrint('⚠️ Error checking terms in database: $e');
        // Fall through to SharedPreferences check for migration
      }

      // Fallback to SharedPreferences for backward compatibility (migration period)
      // This allows existing users who haven't migrated yet to still work
      final prefs = await SharedPreferences.getInstance();
      final approvedKey = _getApprovedKey(userId);
      final versionKey = _getVersionKey(userId);
      
      final approved = prefs.getBool(approvedKey) ?? false;
      final approvedVersion = prefs.getString(versionKey);
      
      // If terms version changed, user needs to re-approve
      if (approvedVersion != currentVersion) {
        return false;
      }
      
      // If approved in SharedPreferences, migrate to database
      if (approved && approvedVersion == currentVersion) {
        try {
          await _migrateToDatabase(userId, currentVersion);
        } catch (e) {
          debugPrint('⚠️ Failed to migrate terms approval to database: $e');
        }
      }
      
      return approved;
    } catch (e) {
      debugPrint('❌ Error checking terms approval: $e');
      return false;
    }
  }
  
  /// Migrate terms approval from SharedPreferences to database
  static Future<void> _migrateToDatabase(String userId, String version) async {
    try {
      final client = SupabaseService.client;
      await client
          .from('user_profiles')
          .update({
            'terms_version': version,
            'terms_approved_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', userId);
      debugPrint('✅ Migrated terms approval to database for user: $userId');
    } catch (e) {
      debugPrint('❌ Failed to migrate terms approval: $e');
      rethrow;
    }
  }

  /// Approve the terms of service
  /// Saves to database (server-side) and also updates SharedPreferences for backward compatibility
  static Future<void> approveTerms() async {
    try {
      final userId = SupabaseService.currentUserId;
      if (userId == null) {
        throw Exception('User must be authenticated to approve terms');
      }

      final now = DateTime.now();
      
      // Save to database (server-side, authoritative)
      try {
        final client = SupabaseService.client;
        await client
            .from('user_profiles')
            .update({
              'terms_version': currentVersion,
              'terms_approved_at': now.toIso8601String(),
              'updated_at': now.toIso8601String(),
            })
            .eq('id', userId);
        debugPrint('✅ Terms approval saved to database: version $currentVersion');
      } catch (e) {
        debugPrint('❌ Failed to save terms approval to database: $e');
        throw Exception('Failed to save terms approval to database: $e');
      }

      // Also save to SharedPreferences for backward compatibility and offline support
      try {
        final prefs = await SharedPreferences.getInstance();
        final approvedKey = _getApprovedKey(userId);
        final dateKey = _getApprovedDateKey(userId);
        final versionKey = _getVersionKey(userId);
        
        await prefs.setBool(approvedKey, true);
        await prefs.setString(dateKey, now.toIso8601String());
        await prefs.setString(versionKey, currentVersion);
      } catch (e) {
        debugPrint('⚠️ Failed to save terms approval to SharedPreferences: $e');
        // Don't throw - database save is the important one
      }
    } catch (e) {
      throw Exception('Failed to save terms approval: $e');
    }
  }

  /// Get the date when terms were approved
  /// First checks database, then falls back to SharedPreferences
  static Future<DateTime?> getApprovalDate() async {
    try {
      final userId = SupabaseService.currentUserId;
      if (userId == null) {
        return null;
      }

      // First, try to get from database
      try {
        final client = SupabaseService.client;
        final response = await client
            .from('user_profiles')
            .select('terms_approved_at')
            .eq('id', userId)
            .maybeSingle();
        
        if (response != null && response['terms_approved_at'] != null) {
          return DateTimeHelper.parseOptionalDateTime(
            response['terms_approved_at'] as String?,
            fieldName: 'terms_approved_at',
          );
        }
      } catch (e) {
        debugPrint('⚠️ Error getting approval date from database: $e');
      }

      // Fallback to SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final dateKey = _getApprovedDateKey(userId);
      final dateString = prefs.getString(dateKey);
      if (dateString == null) return null;
      return DateTimeHelper.parseOptionalDateTime(
        dateString,
        fieldName: 'terms_approved_at (SharedPreferences)',
      );
    } catch (e) {
      return null;
    }
  }
  
  /// Get the terms version that the user has approved (from database)
  static Future<String?> getApprovedVersion() async {
    try {
      final userId = SupabaseService.currentUserId;
      if (userId == null) {
        return null;
      }

      final client = SupabaseService.client;
      final response = await client
          .from('user_profiles')
          .select('terms_version')
          .eq('id', userId)
          .maybeSingle();
      
      if (response != null) {
        return response['terms_version'] as String?;
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ Error getting approved version: $e');
      return null;
    }
  }

  /// Revoke terms approval (for testing or if user wants to re-read)
  static Future<void> revokeApproval() async {
    try {
      final userId = SupabaseService.currentUserId;
      if (userId == null) {
        throw Exception('User must be authenticated to revoke terms approval');
      }

      final prefs = await SharedPreferences.getInstance();
      final approvedKey = _getApprovedKey(userId);
      final dateKey = _getApprovedDateKey(userId);
      final versionKey = _getVersionKey(userId);
      
      await prefs.remove(approvedKey);
      await prefs.remove(dateKey);
      await prefs.remove(versionKey);
    } catch (e) {
      throw Exception('Failed to revoke terms approval: $e');
    }
  }

  /// Clear all terms approvals for a specific user (useful when user logs out)
  static Future<void> clearUserApprovals(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final approvedKey = _getApprovedKey(userId);
      final dateKey = _getApprovedDateKey(userId);
      final versionKey = _getVersionKey(userId);
      
      await prefs.remove(approvedKey);
      await prefs.remove(dateKey);
      await prefs.remove(versionKey);
    } catch (e) {
      // Silently fail - this is cleanup
      debugPrint('Failed to clear terms approvals for user: $e');
    }
  }
}

