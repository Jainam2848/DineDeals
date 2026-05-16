# Advanced Search Integration Guide

## ✅ Integration Complete!

The Advanced Search & Filters feature has been successfully integrated into your Restaurant Coupons app!

## 🎉 What's Been Added

### 1. **Navigation Updated**
- The search button in your `HomeScreen` now navigates to `AdvancedSearchScreen`
- Location: `lib/features/home/home_screen.dart`

### 2. **Dependencies Added**
- `shared_preferences: ^2.3.3` - For persistent search history storage
- Already in `pubspec.yaml` ✅

### 3. **Files Already in Place**
All advanced search feature files are already implemented:

- ✅ `lib/models/search_filters.dart` - Filter models and enums
- ✅ `lib/services/advanced_search_service.dart` - Search logic
- ✅ `lib/services/search_history_service.dart` - History persistence
- ✅ `lib/core/search_providers.dart` - Riverpod providers
- ✅ `lib/widgets/filter_bottom_sheet.dart` - Filter UI
- ✅ `lib/features/search/advanced_search_screen.dart` - Main search screen

## 🚀 How to Use

### For Users:

1. **Open Advanced Search**
   - Tap the search icon (🔍) in the top app bar
   - You'll see the Advanced Search screen

2. **Search with Text**
   - Type in the search bar to find coupons or restaurants
   - Searches across titles, descriptions, and restaurant names

3. **Apply Filters**
   - Tap the filter button (with badge showing active filter count)
   - Filter bottom sheet opens with options:
     - **Cuisines**: Select multiple cuisine types
     - **Discount Range**: Slide from 0-100%
     - **Distance**: Set maximum distance (1-50km)
     - **Rating**: Select minimum star rating
     - **Price Levels**: Choose $, $$, $$$, or $$$$
     - **Open Now**: Only show currently open restaurants
     - **Show Expired**: Include or exclude expired coupons
     - **Sort By**: 9 sorting options (relevance, distance, discount, rating, etc.)

4. **View Active Filters**
   - Active filters appear as chips below the search bar
   - Tap the X on any chip to remove that filter
   - Tap "Clear All" in the filter sheet to reset everything

5. **Switch Tabs**
   - Toggle between **Coupons** and **Restaurants** tabs
   - Each tab applies the same filters to its content

6. **Search History**
   - Recent searches appear when search bar is empty
   - Tap any history item to reapply that search
   - Swipe or tap delete icon to remove individual items

### For Developers:

#### Initialize User Location (Recommended)

Add this to your home screen or app initialization:

```dart
import 'package:geolocator/geolocator.dart';

// In your home screen or main app
Future<void> _initLocation() async {
  try {
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }
    
    final position = await Geolocator.getCurrentPosition();
    ref.read(userLocationProvider.notifier).state = position;
  } catch (e) {
    print('Error getting location: $e');
  }
}

@override
void initState() {
  super.initState();
  _initLocation();
}
```

#### Programmatically Set Filters

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/search_filters.dart';
import '../core/search_providers.dart';

// Set specific filters
ref.read(searchFiltersProvider.notifier).state = SearchFilters(
  searchQuery: 'pizza',
  cuisines: ['Italian', 'American'],
  minDiscount: 20,
  maxDistance: 10,
  minRating: 4.0,
  priceLevels: [PriceLevel.moderate, PriceLevel.expensive],
  openNow: true,
  sortBy: SortOption.discountDesc,
);
```

#### Access Search Results

```dart
// In your widget
final filters = ref.watch(searchFiltersProvider);
final couponsAsync = ref.watch(searchCouponsResultsProvider(filters));
final restaurantsAsync = ref.watch(searchRestaurantsResultsProvider(filters));

// Handle results
couponsAsync.when(
  data: (coupons) => ListView.builder(
    itemCount: coupons.length,
    itemBuilder: (context, index) => CouponCard(coupon: coupons[index]),
  ),
  loading: () => const CircularProgressIndicator(),
  error: (error, stack) => Text('Error: $error'),
);
```

#### Manage Search History

```dart
final historyService = ref.read(searchHistoryServiceProvider);

// Save a search
await historyService.saveSearch(
  query: 'sushi restaurant',
  resultCount: 15,
);

// Get history
final history = await historyService.getHistory();

// Get recent searches (last 5)
final recentSearches = await historyService.getRecentSearches(limit: 5);

// Get popular searches
final popularSearches = await historyService.getPopularSearches(limit: 5);

// Clear all history
await historyService.clearHistory();
```

## 🎨 Features Included

### Sort Options
1. **Relevance** - Default, best match to search query
2. **Nearest First** - Closest restaurants/coupons
3. **Farthest First** - Most distant
4. **Highest Discount** - Best deals first
5. **Lowest Discount** - Smallest discounts first
6. **Highest Rated** - Top-rated restaurants
7. **Lowest Rated** - Lower-rated restaurants
8. **Newest First** - Recently added
9. **Most Popular** - Most redeemed/viewed

### Filter Types
- **Text Search**: Full-text search across multiple fields
- **Cuisines**: Multi-select from available cuisines
- **Discount Range**: 0-100% slider
- **Distance**: 1-50km radius from user location
- **Rating**: 0-5 stars minimum rating
- **Price Levels**: Budget ($) to Fine Dining ($$$$)
- **Open Now**: Filter by current business hours
- **Show Expired**: Include/exclude expired coupons

### Search History
- **Persistent Storage**: Saved across app restarts
- **Max 20 Items**: Automatically cleans up old searches
- **Result Count**: Shows how many results each search found
- **Time Ago**: Displays when search was performed
- **Quick Reapply**: Tap to rerun previous search
- **Individual Delete**: Remove specific history items

## 📱 UI Components

### Search Bar
- Clear text button
- Filter button with badge (shows active filter count)
- Real-time search as you type

### Filter Chips
- Horizontal scrollable row
- Shows active filters
- Tap X to remove individual filter
- Auto-updates when filters change

### Filter Bottom Sheet
- Draggable scrollable (50-95% screen height)
- Organized sections with clear labels
- Visual feedback for selections
- Clear All button
- Apply button to confirm changes

### Search Results
- Pull-to-refresh support
- Loading states
- Empty states with helpful messages
- Error states with retry options
- Smooth navigation to details

## 🔧 Customization

### Change Default Filter Values

Edit `lib/models/search_filters.dart`:

```dart
class SearchFilters {
  // Change defaults here
  final double maxDistance; // Default: 50.0
  final double minDiscount; // Default: 0.0
  final bool showExpired; // Default: false
  // ...
}
```

### Add More Sort Options

Edit the `SortOption` enum in `lib/models/search_filters.dart`:

```dart
enum SortOption {
  relevance('Relevance', Icons.sort),
  // Add your custom sort option
  yourOption('Your Label', Icons.your_icon),
  // ...
}
```

Then implement the sort logic in `lib/services/advanced_search_service.dart`:

```dart
List<Coupon> _sortCoupons(
  List<Coupon> coupons,
  SortOption sortBy,
  Position? userLocation,
) {
  switch (sortBy) {
    case SortOption.yourOption:
      // Your custom sorting logic
      return coupons..sort((a, b) => /* your comparison */);
    // ...
  }
}
```

### Customize Available Cuisines

The cuisines are loaded dynamically from your database. To customize:

1. **From Database**: The service automatically fetches unique cuisines from restaurants
2. **Hardcoded**: Edit `getAvailableCuisines()` in `advanced_search_service.dart`

```dart
Future<List<String>> getAvailableCuisines() async {
  // Option 1: From database (current implementation)
  // ...
  
  // Option 2: Hardcoded list
  return [
    'Italian',
    'Chinese',
    'Japanese',
    'Mexican',
    'Indian',
    'American',
    'Thai',
    'French',
    'Korean',
    'Mediterranean',
  ];
}
```

## 🐛 Troubleshooting

### Location Not Working
- Check permissions in AndroidManifest.xml and Info.plist
- Ensure GPS is enabled on device
- Initialize location provider early in app lifecycle

### Empty Cuisine List
- Ensure restaurants have `cuisineTypes` populated in database
- Check `getAvailableCuisines()` implementation
- Verify Supabase connection

### Search History Not Persisting
- Verify `shared_preferences` is in pubspec.yaml
- Check for errors in console
- Ensure proper initialization of SearchHistoryService

### Filters Not Applying
- Check that providers are properly watched with `ref.watch()`
- Verify filter values are being updated in state
- Use Flutter DevTools to inspect provider state

## 📊 Performance Tips

1. **Limit Initial Data**: Only fetch what you need
   ```dart
   final allCoupons = await _couponRepo.fetchCoupons(limit: 500);
   ```

2. **Debounce Text Search**: Add delay to avoid too many searches
   ```dart
   Timer? _debounce;
   void _onSearchChanged(String query) {
     if (_debounce?.isActive ?? false) _debounce!.cancel();
     _debounce = Timer(const Duration(milliseconds: 500), () {
       // Perform search
     });
   }
   ```

3. **Cache Results**: Use `keepAlive: true` in providers for frequently accessed data

4. **Lazy Load**: Load restaurant details only when needed

## ✅ Testing Checklist

- [ ] Search button opens advanced search screen
- [ ] Text search finds matching coupons/restaurants
- [ ] All filter types work correctly
- [ ] Filter combinations apply together
- [ ] Sort options change result order
- [ ] Distance filtering uses user location
- [ ] Search history saves and loads
- [ ] History items can be deleted
- [ ] Filter chips are removable
- [ ] Pull-to-refresh updates results
- [ ] Tab switching works
- [ ] Navigation to details screens
- [ ] Empty states display
- [ ] Error states display
- [ ] Loading states show

## 🎊 You're All Set!

The Advanced Search & Filters feature is now fully integrated into your app. Users can:
- 🔍 Search coupons and restaurants with text
- 🎯 Apply multiple filters simultaneously
- 📍 Find nearby deals with location filtering
- ⭐ Filter by ratings and price levels
- 📅 Include or exclude expired coupons
- 📊 Sort results 9 different ways
- 🕐 Access search history
- 🎨 Enjoy a smooth, intuitive UI

Enjoy your enhanced search experience! 🚀
