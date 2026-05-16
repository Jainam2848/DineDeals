import 'dart:async';
import 'package:flutter/material.dart';

class CountdownTimer extends StatefulWidget {
  final DateTime endDate;
  final TextStyle? style;
  final bool showDays;
  final bool showHours;
  final bool showMinutes;
  final bool showSeconds;

  const CountdownTimer({
    super.key,
    required this.endDate,
    this.style,
    this.showDays = true,
    this.showHours = true,
    this.showMinutes = true,
    this.showSeconds = false,
  });

  @override
  State<CountdownTimer> createState() => _CountdownTimerState();
}

class _CountdownTimerState extends State<CountdownTimer> {
  Timer? _timer;
  Duration? _timeRemaining;

  @override
  void initState() {
    super.initState();
    _calculateTimeRemaining();
    _startTimer();
  }

  void _calculateTimeRemaining() {
    final now = DateTime.now();
    if (widget.endDate.isAfter(now)) {
      setState(() {
        _timeRemaining = widget.endDate.difference(now);
      });
    } else {
      setState(() {
        _timeRemaining = Duration.zero;
      });
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _calculateTimeRemaining();
      if (_timeRemaining?.inSeconds == 0) {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;
    final seconds = duration.inSeconds % 60;

    final parts = <String>[];

    if (widget.showDays && days > 0) {
      parts.add('$days${days == 1 ? 'day' : 'd'}');
    }
    if (widget.showHours && (hours > 0 || days > 0)) {
      parts.add('${hours}h');
    }
    if (widget.showMinutes && (minutes > 0 || hours > 0 || days > 0)) {
      parts.add('${minutes}m');
    }
    if (widget.showSeconds) {
      parts.add('${seconds}s');
    }

    return parts.isEmpty ? 'Expired' : parts.join(' ');
  }

  Color _getUrgencyColor(Duration duration) {
    if (duration.inDays > 7) {
      return Colors.green;
    } else if (duration.inDays > 3) {
      return Colors.orange;
    } else if (duration.inDays > 0) {
      return Colors.deepOrange;
    } else {
      return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_timeRemaining == null) {
      return const SizedBox.shrink();
    }

    final isExpired = _timeRemaining!.inSeconds == 0;
    final color = isExpired ? Colors.red : _getUrgencyColor(_timeRemaining!);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isExpired ? Icons.warning : Icons.access_time,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 6),
        Text(
          isExpired ? 'Expired' : _formatDuration(_timeRemaining!),
          style: widget.style?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ) ??
              TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
        ),
      ],
    );
  }
}

// Standalone Card Widget for showing countdown prominently
class CountdownCard extends StatelessWidget {
  final DateTime endDate;
  final String title;

  const CountdownCard({
    super.key,
    required this.endDate,
    this.title = 'Expires in',
  });

  @override
  Widget build(BuildContext context) {
    final isExpired = endDate.isBefore(DateTime.now());

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isExpired
              ? [Colors.red.shade400, Colors.red.shade600]
              : [Colors.blue.shade400, Colors.purple.shade600],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: (isExpired ? Colors.red : Colors.blue).withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isExpired ? Icons.error_outline : Icons.timer_outlined,
                color: Colors.white,
                size: 24,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CountdownTimer(
            endDate: endDate,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
            showDays: true,
            showHours: true,
            showMinutes: true,
            showSeconds: false,
          ),
          const SizedBox(height: 4),
          Text(
            isExpired
                ? 'This coupon has expired'
                : 'Until ${_formatDate(endDate)}',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}
