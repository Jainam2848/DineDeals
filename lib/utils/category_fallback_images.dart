/// Utility class for getting category-based fallback images
/// 
/// When a restaurant hasn't uploaded a cover image, we use category-based
/// placeholder images to maintain visual appeal.
class CategoryFallbackImages {
  /// Map of cuisine types/categories to asset image paths
  static const Map<String, String> _categoryImages = {
    // Asian cuisines
    'Asian': 'assets/images/categories/asian.jpg',
    'Chinese': 'assets/images/categories/asian.jpg',
    'Japanese': 'assets/images/categories/asian.jpg',
    'Thai': 'assets/images/categories/asian.jpg',
    'Indian': 'assets/images/categories/asian.jpg',
    'Korean': 'assets/images/categories/asian.jpg',
    'Vietnamese': 'assets/images/categories/asian.jpg',
    
    // Italian
    'Italian': 'assets/images/categories/italian.jpg',
    'Pizza': 'assets/images/categories/italian.jpg',
    'Pasta': 'assets/images/categories/italian.jpg',
    
    // Fast Food
    'Fast Food': 'assets/images/categories/fast_food.jpg',
    'Burger': 'assets/images/categories/fast_food.jpg',
    'American': 'assets/images/categories/fast_food.jpg',
    
    // Cafe
    'Cafe': 'assets/images/categories/cafe.jpg',
    'Coffee': 'assets/images/categories/cafe.jpg',
    'Bakery': 'assets/images/categories/cafe.jpg',
    'Breakfast': 'assets/images/categories/cafe.jpg',
    
    // Bar
    'Bar': 'assets/images/categories/bar.jpg',
    'Pub': 'assets/images/categories/bar.jpg',
    'Brewery': 'assets/images/categories/bar.jpg',
    'Sports Bar': 'assets/images/categories/bar.jpg',
    
    // Mexican
    'Mexican': 'assets/images/categories/mexican.jpg',
    'Tex-Mex': 'assets/images/categories/mexican.jpg',
    
    // Seafood
    'Seafood': 'assets/images/categories/seafood.jpg',
    
    // Steakhouse
    'Steakhouse': 'assets/images/categories/steakhouse.jpg',
    'BBQ': 'assets/images/categories/steakhouse.jpg',
    
    // Mediterranean
    'Mediterranean': 'assets/images/categories/mediterranean.jpg',
    'Greek': 'assets/images/categories/mediterranean.jpg',
    'Middle Eastern': 'assets/images/categories/mediterranean.jpg',
  };

  /// Get fallback image path based on restaurant category
  /// 
  /// Checks cuisine type first, then categories list, then returns default
  static String getFallbackImage({
    String? cuisineType,
    List<String>? categories,
  }) {
    // Try cuisine type first
    if (cuisineType != null) {
      final normalized = _normalizeCategory(cuisineType);
      if (_categoryImages.containsKey(normalized)) {
        return _categoryImages[normalized]!;
      }
    }

    // Try categories list
    if (categories != null && categories.isNotEmpty) {
      for (final category in categories) {
        final normalized = _normalizeCategory(category);
        if (_categoryImages.containsKey(normalized)) {
          return _categoryImages[normalized]!;
        }
      }
    }

    // Default fallback
    return 'assets/images/categories/default.jpg';
  }

  /// Normalize category name for matching
  static String _normalizeCategory(String category) {
    return category.trim();
  }

  /// Get all available category image paths
  static List<String> get allCategoryImages => _categoryImages.values.toSet().toList();
}

