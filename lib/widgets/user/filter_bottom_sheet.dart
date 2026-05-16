import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/search_filters.dart';
import '../../../core/constants/cuisine_types.dart';

class FilterBottomSheet extends ConsumerStatefulWidget {
  final SearchFilters initialFilters;

  const FilterBottomSheet({
    super.key,
    required this.initialFilters,
  });

  @override
  ConsumerState<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends ConsumerState<FilterBottomSheet> {
  late SearchFilters _filters;

  @override
  void initState() {
    super.initState();
    _filters = widget.initialFilters;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Use predefined cuisine types
    final availableCuisines = CuisineTypes.names;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Handle
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Filters',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (_filters.hasActiveFilters)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _filters = _filters.clearAll();
                          });
                        },
                        child: const Text('Clear All'),
                      ),
                  ],
                ),
              ),

              const Divider(),

              // Filter options
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  children: [
                    // Cuisines section
                    _buildSectionTitle('Cuisines'),
                    _buildCuisineChips(availableCuisines),

                    const SizedBox(height: 24),

                    // Discount range
                    _buildSectionTitle('Discount'),
                    _buildDiscountSlider(),

                    const SizedBox(height: 24),


                    // Rating
                    _buildSectionTitle('Minimum Rating'),
                    _buildRatingFilter(),

                    const SizedBox(height: 24),

                    // Price level
                    _buildSectionTitle('Price Range'),
                    _buildPriceLevelChips(),

                    const SizedBox(height: 24),

                    // Sort by
                    _buildSectionTitle('Sort By'),
                    _buildSortDropdown(),

                    const SizedBox(height: 24),

                    // Open now toggle
                    _buildOpenNowToggle(),

                    const SizedBox(height: 24),

                    // Show expired toggle
                    _buildShowExpiredToggle(),
                  ],
                ),
              ),

              // Apply button
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 10,
                      offset: const Offset(0, -5),
                    ),
                  ],
                ),
                child: SafeArea(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context, _filters);
                    },
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Apply Filters ${_filters.hasActiveFilters ? "(${_filters.activeFilterCount})" : ""}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildCuisineChips(List<String> cuisines) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: cuisines.map((cuisineName) {
        final cuisine = CuisineTypes.getByName(cuisineName);
        final isSelected = _filters.cuisines.contains(cuisineName);
        return FilterChip(
          avatar: cuisine != null
              ? Icon(
                  cuisine.icon,
                  size: 18,
                  color: isSelected ? cuisine.color : Colors.grey,
                )
              : null,
          label: Text(cuisineName),
          selected: isSelected,
          selectedColor: cuisine?.color.withOpacity(0.2),
          checkmarkColor: cuisine?.color,
          onSelected: (selected) {
            setState(() {
              if (selected) {
                _filters = _filters.copyWith(
                  cuisines: [..._filters.cuisines, cuisineName],
                );
              } else {
                _filters = _filters.copyWith(
                  cuisines: _filters.cuisines.where((c) => c != cuisineName).toList(),
                );
              }
            });
          },
        );
      }).toList(),
    );
  }

  Widget _buildDiscountSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RangeSlider(
          values: RangeValues(_filters.minDiscount, _filters.maxDiscount),
          min: 0,
          max: 100,
          divisions: 20,
          labels: RangeLabels(
            '${_filters.minDiscount.toInt()}%',
            '${_filters.maxDiscount.toInt()}%',
          ),
          onChanged: (values) {
            setState(() {
              _filters = _filters.copyWith(
                minDiscount: values.start,
                maxDiscount: values.end,
              );
            });
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${_filters.minDiscount.toInt()}%'),
              Text('${_filters.maxDiscount.toInt()}%'),
            ],
          ),
        ),
      ],
    );
  }


  Widget _buildRatingFilter() {
    return Row(
      children: List.generate(5, (index) {
        final rating = index + 1;
        final isSelected = _filters.minRating >= rating;
        return InkWell(
          onTap: () {
            setState(() {
              _filters = _filters.copyWith(
                minRating: rating == _filters.minRating ? 0 : rating.toDouble(),
              );
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(
              isSelected ? Icons.star : Icons.star_border,
              size: 36,
              color: isSelected ? Colors.amber : Colors.grey,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPriceLevelChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: PriceLevel.values.map((level) {
        final isSelected = _filters.priceLevels.contains(level);
        return FilterChip(
          label: Text('${level.label} ${level.symbol}'),
          selected: isSelected,
          onSelected: (selected) {
            setState(() {
              if (selected) {
                _filters = _filters.copyWith(
                  priceLevels: [..._filters.priceLevels, level],
                );
              } else {
                _filters = _filters.copyWith(
                  priceLevels: _filters.priceLevels.where((p) => p != level).toList(),
                );
              }
            });
          },
        );
      }).toList(),
    );
  }

  Widget _buildSortDropdown() {
    return DropdownButtonFormField<SortOption>(
      initialValue: _filters.sortBy,
      decoration: InputDecoration(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
      items: SortOption.values.map((option) {
        return DropdownMenuItem(
          value: option,
          child: Row(
            children: [
              Icon(option.icon, size: 20),
              const SizedBox(width: 12),
              Text(option.label),
            ],
          ),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          setState(() {
            _filters = _filters.copyWith(sortBy: value);
          });
        }
      },
    );
  }

  Widget _buildOpenNowToggle() {
    return SwitchListTile(
      title: const Text('Open Now'),
      subtitle: const Text('Show only restaurants that are currently open'),
      value: _filters.openNow,
      onChanged: (value) {
        setState(() {
          _filters = _filters.copyWith(openNow: value);
        });
      },
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
    );
  }

  Widget _buildShowExpiredToggle() {
    return SwitchListTile(
      title: const Text('Show Expired'),
      subtitle: const Text('Include expired coupons in results'),
      value: _filters.showExpired,
      onChanged: (value) {
        setState(() {
          _filters = _filters.copyWith(showExpired: value);
        });
      },
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
    );
  }
}
