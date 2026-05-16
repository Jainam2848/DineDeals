import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../models/user_profile.dart';
import '../../../models/user_type.dart';
import '../../../models/coupon_redemption.dart';
import '../../../../services/shared/supabase_service.dart';
import '../../../main.dart';
import '../../../utils/date_time_helper.dart';
import '../../../navigation/user_routes.dart';
import '../saved/saved_providers.dart';
import '../../../utils/error_message_helper.dart';

// Provider for user profile
final userProfileProvider = FutureProvider<UserProfile?>((ref) async {
  final userId = SupabaseService.client.auth.currentUser?.id;
  if (userId == null) return null;

  try {
    final response = await SupabaseService.client
        .from('user_profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();
    
    if (response == null) return null;

    return UserProfile.fromJson(response);
  } catch (e) {
    // Profile might not exist yet, return basic info
    final user = SupabaseService.client.auth.currentUser;
    if (user != null) {
      final now = DateTime.now();
      // Try to get name from metadata with multiple possible keys
      final fullName = user.userMetadata?['full_name'] as String? ?? 
                       user.userMetadata?['name'] as String? ?? 
                       user.userMetadata?['display_name'] as String?;
      return UserProfile(
        id: user.id,
        email: user.email ?? '',
        fullName: fullName,
        photoUrl: user.userMetadata?['avatar_url'] as String?,
        memberSince: DateTimeHelper.parseRequiredDateTime(
          user.createdAt,
          fieldName: 'user.createdAt (member_since)',
        ),
        createdAt: DateTimeHelper.parseRequiredDateTime(
          user.createdAt,
          fieldName: 'user.createdAt',
        ),
        updatedAt: now,
      );
    }
    return null;
  }
});

// Provider for redemption history
final redemptionHistoryProvider = FutureProvider<List<CouponRedemption>>((ref) async {
  final userId = SupabaseService.client.auth.currentUser?.id;
  if (userId == null) return [];

  try {
    final response = await SupabaseService.client
        .from('coupon_redemptions')
        .select('''
          *,
          coupons!coupon_redemptions_coupon_id_fkey(
            title,
            restaurants!coupons_restaurant_id_fkey(name)
          )
        ''')
        .eq('user_id', userId)
        .order('redeemed_at', ascending: false)
        .limit(50);

    return (response as List).map((json) {
      final coupon = json['coupons'];
      final restaurant = coupon?['restaurants'];
      
      return CouponRedemption.fromJson({
        ...json,
        'coupon_title': coupon?['title'],
        'restaurant_name': restaurant?['name'],
      });
    }).toList();
  } catch (e) {
    debugPrint('Error fetching redemption history: $e');
    // Import ErrorMessageHelper at the top if not already imported
    throw Exception('Unable to load your redemption history. Please try again.');
  }
});

// Provider for stats
// NOTE: If you see PGRST205 errors for saved_coupons/saved_restaurants, 
// run saved_bookmarks_setup.sql in Supabase SQL Editor
final userStatsProvider = FutureProvider<Map<String, int>>((ref) async {
  final userId = SupabaseService.client.auth.currentUser?.id;
  if (userId == null) return {'redeemed': 0, 'saved': 0};

  try {
    // Count redemptions
    final redemptions = await SupabaseService.client
        .from('coupon_redemptions')
        .select('id')
        .eq('user_id', userId);

    int totalSavedCoupons = 0;
    
    // Try to count saved coupons only (not restaurants)
    try {
      // Count saved coupons
      final savedCoupons = await SupabaseService.client
          .from('saved_coupons')
          .select('id')
          .eq('user_id', userId);

      totalSavedCoupons = (savedCoupons as List).length;
    } catch (e) {
      // Suppress PGRST205 (table not found) - user needs to run saved_bookmarks_setup.sql
      if (e is PostgrestException && e.code == 'PGRST205') {
        totalSavedCoupons = 0;
      } else {
        rethrow;
      }
    }

    return {
      'redeemed': (redemptions as List).length,
      'saved': totalSavedCoupons,
    };
  } catch (e) {
    debugPrint('Error fetching user stats: $e');
    return {'redeemed': 0, 'saved': 0};
  }
});

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _notificationsEnabled = true;

  // Add: pull-to-refresh hook
  Future<void> _refreshProfile() async {
    ref.invalidate(userProfileProvider);
    ref.invalidate(redemptionHistoryProvider);
    // Remove this line: ref.invalidate(userStatsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(userProfileProvider);
    // Remove this line: final statsAsync = ref.watch(userStatsProvider);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: profileAsync.when(
        data: (profile) {
          if (profile == null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.person_off, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  const Text('Not logged in'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      if (!mounted) return;
                      Navigator.pushReplacementNamed(context, '/login');
                    },
                    child: const Text('Login'),
                  ),
                ],
              ),
            );
          }

          // Wrap with RefreshIndicator
          return RefreshIndicator(
            onRefresh: _refreshProfile,
            child: CustomScrollView(
              slivers: [
                _buildAppBar(context, profile),
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      // REMOVE THIS ENTIRE LINE:
                      // _buildStatsSection(statsAsync),
                      // Remove the SizedBox after it too
                      const SizedBox(height: 24),
                      _buildMenuSection(context),
                      const SizedBox(height: 24),
                      _buildSettingsSection(context),
                      const SizedBox(height: 24),
                      _buildLogoutSection(context),
                      const SizedBox(height: 16),
                      _buildDeleteAccountSection(context, profile),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error: $error'),
            ],
          ),
        ),
      ),
    );
  }

  // App Bar with Profile Header
  Widget _buildAppBar(BuildContext context, UserProfile profile) {
    return SliverAppBar(
      expandedHeight: 320,
      pinned: true,
      elevation: 0,
      backgroundColor: Theme.of(context).colorScheme.primary,
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          children: [
            // Gradient Background
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Theme.of(context).colorScheme.primary,
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
                    Theme.of(context).colorScheme.secondary,
                  ],
                ),
              ),
            ),
            // Decorative circles
            Positioned(
              top: -50,
              right: -50,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.1),
                ),
              ),
            ),
            Positioned(
              bottom: -30,
              left: -30,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            // Content
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 50, bottom: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Avatar with ring
                    Center(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Outer ring
                          Container(
                            width: 110,
                            height: 110,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.3),
                                  Colors.white.withValues(alpha: 0.1),
                                ],
                              ),
                            ),
                          ),
                          // Avatar
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.2),
                                  blurRadius: 20,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 50,
                              backgroundColor: Colors.white,
                              child: profile.avatarUrl != null
                                  ? ClipOval(
                                      child: CachedNetworkImage(
                                        imageUrl: profile.avatarUrl!,
                                        width: 100,
                                        height: 100,
                                        fit: BoxFit.cover,
                                        errorWidget: (context, url, error) =>
                                            _buildDefaultAvatar(profile),
                                      ),
                                    )
                                  : _buildDefaultAvatar(profile),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Name
                    Center(
                      child: Text(
                        profile.fullName ?? profile.email.split('@')[0],
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          shadows: [
                            Shadow(
                              color: Colors.black26,
                              offset: Offset(0, 2),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Email
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.email,
                              size: 14,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                profile.email,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Member since
                    Center(
                      child: Text(
                        'Member since ${DateFormat('MMM yyyy').format(profile.memberSince)}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDefaultAvatar(UserProfile profile) {
    final initial = (profile.fullName?.isNotEmpty ?? false)
        ? profile.fullName![0].toUpperCase()
        : profile.email.isNotEmpty
            ? profile.email[0].toUpperCase()
            : 'U';

    return Text(
      initial,
      style: TextStyle(
        fontSize: 36,
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  // Menu Section
  Widget _buildMenuSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                      Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.dashboard,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Quick Actions',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // REMOVED: My Coupons menu item
          _buildMenuItem(
            context,
            'Redemption History',
            'See all your redeemed coupons',
            Icons.history,
            Colors.blue,
            () {
              _showRedemptionHistory();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Icon container with gradient
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    color.withValues(alpha: 0.2),
                    color.withValues(alpha: 0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Settings Section
  Widget _buildSettingsSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                      Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.settings,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Settings',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSwitchItem(
            'Push Notifications',
            'Receive alerts for new coupons',
            Icons.notifications,
            _notificationsEnabled,
            (value) {
              setState(() => _notificationsEnabled = value);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    value ? 'Notifications enabled' : 'Notifications disabled',
                  ),
                ),
              );
            },
          ),
          _buildMenuItem(
            context,
            'Privacy Policy',
            'View our privacy policy',
            Icons.privacy_tip,
            Colors.purple,
            () {
              if (!mounted) return;
              Navigator.pushNamed(context, UserRoutes.privacyPolicy);
            },
          ),
          _buildMenuItem(
            context,
            'Terms of Service',
            'Read our terms and conditions',
            Icons.description,
            Colors.indigo,
            () {
              if (!mounted) return;
              Navigator.pushNamed(context, UserRoutes.termsOfService);
            },
          ),
          _buildMenuItem(
            context,
            'Help & Support',
            'Get help with the app',
            Icons.help,
            Colors.teal,
            () {
              if (!mounted) return;
              Navigator.pushNamed(context, UserRoutes.helpSupport);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchItem(
    String title,
    String subtitle,
    IconData icon,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Icon with gradient background
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  primaryColor.withValues(alpha: 0.2),
                  primaryColor.withValues(alpha: 0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: primaryColor.withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: primaryColor,
              size: 26,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          // Modern switch
          Transform.scale(
            scale: 0.9,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: primaryColor,
              activeTrackColor: primaryColor.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  // Logout Section
  Widget _buildLogoutSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.red.shade400,
                  Colors.red.shade600,
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.red.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _showLogoutDialog(context),
                borderRadius: BorderRadius.circular(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.logout,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Logout',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          // App version & branding
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.verified,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Version 1.0.0',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '🇨🇦',
                      style: TextStyle(
                        fontSize: 14,
                        fontFamily: 'Apple Color Emoji',
                        fontFamilyFallback: ['Noto Color Emoji', 'Segoe UI Emoji'],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Made with ',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          TextSpan(
                            text: '❤️',
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: 'Apple Color Emoji',
                              fontFamilyFallback: ['Noto Color Emoji', 'Segoe UI Emoji'],
                            ),
                          ),
                          TextSpan(
                            text: ' in Canada',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Actions
  void _showRedemptionHistory() {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const RedemptionHistoryScreen(),
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () {
              if (!mounted) return;
              Navigator.pop(context);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await SupabaseService.client.auth.signOut();
                if (context.mounted) {
                  Navigator.of(context).pop(); // Close dialog
                  Navigator.of(context).pushReplacementNamed('/login');
                }
              } catch (e) {
                if (context.mounted) {
                  final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'signing out');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(errorMessage)),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  // Delete Account Section
  Widget _buildDeleteAccountSection(BuildContext context, UserProfile profile) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        height: 56,
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          border: Border.all(color: Colors.red.shade200, width: 1.5),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _showDeleteAccountDialog(context, profile),
            borderRadius: BorderRadius.circular(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.delete_forever,
                  color: Colors.red.shade700,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Text(
                  'Delete Account',
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDeleteAccountDialog(BuildContext context, UserProfile profile) {
    final isRestaurantOwner = profile.userType == UserType.restaurant;
    // Store the original context for use after dialogs close
    final rootContext = context;
    
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 28),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Delete Account',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This action cannot be undone. All your data will be permanently deleted:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              _buildWarningItem('Your profile and account information'),
              _buildWarningItem('All saved coupons and restaurants'),
              _buildWarningItem('Your redemption history'),
              if (isRestaurantOwner) ...[
                _buildWarningItem('Your restaurant profile'),
                _buildWarningItem('All your coupons and offers'),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.red.shade700, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This action is permanent and cannot be reversed.',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext); // Close warning dialog
              
              // Show confirmation dialog using root context
              debugPrint('📋 Showing final confirmation dialog...');
              final confirmed = await showDialog<bool>(
                context: rootContext,
                barrierDismissible: false, // Prevent dismissing by tapping outside
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Final Confirmation'),
                  content: const Text(
                    'Are you absolutely sure you want to delete your account?\n\n'
                    'This will permanently delete your account and all associated data. '
                    'This action cannot be undone.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () {
                        debugPrint('🚫 User cancelled deletion');
                        Navigator.pop(dialogContext, false);
                      },
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        debugPrint('✅ Delete Account button clicked - returning true');
                        Navigator.pop(dialogContext, true);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Delete Account'),
                    ),
                  ],
                ),
              );

              // Handle dialog result
              debugPrint('📋 Confirmation dialog returned: $confirmed (type: ${confirmed.runtimeType})');
              
              if (confirmed != true) {
                // User cancelled or dialog was dismissed
                debugPrint('🚫 Deletion cancelled or dismissed');
                return;
              }

              debugPrint('✅ User confirmed deletion - proceeding...');
              
              // Use root context for all subsequent operations
              if (!rootContext.mounted) {
                debugPrint('⚠️ Root context not mounted, aborting');
                return;
              }

              // Show loading indicator using root navigator
              showDialog(
                context: rootContext,
                barrierDismissible: false,
                builder: (loadingContext) => const Center(
                  child: CircularProgressIndicator(),
                ),
              );

              try {
                debugPrint('🗑️ Starting account deletion...');
                await SupabaseService.deleteAccount();
                debugPrint('✅ Account deletion successful');
                
                // Invalidate all saved-related providers to clear cached bookmark states
                // Note: AuthChecker also invalidates, but we do it here too for safety
                // Check if widget is still mounted before using ref
                if (mounted) {
                  debugPrint('🔄 [DELETE] Invalidating saved providers cache...');
                  ref.invalidate(savedCouponsProvider);
                  ref.invalidate(savedRestaurantsProvider);
                  // Invalidate family providers to clear all cached bookmark states
                  ref.invalidate(isCouponSavedProvider);
                  ref.invalidate(isRestaurantSavedProvider);
                  debugPrint('✅ [DELETE] Saved providers cache cleared (including family providers)');
                } else {
                  debugPrint('⚠️ [DELETE] Widget disposed, skipping provider invalidation (AuthChecker will handle it)');
                }
                
                debugPrint('🔄 [DELETE] Current user before wait: ${SupabaseService.currentUser?.id ?? "null"}');
                
                // Wait for auth stream to emit signed-out state
                // Listen to the stream and wait for session to be null
                bool signedOutConfirmed = false;
                try {
                  debugPrint('🔄 [DELETE] Starting to listen to auth stream...');
                  await SupabaseService.authStateChanges
                      .firstWhere(
                        (state) {
                          debugPrint('🔄 [DELETE] Auth stream emitted: session=${state.session?.user.id ?? "null"}');
                          return state.session == null;
                        },
                      )
                      .timeout(const Duration(seconds: 2));
                  signedOutConfirmed = true;
                  debugPrint('✅ [DELETE] Auth stream confirmed signed-out state');
                } catch (e) {
                  debugPrint('⚠️ [DELETE] Timeout waiting for auth stream: $e');
                  debugPrint('🔄 [DELETE] Checking currentUser directly: ${SupabaseService.currentUser?.id ?? "null"}');
                  // Fallback: verify user is null and proceed
                  if (SupabaseService.currentUser == null) {
                    signedOutConfirmed = true;
                    debugPrint('✅ [DELETE] Current user is null, proceeding with navigation');
                  } else {
                    debugPrint('⚠️ [DELETE] User still exists after deletion, waiting longer...');
                    // Use Timer with mounted check for cancellation safety
                    final completer = Completer<void>();
                    final timer = Timer(const Duration(milliseconds: 500), () {
                      if (!completer.isCompleted) {
                        completer.complete();
                      }
                    });
                    await completer.future;
                    timer.cancel();
                    
                    if (!mounted) return; // Exit if widget disposed
                    
                    debugPrint('🔄 [DELETE] Re-checking currentUser: ${SupabaseService.currentUser?.id ?? "null"}');
                    // Check one more time
                    if (SupabaseService.currentUser == null) {
                      signedOutConfirmed = true;
                      debugPrint('✅ [DELETE] Current user is now null after wait');
                    }
                  }
                }
                
                if (!mounted) return; // Exit if widget disposed
                
                // Additional small delay to ensure state propagation
                if (signedOutConfirmed) {
                  debugPrint('🔄 [DELETE] Adding 200ms delay for state propagation...');
                  // Use Timer with mounted check for cancellation safety
                  final completer = Completer<void>();
                  final timer = Timer(const Duration(milliseconds: 200), () {
                    if (!completer.isCompleted) {
                      completer.complete();
                    }
                  });
                  await completer.future;
                  timer.cancel();
                  
                  if (!mounted) return; // Exit if widget disposed
                  
                  debugPrint('🔄 [DELETE] Final currentUser check: ${SupabaseService.currentUser?.id ?? "null"}');
                }
                
                // Clear entire navigation stack and navigate directly to login
                // This avoids AuthChecker loading state issues
                // Use a post-frame callback to ensure navigation happens after current frame
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  debugPrint('🔄 [DELETE] Post-frame callback - navigating to /login');
                  try {
                    final navigator = MyApp.navigatorKey.currentState;
                    if (navigator != null) {
                      navigator.pushNamedAndRemoveUntil(
                        '/login',
                        (route) {
                          debugPrint('🔄 [DELETE] Removing route: ${route.settings.name}');
                          return false; // Remove all previous routes
                        },
                      );
                      debugPrint('✅ [DELETE] Navigation to /login completed');
                      
                      // Show success message after a delay
                      Timer(const Duration(milliseconds: 500), () {
                        final context = MyApp.navigatorKey.currentContext;
                        if (context != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Account deleted successfully'),
                              backgroundColor: Colors.green,
                              duration: Duration(seconds: 3),
                            ),
                          );
                        }
                      });
                    } else {
                      debugPrint('❌ [DELETE] Navigator key currentState is null');
                    }
                  } catch (e) {
                    debugPrint('❌ [DELETE] Navigation error: $e');
                  }
                });
              } catch (e, stackTrace) {
                debugPrint('❌ Account deletion failed: $e');
                debugPrint('Stack trace: $stackTrace');
                
                if (rootContext.mounted) {
                  Navigator.of(rootContext, rootNavigator: true).pop(); // Close loading
                  final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'deleting your account');
                  ScaffoldMessenger.of(rootContext).showSnackBar(
                    SnackBar(
                      content: Text(errorMessage),
                      backgroundColor: Colors.red,
                      duration: const Duration(seconds: 4),
                    ),
                  );
                }
              } finally {
                // Ensure loading dialog is closed even if widget disposed
                if (rootContext.mounted) {
                  Navigator.of(rootContext, rootNavigator: true).pop();
                } else {
                  if (MyApp.navigatorKey.currentState?.canPop() ?? false) {
                    MyApp.navigatorKey.currentState!.pop();
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );
  }

  Widget _buildWarningItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.remove, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }
}

// Full Redemption History Screen
class RedemptionHistoryScreen extends ConsumerStatefulWidget {
  const RedemptionHistoryScreen({super.key});

  @override
  ConsumerState<RedemptionHistoryScreen> createState() => _RedemptionHistoryScreenState();
}

class _RedemptionHistoryScreenState extends ConsumerState<RedemptionHistoryScreen> {
  Future<void> _refreshHistory() async {
    ref.invalidate(redemptionHistoryProvider);
    await Future.delayed(const Duration(milliseconds: 250));
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(redemptionHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Redemption History'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: _refreshHistory,
        child: historyAsync.when(
          data: (redemptions) {
            if (redemptions.isEmpty) {
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height - 200,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.receipt_long,
                          size: 80,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No redemptions yet',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Start redeeming coupons to see your history!',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: redemptions.length,
              itemBuilder: (context, index) {
                final redemption = redemptions[index];
                return _buildRedemptionItem(context, redemption);
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: MediaQuery.of(context).size.height - 200,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 64, color: Colors.red),
                    const SizedBox(height: 16),
                    const Text('Failed to load history'),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _refreshHistory,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRedemptionItem(BuildContext context, CouponRedemption redemption) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.check_circle,
                  color: Colors.green,
                  size: 32,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      redemption.couponTitle ?? 'Coupon Redeemed',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (redemption.restaurantName != null)
                      Row(
                        children: [
                          const Icon(Icons.restaurant, size: 16, color: Colors.grey),
                          const SizedBox(width: 4),
                          Text(
                            redemption.restaurantName!,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.calendar_today, size: 16, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('MMM dd, yyyy').format(redemption.redeemedAt),
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Icon(Icons.access_time, size: 16, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('hh:mm a').format(redemption.redeemedAt),
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green),
                ),
                child: Text(
                  redemption.redemptionMethod.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
