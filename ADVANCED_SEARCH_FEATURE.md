# Advanced Search & Filters Feature

## Overview
Complete advanced search and filtering system for coupons and restaurants with comprehensive filter options, search history, and intuitive UI.

## 🎯 Features Implemented

### 1. Search Filters Model (`lib/models/search_filters.dart`)
- **SortOption enum** with 9 sorting options:
  - Relevance
  - Distance (Nearest/Farthest)
  - Discount (Highest/Lowest)
  - Rating (Highest/Lowest)
  - Newest First
  - Most Popular
  - Each with icon and display label

- **PriceLevel enum** with 4 levels:
  - Budget ($)
  - Moderate ($$)
  - Expensive ($$$)
  - Fine Dining ($$$$)

- **SearchFilters class** with criteria:
  - Text search query
  - Cuisine multi-select
  - Discount range (0-100%)
  - Maximum distance (up to 50km)
  - Minimum rating (0-5 stars)
  - Price levels
  - Open now toggle
  - Show expired toggle
  - Sort option

- **Helper methods**:
  - `hasActiveFilters` - Check if any filters are active
  - `activeFilterCount` - Count active filters
  - `getFilterSummary()` - Get text summary
  - `clearAll()` - Reset all filters

- **SearchHistory class**:
  - Stores recent searches with timestamp and result count
  - JSON serialization support

### 2. Advanced Search Service (`lib/services/advanced_search_service.dart`)
- **searchCoupons()** - Apply all filters to coupons:
  - Text search (title, description, restaurant name)
  - Discount filtering (percent/fixed conversion)
  - Exclude expired coupons option
  - Restaurant criteria filtering (cuisines, rating, price, distance, open now)
  - Comprehensive sorting

- **searchRestaurants()** - Apply all filters to restaurants:
  - Text search
  - Cuisine filtering
  - Rating filtering
  - Price level filtering
  - Distance calculation using Geolocator
  - Open now status
  - Multiple sort options

- **getAvailableCuisines()** - Dynamic cuisine list from database

### 3. Search History Service (`lib/services/search_history_service.dart`)
- **SharedPreferences integration** for persistent storage
- **saveSearch()** - Store search with result count
- **getHistory()** - Retrieve all search history
- **deleteHistoryItem()** - Remove specific search
- **clearHistory()** - Delete all history
- **getPopularSearches()** - Most frequent searches
- **getRecentSearches()** - Latest unique queries
- Max 20 history items with automatic cleanup

### 4. Search Providers (`lib/core/search_providers.dart`)
- **advancedSearchServiceProvider** - Service instance
- **searchHistoryServiceProvider** - History service instance
- **searchFiltersProvider** - Current filter state
- **searchQueryProvider** - Search text
- **userLocationProvider** - GPS location for distance
- **activeSearchTabProvider** - Coupons/Restaurants tab
- **searchCouponsResultsProvider** - Filtered coupon results
- **searchRestaurantsResultsProvider** - Filtered restaurant results
- **searchHistoryProvider** - Search history list
- **recentSearchesProvider** - Recent search queries
- **popularSearchesProvider** - Popular search queries
- **availableCuisinesProvider** - Dynamic cuisine list
- **showFiltersProvider** - Filter sheet visibility

### 5. Filter Bottom Sheet (`lib/widgets/filter_bottom_sheet.dart`)
- **Draggable scrollable sheet** (90% initial size)
- **Cuisine chips** - Multi-select with available cuisines from database
- **Discount range slider** - 0-100% with divisions
- **Distance slider** - 1-50km with current value display
- **Rating filter** - Interactive star selection (1-5)
- **Price level chips** - Multi-select Budget/Moderate/Expensive/Fine Dining
- **Sort dropdown** - All 9 sorting options with icons
- **Open Now toggle** - Switch with description
- **Show Expired toggle** - Include/exclude expired coupons
- **Active filter count** in header
- **Clear All button** - Reset all filters
- **Apply button** - Return filters to search screen

### 6. Advanced Search Screen (`lib/features/search/advanced_search_screen.dart`)
- **Search bar** with:
  - Search input
  - Clear button
  - Filter button with badge showing active filter count
  
- **Active filter chips** (horizontal scrollable):
  - Each cuisine shown as chip
  - Discount range chip
  - Distance chip
  - Rating chip
  - Price level chips
  - Open Now chip
  - Removable with X button

- **Tab controller** - Switch between Coupons and Restaurants

- **Search results**:
  - Pull-to-refresh support
  - Coupon cards with tap navigation
  - Restaurant cards with images, ratings, price, open status
  - Empty state with icon and message
  - Error state with description

- **Search history** (when no query):
  - List of recent searches
  - Result count and time ago
  - Tap to reapply search
  - Delete individual items
  - Empty state for first-time users

- **Custom restaurant card** component integrated

## 📁 Files Created/Modified

### New Files:
1. `lib/models/search_filters.dart` (220 lines)
2. `lib/services/advanced_search_service.dart` (280 lines)
3. `lib/services/search_history_service.dart` (140 lines)
4. `lib/core/search_providers.dart` (80 lines)
5. `lib/widgets/filter_bottom_sheet.dart` (430 lines)
6. `lib/features/search/advanced_search_screen.dart` (540 lines)

**Total:** ~1,690 lines of production code

## 🔧 Technical Implementation

### Architecture:
- **Riverpod** for state management
- **Repository pattern** for data access
- **Service layer** for business logic
- **SharedPreferences** for local storage
- **Geolocator** for distance calculations

### Key Features:
- Real-time filter updates
- Persistent search history
- Distance-based filtering
- Multi-criteria search
- Responsive UI with loading states
- Error handling
- Pull-to-refresh
- Empty states

## 🚀 Usage

### Navigate to Advanced Search:
```dart
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (context) => const AdvancedSearchScreen(),
  ),
);
```

### Apply Filters Programmatically:
```dart
ref.read(searchFiltersProvider.notifier).state = SearchFilters(
  cuisines: ['Italian', 'Chinese'],
  minDiscount: 20,
  maxDistance: 10,
  minRating: 4.0,
  priceLevels: [PriceLevel.moderate],
  openNow: true,
  sortBy: SortOption.discountDesc,
);
```

### Access Search Results:
```dart
final coupons = ref.watch(searchCouponsResultsProvider(filters));
final restaurants = ref.watch(searchRestaurantsResultsProvider(filters));
```

### Manage Search History:
```dart
// Save search
await ref.read(searchHistoryServiceProvider).saveSearch(
  query: 'pizza',
  resultCount: 15,
);

// Get history
final history = await ref.read(searchHistoryServiceProvider).getHistory();

// Clear history
await ref.read(searchHistoryServiceProvider).clearHistory();
```

## 🎨 UI Components

### Filter Bottom Sheet:
- Draggable handle
- Section titles
- Multi-select chips
- Range sliders with labels
- Interactive star rating
- Dropdown menu
- Toggle switches
- Action buttons

### Search Screen:
- Material search bar
- Chip row with filters
- TabBarView
- RefreshIndicator
- ListView builders
- Empty/Error states

### Restaurant Card:
- Network image with error handling
- Restaurant name and cuisine
- Star rating with count
- Price range display
- Open Now indicator

## 📊 Filter Capabilities

### Coupons:
- Text search: title, description, restaurant name
- Discount: 0-100% range
- Distance: 1-50km from user
- Rating: Restaurant rating 0-5 stars
- Price: Restaurant price level
- Open Now: Restaurant currently open
- Show Expired: Include/exclude expired
- Sort: 9 options

### Restaurants:
- Text search: name, description
- Cuisines: Multi-select
- Rating: 0-5 stars
- Price: $, $$, $$$, $$$$
- Distance: 1-50km from user
- Open Now: Currently open
- Sort: Distance, Rating, Popular

## 🔍 Search History Features

- **Automatic saving** after each search
- **Result count** tracking
- **Time ago** display (e.g., "2h ago")
- **Tap to reapply** previous search
- **Delete individual** items
- **Maximum 20 items** with auto-cleanup
- **Persistent storage** across app restarts

## 🎯 Next Steps

To integrate into your app:

1. **Add to navigation:**
   ```dart
   // In home screen or navigation drawer
   IconButton(
     icon: const Icon(Icons.search),
     onPressed: () {
       Navigator.push(
         context,
         MaterialPageRoute(
           builder: (context) => const AdvancedSearchScreen(),
         ),
       );
     },
   )
   ```

2. **Initialize location** (in main or home screen):
   ```dart
   // Get user location for distance filtering
   final position = await Geolocator.getCurrentPosition();
   ref.read(userLocationProvider.notifier).state = position;
   ```

3. **Replace existing search** (optional):
   - Update existing search screen to use new providers
   - Or keep both simple and advanced search

## ✅ Testing Checklist

- [ ] Text search works for coupons and restaurants
- [ ] All filter types apply correctly
- [ ] Filter combinations work together
- [ ] Distance filtering uses GPS location
- [ ] Sort options change result order
- [ ] Search history persists
- [ ] Delete history items works
- [ ] Clear All resets filters
- [ ] Active filter chips are removable
- [ ] Pull-to-refresh updates results
- [ ] Empty states display correctly
- [ ] Error states display correctly
- [ ] Navigation to details screens works
- [ ] Filter bottom sheet is draggable
- [ ] All toggles and sliders respond

## 🎉 Feature Complete!

The Advanced Search & Filters feature is now complete with:
- ✅ Comprehensive filtering options
- ✅ Search history with persistence
- ✅ Intuitive filter UI
- ✅ Distance-based searching
- ✅ Multiple sort options
- ✅ Responsive design
- ✅ Error handling
- ✅ Empty states
- ✅ Pull-to-refresh
- ✅ Professional UI/UX

This is the final major feature completing your Restaurant Coupons app! 🎊
