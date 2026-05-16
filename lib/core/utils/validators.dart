class Validators {
  // Email validation using RFC 5322 compliant pattern
  // This pattern is more permissive and follows the email specification
  static String? validateEmail(String? value) {
    if (value == null || value.isEmpty) {
      return 'Email is required';
    }
    
    // RFC 5322 compliant email regex (simplified but more accurate than basic patterns)
    // Allows for most valid email addresses including:
    // - Local part: letters, digits, dots, hyphens, underscores, plus signs
    // - Domain: standard domain format with TLD
    // Note: Full RFC 5322 is extremely complex, this is a practical implementation
    // Using a more practical RFC-compliant pattern that handles most valid emails
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9.!#$%&*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$',
    );
    
    // Additional check: email should not start or end with dot, and should have @ symbol
    if (value.trim().isEmpty) {
      return 'Email cannot be empty';
    }
    
    final trimmedValue = value.trim();
    
    // Basic sanity checks
    if (trimmedValue.startsWith('.') || trimmedValue.startsWith('@')) {
      return 'Email cannot start with . or @';
    }
    
    if (trimmedValue.endsWith('.') || trimmedValue.endsWith('@')) {
      return 'Email cannot end with . or @';
    }
    
    if (!trimmedValue.contains('@')) {
      return 'Email must contain @ symbol';
    }
    
    final parts = trimmedValue.split('@');
    if (parts.length != 2) {
      return 'Email must contain exactly one @ symbol';
    }
    
    if (parts[0].isEmpty || parts[1].isEmpty) {
      return 'Email local part and domain cannot be empty';
    }
    
    // Check domain has at least one dot (TLD)
    if (!parts[1].contains('.')) {
      return 'Email domain must include a top-level domain (e.g., .com)';
    }
    
    // Apply RFC-compliant regex
    if (!emailRegex.hasMatch(trimmedValue)) {
      return 'Please enter a valid email address';
    }
    
    return null;
  }
  
  // Password validation with complexity requirements
  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    
    // Minimum length check
    if (value.length < 8) {
      return 'Password must be at least 8 characters';
    }
    
    // Complexity checks
    final hasUpperCase = RegExp(r'[A-Z]').hasMatch(value);
    final hasLowerCase = RegExp(r'[a-z]').hasMatch(value);
    final hasDigit = RegExp(r'\d').hasMatch(value);
    final hasSpecialChar = RegExp(r'[!@#$%^&*(),.?":{}|<>\[\]\\/_+=~`-]').hasMatch(value);
    
    // Count how many complexity requirements are met
    final complexityCount = [
      hasUpperCase,
      hasLowerCase,
      hasDigit,
      hasSpecialChar,
    ].where((met) => met).length;
    
    // Require at least 3 out of 4 complexity requirements
    if (complexityCount < 3) {
      final requirements = <String>[];
      if (!hasUpperCase) requirements.add('an uppercase letter');
      if (!hasLowerCase) requirements.add('a lowercase letter');
      if (!hasDigit) requirements.add('a number');
      if (!hasSpecialChar) requirements.add('a special character');
      
      final needed = 3 - complexityCount;
      if (needed == 1) {
        return 'Password must include ${requirements.first}';
      } else {
        return 'Password must include at least $needed more: ${requirements.join(', ')}';
      }
    }
    
    return null;
  }
  
  // Phone validation
  static String? validatePhone(String? value) {
    if (value == null || value.isEmpty) {
      return null; // Optional field
    }
    
    final phoneRegex = RegExp(r'^\+?[\d\s\-\(\)]+$');
    if (!phoneRegex.hasMatch(value) || value.length < 10) {
      return 'Please enter a valid phone number';
    }
    
    return null;
  }
  
  // Required field validation
  static String? validateRequired(String? value, String fieldName) {
    if (value == null || value.isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }
  
  // Number validation
  static String? validateNumber(String? value, String fieldName) {
    if (value == null || value.isEmpty) {
      return '$fieldName is required';
    }
    
    if (double.tryParse(value) == null) {
      return 'Please enter a valid number';
    }
    
    return null;
  }
  
  // Positive number validation
  static String? validatePositiveNumber(String? value, String fieldName) {
    final numberError = validateNumber(value, fieldName);
    if (numberError != null) return numberError;
    
    final parsed = double.tryParse(value!);
    if (parsed == null || parsed <= 0) {
      return '$fieldName must be greater than 0';
    }
    
    return null;
  }
  
  // Coupon date validation
  // Validates that start date is not in the past and end date is after start date
  static String? validateCouponDates({
    required DateTime? startDate,
    required DateTime? endDate,
  }) {
    if (startDate == null) {
      return 'Start date is required';
    }
    
    if (endDate == null) {
      return 'End date is required';
    }
    
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    
    // Check if start date is in the past
    if (startDay.isBefore(today)) {
      return 'Start date cannot be in the past';
    }
    
    // Check if end date is before or equal to start date
    if (endDate.isBefore(startDate) || endDate.isAtSameMomentAs(startDate)) {
      return 'End date must be after start date';
    }
    
    return null;
  }
  
  // Validate start date is not in the past
  static String? validateStartDate(DateTime? startDate) {
    if (startDate == null) {
      return 'Start date is required';
    }
    
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    
    if (startDay.isBefore(today)) {
      return 'Start date cannot be in the past';
    }
    
    return null;
  }
  
  // Validate end date is after start date
  static String? validateEndDate(DateTime? endDate, DateTime? startDate) {
    if (endDate == null) {
      return 'End date is required';
    }
    
    if (startDate == null) {
      return 'Start date must be set before end date';
    }
    
    if (endDate.isBefore(startDate) || endDate.isAtSameMomentAs(startDate)) {
      return 'End date must be after start date';
    }
    
    return null;
  }
}
