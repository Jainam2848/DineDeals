import 'package:flutter/foundation.dart';

/// Custom exception for DateTime parsing errors
class DateTimeParseException implements Exception {
  final String message;
  final String? fieldName;
  final String? rawValue;
  
  DateTimeParseException(this.message, {this.fieldName, this.rawValue});
  
  @override
  String toString() {
    if (fieldName != null) {
      return 'Failed to parse $fieldName: $message${rawValue != null ? ' (value: "$rawValue")' : ''}';
    }
    return 'Failed to parse date: $message${rawValue != null ? ' (value: "$rawValue")' : ''}';
  }
}

/// Helper class for robust DateTime parsing with proper error handling
class DateTimeHelper {
  /// Parse a DateTime string and throw a descriptive error if parsing fails
  /// 
  /// [value] - The string to parse (can be null for optional fields)
  /// [fieldName] - Name of the field being parsed (for better error messages)
  /// [isRequired] - If true, null values will throw an error. If false, null returns null.
  /// 
  /// Throws [DateTimeParseException] if parsing fails
  static DateTime? parseDateTime(
    String? value, {
    String? fieldName,
    bool isRequired = false,
  }) {
    // Handle null values
    if (value == null || value.isEmpty) {
      if (isRequired) {
        throw DateTimeParseException(
          'Required date field is missing or empty',
          fieldName: fieldName,
          rawValue: value,
        );
      }
      return null;
    }

    // Try to parse the date
    final trimmedValue = value.trim();
    if (trimmedValue.isEmpty) {
      if (isRequired) {
        throw DateTimeParseException(
          'Required date field is empty',
          fieldName: fieldName,
          rawValue: value,
        );
      }
      return null;
    }

    try {
      final parsed = DateTime.parse(trimmedValue);
      
      // Validate the parsed date is reasonable (not too far in past/future)
      final minDate = DateTime(1900, 1, 1);
      final maxDate = DateTime(2100, 12, 31);
      
      if (parsed.isBefore(minDate)) {
        throw DateTimeParseException(
          'Date is too far in the past (before 1900)',
          fieldName: fieldName,
          rawValue: value,
        );
      }
      
      if (parsed.isAfter(maxDate)) {
        throw DateTimeParseException(
          'Date is too far in the future (after 2100)',
          fieldName: fieldName,
          rawValue: value,
        );
      }
      
      return parsed;
    } on FormatException catch (e) {
      throw DateTimeParseException(
        'Invalid date format. Expected ISO 8601 format (e.g., "2024-01-15T10:30:00Z"). ${e.message}',
        fieldName: fieldName,
        rawValue: value,
      );
    } catch (e) {
      throw DateTimeParseException(
        'Unexpected error parsing date: ${e.toString()}',
        fieldName: fieldName,
        rawValue: value,
      );
    }
  }

  /// Parse a required DateTime string (throws if null or invalid)
  static DateTime parseRequiredDateTime(
    String? value, {
    String? fieldName,
  }) {
    final result = parseDateTime(value, fieldName: fieldName, isRequired: true);
    if (result == null) {
      throw DateTimeParseException(
        'Required date field is missing',
        fieldName: fieldName,
        rawValue: value,
      );
    }
    return result;
  }

  /// Parse an optional DateTime string (returns null if null or invalid, but logs error)
  static DateTime? parseOptionalDateTime(
    String? value, {
    String? fieldName,
  }) {
    if (value == null || value.isEmpty) {
      return null;
    }

    try {
      return parseDateTime(value, fieldName: fieldName, isRequired: false);
    } catch (e) {
      // Log error but return null for optional fields
      if (kDebugMode) {
        debugPrint('⚠️ Failed to parse optional date field "$fieldName": $e');
        debugPrint('   Raw value: "$value"');
      }
      return null;
    }
  }

  /// Safely parse a DateTime with a fallback value (only for truly optional fields)
  /// This should be used sparingly - prefer parseDateTime or parseOptionalDateTime
  /// 
  /// [fallback] - Value to return if parsing fails (should be a reasonable default)
  static DateTime parseWithFallback(
    String? value,
    DateTime fallback, {
    String? fieldName,
  }) {
    if (value == null || value.isEmpty) {
      if (kDebugMode) {
        debugPrint('⚠️ Using fallback date for "$fieldName": ${fallback.toIso8601String()}');
      }
      return fallback;
    }

    try {
      return parseDateTime(value, fieldName: fieldName, isRequired: false) ?? fallback;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ Date parsing failed for "$fieldName", using fallback: $e');
        debugPrint('   Raw value: "$value"');
        debugPrint('   Fallback: ${fallback.toIso8601String()}');
      }
      return fallback;
    }
  }
}

