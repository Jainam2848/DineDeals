import 'package:flutter/material.dart';

/// Predefined cuisine types with icons and colors for consistent UI
class CuisineType {
  final String name;
  final IconData icon;
  final Color color;

  const CuisineType({
    required this.name,
    required this.icon,
    required this.color,
  });
}

/// List of popular cuisine types available in the app
class CuisineTypes {
  static const List<CuisineType> all = [
    CuisineType(
      name: 'Asian',
      icon: Icons.ramen_dining_rounded,
      color: Colors.purple,
    ),
    CuisineType(
      name: 'Indian',
      icon: Icons.restaurant_rounded,
      color: Colors.green,
    ),
    CuisineType(
      name: 'Fast Food',
      icon: Icons.fastfood_rounded,
      color: Colors.red,
    ),
    CuisineType(
      name: 'Italian',
      icon: Icons.restaurant_menu_rounded,
      color: Colors.blue,
    ),
    CuisineType(
      name: 'Mexican',
      icon: Icons.emoji_food_beverage_rounded,
      color: Colors.amber,
    ),
    CuisineType(
      name: 'Chinese',
      icon: Icons.set_meal_rounded,
      color: Colors.orange,
    ),
    CuisineType(
      name: 'Japanese',
      icon: Icons.set_meal_rounded,
      color: Colors.redAccent,
    ),
    CuisineType(
      name: 'Thai',
      icon: Icons.local_dining_rounded,
      color: Colors.deepOrange,
    ),
    CuisineType(
      name: 'American',
      icon: Icons.lunch_dining_rounded,
      color: Colors.indigo,
    ),
    CuisineType(
      name: 'Mediterranean',
      icon: Icons.breakfast_dining_rounded,
      color: Colors.teal,
    ),
    CuisineType(
      name: 'Pizza',
      icon: Icons.local_pizza_rounded,
      color: Colors.orange,
    ),
    CuisineType(
      name: 'Café',
      icon: Icons.local_cafe_rounded,
      color: Colors.brown,
    ),
    CuisineType(
      name: 'Seafood',
      icon: Icons.set_meal_rounded,
      color: Colors.cyan,
    ),
    CuisineType(
      name: 'BBQ',
      icon: Icons.outdoor_grill_rounded,
      color: Colors.deepOrange,
    ),
    CuisineType(
      name: 'Vegetarian',
      icon: Icons.eco_rounded,
      color: Colors.lightGreen,
    ),
  ];

  /// Get cuisine type by name (case-insensitive)
  static CuisineType? getByName(String name) {
    try {
      return all.firstWhere(
        (cuisine) => cuisine.name.toLowerCase() == name.toLowerCase(),
        orElse: () => throw StateError('Cuisine type not found: $name'),
      );
    } catch (e) {
      return null;
    }
  }

  /// Get list of cuisine names only
  static List<String> get names => all.map((c) => c.name).toList();

  /// Check if a cuisine name is valid
  static bool isValid(String name) {
    return all.any((c) => c.name.toLowerCase() == name.toLowerCase());
  }
}

