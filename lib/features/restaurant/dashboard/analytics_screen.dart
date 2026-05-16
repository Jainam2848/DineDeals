import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../../services/restaurant/analytics_service.dart';
import '../../../core/providers.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  final AnalyticsService _analyticsService = AnalyticsService();
  String _selectedPeriod = 'month'; // 'day', 'week', 'month'
  bool _isLoading = true;
  
  Map<String, dynamic>? _summaryData;
  List<Map<String, dynamic>> _redemptionsData = [];
  // Views data loaded but not displayed in current UI (available for future use)
  // ignore: unused_field
  List<Map<String, dynamic>> _viewsData = [];
  List<Map<String, dynamic>> _topCoupons = [];
  List<Map<String, dynamic>> _mostSavedCoupons = [];

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    if (!mounted) return;
    
    setState(() => _isLoading = true);
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant == null || !mounted) return;

      // Load all analytics data in parallel
      final results = await Future.wait([
        _analyticsService.getAnalyticsSummary(
          restaurantId: restaurant.id,
          period: _selectedPeriod,
        ),
        _analyticsService.getRedemptionsOverTime(
          restaurantId: restaurant.id,
          period: _selectedPeriod,
        ),
        _analyticsService.getCouponViewsOverTime(
          restaurantId: restaurant.id,
          period: _selectedPeriod,
        ),
        _analyticsService.getTopPerformingCoupons(
          restaurantId: restaurant.id,
          period: _selectedPeriod,
          limit: 10,
        ),
        _analyticsService.getMostSavedCoupons(
          restaurantId: restaurant.id,
          period: _selectedPeriod,
          limit: 10,
        ),
      ]);

      if (mounted) {
        setState(() {
          _summaryData = results[0] as Map<String, dynamic>;
          _redemptionsData = results[1] as List<Map<String, dynamic>>;
          _viewsData = results[2] as List<Map<String, dynamic>>;
          _topCoupons = results[3] as List<Map<String, dynamic>>;
          _mostSavedCoupons = results[4] as List<Map<String, dynamic>>;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load analytics: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAnalytics,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAnalytics,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Period Selector
                    _buildPeriodSelector(),
                    const SizedBox(height: 16),
                    
                    // Summary Cards
                    if (_summaryData != null) _buildSummaryCards(),
                    const SizedBox(height: 16),
                    
                    // Redemptions Chart
                    _buildRedemptionsChart(),
                    const SizedBox(height: 16),
                    
                    // Top Performing Coupons
                    _buildTopPerformingCoupons(),
                    const SizedBox(height: 16),
                    
                    // Most Saved Coupons
                    _buildMostSavedCoupons(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildPeriodSelector() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _PeriodButton(
              label: 'Day',
              isSelected: _selectedPeriod == 'day',
              onTap: () {
                setState(() => _selectedPeriod = 'day');
                _loadAnalytics();
              },
            ),
            _PeriodButton(
              label: 'Week',
              isSelected: _selectedPeriod == 'week',
              onTap: () {
                setState(() => _selectedPeriod = 'week');
                _loadAnalytics();
              },
            ),
            _PeriodButton(
              label: 'Month',
              isSelected: _selectedPeriod == 'month',
              onTap: () {
                setState(() => _selectedPeriod = 'month');
                _loadAnalytics();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCards() {
    final totalViews = _summaryData!['total_views'] as int? ?? 0;
    final totalRedemptions = _summaryData!['total_redemptions'] as int? ?? 0;

    return Row(
      children: [
        Expanded(
          child: _SummaryCard(
            title: 'Views',
            value: _formatNumber(totalViews),
            icon: Icons.visibility,
            color: Colors.blue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _SummaryCard(
            title: 'Redemptions',
            value: _formatNumber(totalRedemptions),
            icon: Icons.check_circle,
            color: Colors.green,
          ),
        ),
      ],
    );
  }

  Widget _buildRedemptionsChart() {
    if (_redemptionsData.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.bar_chart, size: 48, color: Colors.grey.shade400),
                const SizedBox(height: 8),
                Text(
                  'No redemption data available',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Redemptions Over Time',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: _getYAxisInterval(),
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Colors.grey.shade200,
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        getTitlesWidget: (value, meta) {
                          if (value.toInt() >= 0 && value.toInt() < _redemptionsData.length) {
                            final date = _redemptionsData[value.toInt()]['date'] as String;
                            return _formatDateLabel(date);
                          }
                          return const Text('');
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        interval: _getYAxisInterval(),
                        getTitlesWidget: (value, meta) {
                          // Only show labels for integer values to avoid duplicates
                          if ((value - value.round()).abs() < 0.01) {
                            return Text(
                              value.round().toString(),
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                              ),
                            );
                          }
                          return const Text('');
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      bottom: BorderSide(color: Colors.grey.shade300),
                      left: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: _redemptionsData.asMap().entries.map((e) {
                        return FlSpot(
                          e.key.toDouble(),
                          (e.value['redemptions'] as int? ?? 0).toDouble(),
                        );
                      }).toList(),
                      isCurved: true,
                      color: Colors.green,
                      barWidth: 3,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 4,
                            color: Colors.green,
                            strokeWidth: 2,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: Colors.green.withOpacity(0.1),
                      ),
                    ),
                  ],
                  minY: 0,
                  maxY: _getMaxRedemptions() * 1.1,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Total: ${_formatNumber(_redemptionsData.fold<int>(0, (sum, item) => sum + (item['redemptions'] as int? ?? 0)))} redemptions',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.grey.shade600,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopPerformingCoupons() {
    if (_topCoupons.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.emoji_events, size: 48, color: Colors.grey.shade400),
                const SizedBox(height: 8),
                Text(
                  'No coupon data available',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.emoji_events, color: Colors.amber.shade700),
                const SizedBox(width: 8),
                Text(
                  'Top Performing Coupons',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ..._topCoupons.asMap().entries.map((entry) {
              final index = entry.key;
              final coupon = entry.value;
              final title = coupon['coupon_title'] as String? ?? 'Unknown';
              final redemptions = coupon['redemptions'] as int? ?? 0;
              final saves = coupon['saves'] as int? ?? 0;
              final views = coupon['views'] as int? ?? 0;
              final conversionRate = (coupon['conversion_rate'] as num? ?? 0.0).toDouble();

              return _CouponPerformanceCard(
                rank: index + 1,
                title: title,
                redemptions: redemptions,
                saves: saves,
                views: views,
                conversionRate: conversionRate,
                isTopThree: index < 3,
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildMostSavedCoupons() {
    if (_mostSavedCoupons.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.star, size: 48, color: Colors.grey.shade400),
                const SizedBox(height: 8),
                Text(
                  'No saved coupon data available',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.star, color: Colors.purple.shade700),
                const SizedBox(width: 8),
                Text(
                  'Most Saved Coupons',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ..._mostSavedCoupons.map((coupon) {
              final title = coupon['coupon_title'] as String? ?? 'Unknown';
              final saves = coupon['saves'] as int? ?? 0;
              final redemptions = coupon['redemptions'] as int? ?? 0;
              final views = coupon['views'] as int? ?? 0;
              final saveToRedemptionRate = (coupon['save_to_redemption_rate'] as num? ?? 0.0).toDouble();
              final isPopular = saves >= 50;

              return _MostSavedCouponCard(
                title: title,
                saves: saves,
                redemptions: redemptions,
                views: views,
                saveToRedemptionRate: saveToRedemptionRate,
                isPopular: isPopular,
              );
            }),
          ],
        ),
      ),
    );
  }

  double _getMaxRedemptions() {
    if (_redemptionsData.isEmpty) return 10.0;
    final max = _redemptionsData
        .map((e) => (e['redemptions'] as int? ?? 0).toDouble())
        .reduce((a, b) => a > b ? a : b);
    return max > 0 ? max : 10.0;
  }

  double _getYAxisInterval() {
    final maxValue = _getMaxRedemptions();
    // Calculate appropriate interval based on max value
    if (maxValue <= 1) return 1.0;
    if (maxValue <= 5) return 1.0;
    if (maxValue <= 10) return 2.0;
    if (maxValue <= 20) return 5.0;
    if (maxValue <= 50) return 10.0;
    if (maxValue <= 100) return 20.0;
    return (maxValue / 5).ceil().toDouble();
  }

  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(1)}K';
    }
    return number.toString();
  }

  Widget _formatDateLabel(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      if (_selectedPeriod == 'day') {
        return Text(
          DateFormat('HH:mm').format(date),
          style: TextStyle(
            color: Colors.grey.shade600,
            fontSize: 10,
          ),
        );
      } else if (_selectedPeriod == 'week') {
        return Text(
          DateFormat('EEE').format(date),
          style: TextStyle(
            color: Colors.grey.shade600,
            fontSize: 10,
          ),
        );
      } else {
        return Text(
          DateFormat('MMM d').format(date),
          style: TextStyle(
            color: Colors.grey.shade600,
            fontSize: 10,
          ),
        );
      }
    } catch (e) {
      return const Text('');
    }
  }
}

class _PeriodButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _PeriodButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Theme.of(context).primaryColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color.withOpacity(0.1),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade600,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CouponPerformanceCard extends StatelessWidget {
  final int rank;
  final String title;
  final int redemptions;
  final int saves;
  final int views;
  final double conversionRate;
  final bool isTopThree;

  const _CouponPerformanceCard({
    required this.rank,
    required this.title,
    required this.redemptions,
    required this.saves,
    required this.views,
    required this.conversionRate,
    required this.isTopThree,
  });

  @override
  Widget build(BuildContext context) {
    String rankIcon = '';
    Color rankColor = Colors.grey;
    
    if (rank == 1) {
      rankIcon = '🥇';
      rankColor = Colors.amber;
    } else if (rank == 2) {
      rankIcon = '🥈';
      rankColor = Colors.grey.shade400;
    } else if (rank == 3) {
      rankIcon = '🥉';
      rankColor = Colors.brown.shade300;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isTopThree ? rankColor.withOpacity(0.1) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: isTopThree
            ? Border.all(color: rankColor.withOpacity(0.3), width: 1)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                isTopThree ? rankIcon : '$rank.',
                style: TextStyle(fontSize: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _MetricChip(
                icon: Icons.check_circle,
                label: '$redemptions redemptions',
                color: Colors.green,
              ),
              const SizedBox(width: 8),
              _MetricChip(
                icon: Icons.bookmark,
                label: '$saves saves',
                color: Colors.blue,
              ),
            ],
          ),
          if (views > 0) ...[
            const SizedBox(height: 4),
            Text(
              '$views views • ${conversionRate.toStringAsFixed(1)}% conversion',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade600,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MostSavedCouponCard extends StatelessWidget {
  final String title;
  final int saves;
  final int redemptions;
  final int views;
  final double saveToRedemptionRate;
  final bool isPopular;

  const _MostSavedCouponCard({
    required this.title,
    required this.saves,
    required this.redemptions,
    required this.views,
    required this.saveToRedemptionRate,
    required this.isPopular,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: isPopular
            ? Border.all(color: Colors.orange.withOpacity(0.3), width: 1)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.star, color: Colors.purple, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isPopular)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.local_fire_department, size: 14, color: Colors.orange.shade700),
                      const SizedBox(width: 4),
                      Text(
                        'Popular',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _MetricChip(
                icon: Icons.bookmark,
                label: '$saves saves',
                color: Colors.purple,
              ),
              const SizedBox(width: 8),
              _MetricChip(
                icon: Icons.check_circle,
                label: '$redemptions redemptions',
                color: Colors.green,
              ),
            ],
          ),
          if (saves > 0) ...[
            const SizedBox(height: 4),
            Text(
              '${saveToRedemptionRate.toStringAsFixed(1)}% save-to-redemption rate',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade600,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MetricChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

