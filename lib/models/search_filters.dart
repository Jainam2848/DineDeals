import 'package:flutter/material.dart';
import '../utils/date_time_helper.dart';

enum SortOption {
  relevance('Relevance', Icons.sort),
  discountDesc('Discount: Highest First', Icons.local_offer),
  discountAsc('Discount: Lowest First', Icons.sell),
  ratingDesc('Rating: Highest First', Icons.star),
  ratingAsc('Rating: Lowest First', Icons.star_border),
  newest('Newest First', Icons.fiber_new),
  popular('Most Popular', Icons.trending_up);

  final String displayName;
  final IconData icon;
  const SortOption(this.displayName, this.icon);
  
  String get label => displayName;
}

enum PriceLevel {
  budget('\$', 'Budget-friendly'),
  moderate('\$\$', 'Moderate'),
  expensive('\$\$\$', 'Expensive'),
  fineDining('\$\$\$\$', 'Fine Dining');

  final String symbol;
  final String displayName;
  const PriceLevel(this.symbol, this.displayName);
  
  String get label => displayName;
}

class SearchFilters {
  final String? searchQuery;
  final List<String> cuisines;
  final double minDiscount;
  final double maxDiscount;
  final double minRating;
  final List<PriceLevel> priceLevels;
  final bool openNow;
  final SortOption sortBy;
  final bool showExpired;

  const SearchFilters({
    this.searchQuery,
    this.cuisines = const [],
    this.minDiscount = 0.0,
    this.maxDiscount = 100.0,
    this.minRating = 0.0,
    this.priceLevels = const [],
    this.openNow = false,
    this.sortBy = SortOption.relevance,
    this.showExpired = false,
  });

  SearchFilters copyWith({
    String? searchQuery,
    List<String>? cuisines,
    double? minDiscount,
    double? maxDiscount,
    double? minRating,
    List<PriceLevel>? priceLevels,
    bool? openNow,
    SortOption? sortBy,
    bool? showExpired,
  }) {
    return SearchFilters(
      searchQuery: searchQuery ?? this.searchQuery,
      cuisines: cuisines ?? this.cuisines,
      minDiscount: minDiscount ?? this.minDiscount,
      maxDiscount: maxDiscount ?? this.maxDiscount,
      minRating: minRating ?? this.minRating,
      priceLevels: priceLevels ?? this.priceLevels,
      openNow: openNow ?? this.openNow,
      sortBy: sortBy ?? this.sortBy,
      showExpired: showExpired ?? this.showExpired,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'search_query': searchQuery,
      'cuisines': cuisines,
      'min_discount': minDiscount,
      'max_discount': maxDiscount,
      'min_rating': minRating,
      'price_levels': priceLevels.map((p) => p.symbol).toList(),
      'open_now': openNow,
      'sort_by': sortBy.name,
      'show_expired': showExpired,
    };
  }

  factory SearchFilters.fromJson(Map<String, dynamic> json) {
    return SearchFilters(
      searchQuery: json['search_query'] as String?,
      cuisines: List<String>.from(json['cuisines'] as List? ?? []),
      minDiscount: (json['min_discount'] as num?)?.toDouble() ?? 0.0,
      maxDiscount: (json['max_discount'] as num?)?.toDouble() ?? 100.0,
      minRating: (json['min_rating'] as num?)?.toDouble() ?? 0.0,
      priceLevels: (json['price_levels'] as List?)
              ?.map((symbol) => PriceLevel.values.firstWhere(
                    (p) => p.symbol == symbol,
                    orElse: () => PriceLevel.moderate,
                  ))
              .toList() ??
          [],
      openNow: json['open_now'] as bool? ?? false,
      sortBy: SortOption.values.firstWhere(
        (s) => s.name == json['sort_by'],
        orElse: () => SortOption.relevance,
      ),
      showExpired: json['show_expired'] as bool? ?? false,
    );
  }

  bool get hasActiveFilters {
    return cuisines.isNotEmpty ||
        minDiscount > 0 ||
        maxDiscount < 100 ||
        minRating > 0 ||
        priceLevels.isNotEmpty ||
        openNow ||
        sortBy != SortOption.relevance ||
        showExpired;
  }

  int get activeFilterCount {
    int count = 0;
    if (cuisines.isNotEmpty) count++;
    if (minDiscount > 0 || maxDiscount < 100) count++;
    if (minRating > 0) count++;
    if (priceLevels.isNotEmpty) count++;
    if (openNow) count++;
    if (sortBy != SortOption.relevance) count++;
    if (showExpired) count++;
    return count;
  }

  SearchFilters clearAll() {
    return const SearchFilters();
  }

  String getFilterSummary() {
    final List<String> summary = [];
    
    if (cuisines.isNotEmpty) {
      summary.add('${cuisines.length} cuisine${cuisines.length > 1 ? 's' : ''}');
    }
    if (minDiscount > 0 || maxDiscount < 100) {
      summary.add('${minDiscount.toInt()}-${maxDiscount.toInt()}% off');
    }
    if (minRating > 0) {
      summary.add('$minRating+ stars');
    }
    if (priceLevels.isNotEmpty) {
      summary.add('Price: ${priceLevels.map((p) => p.symbol).join(', ')}');
    }
    if (openNow) {
      summary.add('Open now');
    }
    if (sortBy != SortOption.relevance) {
      summary.add('Sort: ${sortBy.displayName}');
    }

    return summary.isEmpty ? 'No filters' : summary.join(' • ');
  }
}

class SearchHistory {
  final String query;
  final DateTime searchedAt;
  final int resultCount;

  SearchHistory({
    required this.query,
    required this.searchedAt,
    required this.resultCount,
  });

  Map<String, dynamic> toJson() {
    return {
      'query': query,
      'searched_at': searchedAt.toIso8601String(),
      'result_count': resultCount,
    };
  }

  factory SearchHistory.fromJson(Map<String, dynamic> json) {
    return SearchHistory(
      query: json['query'] as String,
      searchedAt: DateTimeHelper.parseRequiredDateTime(
        json['searched_at'] as String?,
        fieldName: 'searched_at',
      ),
      resultCount: json['result_count'] as int,
    );
  }
}
