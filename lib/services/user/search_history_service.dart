import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/search_filters.dart';
import '../shared/supabase_service.dart';
import 'coupon_repository.dart';
import 'restaurant_repository.dart';

class SearchHistoryService {
  static const int _maxHistoryItems = 20;

  /// Get user-specific key for search history
  String _getKey() {
    final userId = SupabaseService.currentUserId;
    if (userId == null) {
      throw Exception('User must be authenticated to use search history');
    }
    return 'search_history_$userId';
  }

  /// Save a search to history
  Future<void> saveSearch({
    required String query,
    required int resultCount,
  }) async {
    try {
      // Return early if user is not authenticated
      final userId = SupabaseService.currentUserId;
      if (userId == null) {
        if (kDebugMode) {
          debugPrint('Cannot save search history: User not authenticated');
        }
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final history = await getHistory();

      // Create new history item
      final newItem = SearchHistory(
        query: query,
        resultCount: resultCount,
        searchedAt: DateTime.now(),
      );

      // Remove duplicate searches (same query)
      history.removeWhere((item) => item.query == query);

      // Add to beginning
      history.insert(0, newItem);

      // Keep only the most recent items
      if (history.length > _maxHistoryItems) {
        history.removeRange(_maxHistoryItems, history.length);
      }

      // Save to preferences
      final jsonList = history.map((item) => item.toJson()).toList();
      await prefs.setString(_getKey(), jsonEncode(jsonList));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error saving search history: $e');
      }
    }
  }

  /// Get search history
  Future<List<SearchHistory>> getHistory() async {
    try {
      // Return empty list if user is not authenticated
      final userId = SupabaseService.currentUserId;
      if (userId == null) return [];

      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_getKey());

      if (jsonString == null) return [];

      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList
          .map((json) => SearchHistory.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error loading search history: $e');
      }
      return [];
    }
  }

  /// Delete a specific history item
  Future<void> deleteHistoryItem(SearchHistory item) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = await getHistory();

      // Remove the item
      history.removeWhere((h) =>
          h.query == item.query &&
          h.searchedAt.millisecondsSinceEpoch ==
              item.searchedAt.millisecondsSinceEpoch);

      // Save updated list
      final jsonList = history.map((h) => h.toJson()).toList();
      await prefs.setString(_getKey(), jsonEncode(jsonList));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error deleting history item: $e');
      }
    }
  }

  /// Clear all search history
  Future<void> clearHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_getKey());
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error clearing search history: $e');
      }
    }
  }

  /// Get popular searches (most frequently searched)
  Future<List<String>> getPopularSearches({int limit = 5}) async {
    try {
      final history = await getHistory();
      final Map<String, int> queryCounts = {};

      // Count occurrences of each query
      for (final item in history) {
        queryCounts[item.query] = (queryCounts[item.query] ?? 0) + 1;
      }

      // Sort by count and get top queries
      final sortedQueries = queryCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      return sortedQueries
          .take(limit)
          .map((entry) => entry.key)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error getting popular searches: $e');
      }
      return [];
    }
  }

  /// Get recent searches (most recent unique queries)
  Future<List<String>> getRecentSearches({int limit = 5}) async {
    try {
      final history = await getHistory();
      final uniqueQueries = <String>[];

      for (final item in history) {
        if (!uniqueQueries.contains(item.query)) {
          uniqueQueries.add(item.query);
          if (uniqueQueries.length >= limit) break;
        }
      }

      return uniqueQueries;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error getting recent searches: $e');
      }
      return [];
    }
  }

  /// Get search suggestions based on query
  Future<List<String>> getSearchSuggestions({
    required String query,
    int limit = 8,
    bool includeRestaurants = true,
    bool includeCoupons = true,
  }) async {
    try {
      if (query.trim().isEmpty) {
        // Return recent searches if query is empty
        return await getRecentSearches(limit: limit);
      }

      final queryLower = query.toLowerCase().trim();
      final suggestions = <String>{};
      
      // 1. Match from search history (prioritize these)
      final history = await getHistory();
      for (final item in history) {
        if (item.query.toLowerCase().contains(queryLower)) {
          suggestions.add(item.query);
          if (suggestions.length >= limit) break;
        }
      }

      // 2. If we need more suggestions, search restaurants by name
      if (suggestions.length < limit && includeRestaurants && queryLower.isNotEmpty) {
        try {
          final restaurantRepo = RestaurantRepository();
          // Use searchRestaurants to get matching restaurants from database
          final restaurants = await restaurantRepo.searchRestaurants(
            queryLower,
            limit: 20,
          );
          
          for (final restaurant in restaurants) {
            if (suggestions.length >= limit) break;
            final name = restaurant.name;
            // Add restaurant name if it matches and not already in suggestions
            if (!suggestions.contains(name)) {
              suggestions.add(name);
            }
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Error fetching restaurant suggestions: $e');
          }
        }
      }

      // 3. If we still need more, search from coupon titles
      if (suggestions.length < limit && includeCoupons && queryLower.isNotEmpty) {
        try {
          final couponRepo = CouponRepository();
          final coupons = await couponRepo.fetchCoupons(limit: 50);
          
          for (final coupon in coupons) {
            if (suggestions.length >= limit) break;
            final title = coupon.title;
            final titleLower = title.toLowerCase();
            // Check if coupon title contains the query
            if (titleLower.contains(queryLower) && !suggestions.contains(title)) {
              suggestions.add(title);
            }
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Error fetching coupon suggestions: $e');
          }
        }
      }

      return suggestions.take(limit).toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error getting search suggestions: $e');
      }
      return [];
    }
  }
}
