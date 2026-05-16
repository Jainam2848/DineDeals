import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../services/shared/supabase_service.dart';
import '../../../main.dart';
import '../../user/saved/saved_providers.dart';
import 'create_restaurant_screen.dart';
import 'edit_restaurant_screen.dart';
import '../../../utils/error_message_helper.dart';

class RestaurantInfoTab extends ConsumerWidget {
  const RestaurantInfoTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurantAsync = ref.watch(restaurantByOwnerProvider);

    return restaurantAsync.when(
      data: (restaurant) {
        if (restaurant == null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.restaurant_outlined,
                  size: 64,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 16),
                Text(
                  'No restaurant found',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Create your restaurant profile to get started',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.grey.shade600,
                      ),
                ),
                const SizedBox(height: 24),
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text('Start by creating your restaurant',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text('Add details so customers can discover you.',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600])),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.add_business),
                            label: const Text('Create Restaurant'),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (c) => const CreateRestaurantScreen()),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(restaurantByOwnerProvider);
          },
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Restaurant Image
                if (restaurant.imageUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      restaurant.imageUrl!,
                      width: double.infinity,
                      height: 200,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          height: 200,
                          color: Colors.grey.shade300,
                          child: const Icon(Icons.restaurant, size: 64),
                        );
                      },
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    height: 200,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.restaurant, size: 64),
                  ),
                const SizedBox(height: 16),

                // Restaurant Name
                Text(
                  restaurant.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),

                // Description
                if (restaurant.description.isNotEmpty)
                  Text(
                    restaurant.description,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                const SizedBox(height: 16),

                // Details Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InfoRow(
                          icon: Icons.location_on,
                          label: 'Address',
                          value: restaurant.address,
                        ),
                        if (restaurant.phone != null) ...[
                          const Divider(),
                          _InfoRow(
                            icon: Icons.phone,
                            label: 'Phone',
                            value: restaurant.phone!,
                          ),
                        ],
                        if (restaurant.website != null) ...[
                          const Divider(),
                          _InfoRow(
                            icon: Icons.language,
                            label: 'Website',
                            value: restaurant.website!,
                          ),
                        ],
                        if (restaurant.cuisineType != null) ...[
                          const Divider(),
                          _InfoRow(
                            icon: Icons.restaurant_menu,
                            label: 'Cuisine',
                            value: restaurant.cuisineType!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Edit Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => EditRestaurantScreen(restaurant: restaurant),
                        ),
                      );
                    },
                    icon: const Icon(Icons.edit),
                    label: const Text('Edit Restaurant Info'),
                  ),
                ),
                const SizedBox(height: 24),
                
                // Danger Zone
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, 
                            color: Colors.red.shade700, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'Danger Zone',
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Deleting your account will permanently remove:',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildWarningItem('Your restaurant profile'),
                      _buildWarningItem('All your coupons and offers'),
                      _buildWarningItem('All your account data'),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _showDeleteAccountDialog(context, ref),
                          icon: Icon(Icons.delete_forever, 
                            color: Colors.red.shade700, size: 20),
                          label: Text(
                            'Delete Account',
                            style: TextStyle(color: Colors.red.shade700),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.red.shade300, width: 1.5),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Text('Error loading restaurant: $error'),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade600),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.grey.shade600,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

void _showDeleteAccountDialog(BuildContext context, WidgetRef ref) {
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
            _buildWarningItem('Your restaurant profile'),
            _buildWarningItem('All your coupons and offers'),
            _buildWarningItem('Your account and profile information'),
            _buildWarningItem('All saved data and history'),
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
            
            // Show final confirmation dialog using root navigator
            debugPrint('📋 Showing final confirmation dialog (restaurant)...');
            final confirmed = await showDialog<bool>(
              context: rootContext,
              barrierDismissible: false, // Prevent dismissing by tapping outside
              builder: (dialogContext) => AlertDialog(
                title: const Text('Final Confirmation'),
                content: const Text(
                  'Are you absolutely sure you want to delete your account?\n\n'
                  'This will permanently delete your restaurant, all coupons, and all account data. '
                  'This action cannot be undone.',
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      debugPrint('🚫 User cancelled deletion (restaurant)');
                      Navigator.pop(dialogContext, false);
                    },
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      debugPrint('✅ Delete Account button clicked (restaurant) - returning true');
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
              debugPrint('🚫 Deletion cancelled or dismissed (restaurant)');
              return;
            }

            debugPrint('✅ User confirmed deletion (restaurant) - proceeding...');
            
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
              debugPrint('🗑️ Starting account deletion (restaurant)...');
              await SupabaseService.deleteAccount();
              debugPrint('✅ Account deletion successful');
              
              // Invalidate all saved-related providers to clear cached bookmark states
              // Note: AuthChecker also invalidates, but we do it here too for safety
              // Since this is a ConsumerWidget, we need to check if context is mounted
              // We can't check 'mounted' here, so we'll wrap it in a try-catch
              try {
                debugPrint('🔄 [DELETE] Invalidating saved providers cache...');
                ref.invalidate(savedCouponsProvider);
                ref.invalidate(savedRestaurantsProvider);
                // Invalidate family providers to clear all cached bookmark states
                ref.invalidate(isCouponSavedProvider);
                ref.invalidate(isRestaurantSavedProvider);
                debugPrint('✅ [DELETE] Saved providers cache cleared (including family providers)');
              } catch (e) {
                debugPrint('⚠️ [DELETE] Could not invalidate providers (widget may be disposed): $e');
                debugPrint('   AuthChecker will handle provider invalidation');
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
                  // Use Timer with context check for cancellation safety
                  final completer = Completer<void>();
                  final timer = Timer(const Duration(milliseconds: 500), () {
                    if (!completer.isCompleted) {
                      completer.complete();
                    }
                  });
                  await completer.future;
                  timer.cancel();
                  
                  // Check if context is still valid
                  if (!context.mounted) return;
                  
                  debugPrint('🔄 [DELETE] Re-checking currentUser: ${SupabaseService.currentUser?.id ?? "null"}');
                  // Check one more time
                  if (SupabaseService.currentUser == null) {
                    signedOutConfirmed = true;
                    debugPrint('✅ [DELETE] Current user is now null after wait');
                  }
                }
              }
              
              if (!context.mounted) return; // Exit if context disposed
              
              // Additional small delay to ensure state propagation
              if (signedOutConfirmed) {
                debugPrint('🔄 [DELETE] Adding 200ms delay for state propagation...');
                // Use Timer with context check for cancellation safety
                final completer = Completer<void>();
                final timer = Timer(const Duration(milliseconds: 200), () {
                  if (!completer.isCompleted) {
                    completer.complete();
                  }
                });
                await completer.future;
                timer.cancel();
                
                if (!context.mounted) return; // Exit if context disposed
                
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
              // Close loading dialog regardless of mount state
              if (rootContext.mounted) {
                Navigator.of(rootContext, rootNavigator: true).pop();
              } else if (MyApp.navigatorKey.currentState?.canPop() ?? false) {
                MyApp.navigatorKey.currentState!.pop();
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

