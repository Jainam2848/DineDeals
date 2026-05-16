import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import '../../../models/restaurant.dart';
import '../../../../services/shared/supabase_service.dart';
import '../../../../widgets/user/coupon_card.dart';
import '../saved/saved_providers.dart';
import '../../../utils/error_message_helper.dart';
import '../../../../core/providers.dart';

class RestaurantDetailsScreen extends ConsumerStatefulWidget {
  final String restaurantId;

  const RestaurantDetailsScreen({
    super.key,
    required this.restaurantId,
  });

  @override
  ConsumerState<RestaurantDetailsScreen> createState() => _RestaurantDetailsScreenState();
}

class _RestaurantDetailsScreenState extends ConsumerState<RestaurantDetailsScreen> 
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  
  // Dio instance for HTTP requests
  final _dio = Dio();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final restaurantAsync = ref.watch(restaurantByIdProvider(widget.restaurantId));

    return Scaffold(
      body: restaurantAsync.when(
        data: (restaurant) {
          if (restaurant == null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  const Text('Restaurant not found'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      if (!mounted) return;
                      Navigator.pop(context);
                    },
                    child: const Text('Go Back'),
                  ),
                ],
              ),
            );
          }
          return _buildContent(context, restaurant);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              const Text('Failed to load restaurant'),
              const SizedBox(height: 8),
              Text(
                ErrorMessageHelper.getUserFriendlyMessage(error, 'loading restaurant'),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (!mounted) return;
                  Navigator.pop(context);
                },
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, Restaurant restaurant) {
    final isSavedAsync = ref.watch(isRestaurantSavedProvider(restaurant.id));
    final isSaved = isSavedAsync.value ?? false;
    
    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        _buildAppBar(context, restaurant, isSaved),
      ],
      body: Column(
        children: [
          _buildTabBar(context),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(restaurant),
                _buildCouponsTab(),
                _buildMenuTab(restaurant),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // App Bar with Image
  Widget _buildAppBar(BuildContext context, Restaurant restaurant, bool isSaved) {
    return SliverAppBar(
      expandedHeight: 300,
      pinned: true,
      flexibleSpace: FlexibleSpaceBar(
        title: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  restaurant.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (restaurant.verified) ...[
                const SizedBox(width: 4),
                const Icon(Icons.verified, color: Colors.blue, size: 16),
              ],
            ],
          ),
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            restaurant.imageUrl != null
                ? CachedNetworkImage(
                    imageUrl: restaurant.imageUrl!,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      color: Colors.grey.shade200,
                      child: const Center(child: CircularProgressIndicator()),
                    ),
                    errorWidget: (context, url, error) => Container(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                      child: Icon(
                        Icons.restaurant,
                        size: 100,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  )
                : Container(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    child: Icon(
                      Icons.restaurant,
                      size: 100,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
            // Gradient overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.7),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.share),
          onPressed: () => _shareRestaurant(restaurant),
        ),
        IconButton(
          icon: Icon(
            isSaved ? Icons.bookmark : Icons.bookmark_border,
            color: isSaved ? Colors.amber : null,
          ),
          onPressed: () => _toggleFavorite(restaurant, isSaved),
        ),
      ],
    );
  }

  // Tab Bar
  Widget _buildTabBar(BuildContext context) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: TabBar(
        controller: _tabController,
        labelColor: Theme.of(context).colorScheme.primary,
        unselectedLabelColor: Colors.grey,
        indicatorColor: Theme.of(context).colorScheme.primary,
        tabs: const [
          Tab(text: 'Overview'),
          Tab(text: 'Coupons'),
          Tab(text: 'Menu'),
        ],
      ),
    );
  }

  // ============================================
  // MENU DETECTION FUNCTIONS (Parallel Checking)
  // ============================================

  /// Checks if a URL exists using HEAD request (fast, no body download)
  Future<bool> _checkUrlExists(String url) async {
    try {
      final response = await _dio.head(
        url,
        options: Options(
          followRedirects: true,
          validateStatus: (status) => status! < 500, // Accept redirects
        ),
      ).timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          throw DioException(
            requestOptions: RequestOptions(path: url),
            type: DioExceptionType.connectionTimeout,
          );
        },
      );
      
      // Consider 200-399 as valid (200 OK, 301/302 redirects)
      return response.statusCode != null && 
             response.statusCode! >= 200 && 
             response.statusCode! < 400;
    } catch (e) {
      // Timeout, network error, or 404 - URL doesn't exist
      return false;
    }
  }

  /// Finds menu URL using parallel checks (FAST!)
  /// Returns the first valid menu URL found, or null if none found
  Future<String?> _findMenuUrl(String website) async {
    // Ensure website has protocol
    String baseUrl = website;
    if (!baseUrl.startsWith('http://') && !baseUrl.startsWith('https://')) {
      baseUrl = 'https://$baseUrl';
    }
    
    // Remove trailing slash
    baseUrl = baseUrl.replaceAll(RegExp(r'/$'), '');
    
    // Common menu paths (ordered by likelihood)
    final menuPaths = [
      '/menu',
      '/food',
      '/dining',
      '/food-menu',
      '/our-menu',
      '/menu-items',
      '/menus',
    ];
    
    // Check all paths in parallel (FAST!)
    final futures = menuPaths.map((path) async {
      final testUrl = '$baseUrl$path';
      final exists = await _checkUrlExists(testUrl);
      return exists ? testUrl : null;
    });
    
    final results = await Future.wait(futures);
    
    // Check if widget is still mounted before processing results
    if (!mounted) return null;
    
    // Return first valid URL found
    for (final result in results) {
      if (result != null) return result;
    }
    
    // None found, return null (will fallback to main website)
    return null;
  }

  /// Opens menu with smart detection and fallback to main website
  Future<void> _openMenu(String website) async {
    if (website.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Restaurant website not available'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    // Show loading indicator
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              SizedBox(width: 12),
              Text('Finding menu...'),
            ],
          ),
          duration: const Duration(seconds: 3),
          backgroundColor: Colors.blue.shade700,
        ),
      );
    }

    try {
      // Find best menu URL using parallel checking
      final menuUrl = await _findMenuUrl(website);
      
      // Determine final URL to open (fallback to main website if no menu found)
      final urlToOpen = menuUrl ?? website;
      
      // Ensure URL has protocol
      String finalUrl = urlToOpen;
      if (!finalUrl.startsWith('http://') && !finalUrl.startsWith('https://')) {
        finalUrl = 'https://$finalUrl';
      }
      
      final uri = Uri.parse(finalUrl);
      
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        
        // Hide loading and show success
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          if (menuUrl != null) {
            // Menu page found
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text('Opening menu...'),
                  ],
                ),
                duration: Duration(seconds: 1),
                backgroundColor: Colors.green,
              ),
            );
          } else {
            // Fallback to main website
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text('Opening website...'),
                  ],
                ),
                duration: Duration(seconds: 1),
                backgroundColor: Colors.blue,
              ),
            );
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not open website'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      // Error during check, fallback to main website
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        
        try {
          final fallbackUrl = website.startsWith('http') ? website : 'https://$website';
          final fallbackUri = Uri.parse(fallbackUrl);
          
          if (await canLaunchUrl(fallbackUri)) {
            await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Opening website...'),
                duration: Duration(seconds: 1),
                backgroundColor: Colors.blue,
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Could not open $website'),
                backgroundColor: Colors.red,
              ),
            );
          }
        } catch (fallbackError) {
          final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(fallbackError, 'loading restaurant image');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  // Overview Tab
  Widget _buildOverviewTab(Restaurant restaurant) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cuisine Types
          if (restaurant.cuisineTypes != null && restaurant.cuisineTypes!.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: restaurant.cuisineTypes!.take(3).map((cuisine) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    cuisine,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              }).toList(),
            ),
          if (restaurant.cuisineTypes != null && restaurant.cuisineTypes!.isNotEmpty)
            const SizedBox(height: 24),

          // Description
          Text(
            'About',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 12),
          Text(
            restaurant.description,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 24),

          // Contact Information
          _buildSection(
            context,
            'Contact Information',
            Icons.contact_page,
            Column(
              children: [
                if (restaurant.phone != null)
                  _buildContactItem(
                    context,
                    Icons.phone,
                    'Phone',
                    restaurant.phone!,
                    () => _makePhoneCall(restaurant.phone!),
                  ),
                if (restaurant.website != null)
                  _buildContactItem(
                    context,
                    Icons.language,
                    'Website',
                    restaurant.website!,
                    () => _openWebsite(restaurant.website!),
                  ),
                _buildContactItem(
                  context,
                  Icons.location_on,
                  'Address',
                  restaurant.address,
                  () => _openMaps(restaurant.lat, restaurant.lon, restaurant.address),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),


          // Hours (Mock data - add hours field to model later)
          _buildSection(
            context,
            'Hours',
            Icons.access_time,
            Column(
              children: [
                _buildHourItem('Monday', '11:00 AM - 10:00 PM', true),
                _buildHourItem('Tuesday', '11:00 AM - 10:00 PM', false),
                _buildHourItem('Wednesday', '11:00 AM - 10:00 PM', false),
                _buildHourItem('Thursday', '11:00 AM - 10:00 PM', false),
                _buildHourItem('Friday', '11:00 AM - 11:00 PM', false),
                _buildHourItem('Saturday', '10:00 AM - 11:00 PM', false),
                _buildHourItem('Sunday', '10:00 AM - 9:00 PM', false),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Coupons Tab
  Widget _buildCouponsTab() {
    final displayItemsAsync = ref.watch(restaurantCouponsProvider(widget.restaurantId));

    return displayItemsAsync.when(
      data: (displayItems) {
        if (displayItems.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.local_offer_outlined,
                  size: 64,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 16),
                Text(
                  'No Coupons Available',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Check back later for new deals!',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: displayItems.length,
          itemBuilder: (context, index) {
            final displayItem = displayItems[index];
            return CouponCard(displayItem: displayItem);
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            const Text('Failed to load coupons'),
          ],
        ),
      ),
    );
  }

  // Menu Tab
  Widget _buildMenuTab(Restaurant restaurant) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // View Menu Button
          if (restaurant.website != null)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary,
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _openMenu(restaurant.website!),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 24),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.restaurant_menu,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'View Menu',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Browse our delicious offerings',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        const Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.white,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (restaurant.website == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.restaurant_menu_outlined,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Menu Not Available',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Website information is required to view the menu',
                      style: TextStyle(color: Colors.grey.shade600),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }


  // Helper Widgets
  Widget _buildSection(BuildContext context, String title, IconData icon, Widget content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        content,
      ],
    );
  }

  Widget _buildContactItem(
    BuildContext context,
    IconData icon,
    String label,
    String value,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }

  Widget _buildHourItem(String day, String hours, bool isToday) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            day,
            style: TextStyle(
              fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
              color: isToday ? Theme.of(context).colorScheme.primary : Colors.black,
            ),
          ),
          Text(
            hours,
            style: TextStyle(
              fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
              color: isToday ? Theme.of(context).colorScheme.primary : Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }



  // Actions
  Future<void> _makePhoneCall(String phoneNumber) async {
    final uri = Uri.parse('tel:$phoneNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not launch phone call to $phoneNumber')),
        );
      }
    }
  }

  Future<void> _openWebsite(String website) async {
    Uri uri;
    if (website.startsWith('http://') || website.startsWith('https://')) {
      uri = Uri.parse(website);
    } else {
      uri = Uri.parse('https://$website');
    }

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open $website')),
        );
      }
    }
  }

  Future<void> _openMaps(double? lat, double? lon, String address) async {
    // Check if coordinates are available
    if (lat == null || lon == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location coordinates not available')),
        );
      }
      return;
    }

    // Try Google Maps first
    final googleMapsUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lon',
    );

    if (await canLaunchUrl(googleMapsUri)) {
      await launchUrl(googleMapsUri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open maps')),
        );
      }
    }
  }

  void _shareRestaurant(Restaurant restaurant) {
    // TODO: Implement share functionality
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Share functionality coming soon!')),
    );
  }

  Future<void> _toggleFavorite(Restaurant restaurant, bool isSaved) async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please login to save restaurants')),
      );
      return;
    }

    try {
      if (isSaved) {
        // Unsave
        await SupabaseService.client
            .from('saved_restaurants')
            .delete()
            .eq('user_id', userId)
            .eq('restaurant_id', restaurant.id);

        if (mounted) {
          ref.invalidate(isRestaurantSavedProvider(restaurant.id));
          ref.invalidate(savedRestaurantsProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Restaurant removed from saved')),
          );
        }
      } else {
        // Save
        await SupabaseService.client.from('saved_restaurants').insert({
          'user_id': userId,
          'restaurant_id': restaurant.id,
        });

        if (mounted) {
          ref.invalidate(isRestaurantSavedProvider(restaurant.id));
          ref.invalidate(savedRestaurantsProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Restaurant saved!'),
              action: SnackBarAction(
                label: 'View',
                onPressed: () {},
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'saving restaurant');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage)),
        );
      }
    }
  }
}

