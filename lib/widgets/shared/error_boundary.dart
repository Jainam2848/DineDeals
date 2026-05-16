import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../utils/error_message_helper.dart';
import '../../services/shared/crash_reporting_service.dart';

/// Error boundary widget that catches widget build errors
/// Prevents the entire app from crashing when a single widget fails
class ErrorBoundary extends StatefulWidget {
  final Widget child;
  final Widget? fallback;

  const ErrorBoundary({
    super.key,
    required this.child,
    this.fallback,
  });

  @override
  State<ErrorBoundary> createState() => _ErrorBoundaryState();
}

class _ErrorBoundaryState extends State<ErrorBoundary> {
  bool _hasError = false;
  FlutterErrorDetails? _errorDetails;

  @override
  void initState() {
    super.initState();
    // Override the default error widget builder
    ErrorWidget.builder = (FlutterErrorDetails details) {
      if (!_hasError) {
        // Report error to crash service
        CrashReportingService.recordError(
          details.exception,
          details.stack,
          reason: 'Widget build error',
        );
        
        // Store error details
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              _hasError = true;
              _errorDetails = details;
            });
          }
        });
      }
      
      // Return a custom error widget
      return _buildErrorWidget(details);
    };
  }

  Widget _buildErrorWidget(FlutterErrorDetails details) {
    return widget.fallback ?? 
      Material(
        child: Container(
          color: Colors.white,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 64,
                    color: Colors.red,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Something went wrong',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ErrorMessageHelper.getUserFriendlyMessage(
                      details.exception,
                      'displaying this screen',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _hasError = false;
                        _errorDetails = null;
                      });
                    },
                    child: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError && _errorDetails != null) {
      return _buildErrorWidget(_errorDetails!);
    }
    return widget.child;
  }
}

