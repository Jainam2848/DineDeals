import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:typed_data';
import '../../../core/providers.dart';
import '../../../services/subscription/recurring_coupon_service.dart';
import '../../../services/subscription/subscription_repository.dart';
import '../../../services/shared/image_upload_service.dart';
import '../../../models/recurring_coupon.dart';
import '../../../models/subscription.dart';
import '../../../utils/error_message_helper.dart';
import '../../../utils/subscription_navigation_helper.dart';
import '../../../widgets/crop_image_screen.dart';
import '../subscription/manage_subscription_screen.dart';

class CreateRecurringCouponScreen extends ConsumerStatefulWidget {
  final RecurringCoupon? recurringCoupon; // Optional: if provided, we're in edit mode
  
  const CreateRecurringCouponScreen({
    super.key,
    this.recurringCoupon,
  });

  @override
  ConsumerState<CreateRecurringCouponScreen> createState() => _CreateRecurringCouponScreenState();
}

class _CreateRecurringCouponScreenState extends ConsumerState<CreateRecurringCouponScreen> {
  final PageController _pageController = PageController();
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _discountValueController = TextEditingController();
  final _totalLimitController = TextEditingController();
  final _couponCodeController = TextEditingController();
  final _recurrenceDayController = TextEditingController();

  final RecurringCouponService _recurringCouponService = RecurringCouponService();
  final SubscriptionRepository _subscriptionRepo = SubscriptionRepository();
  final ImageUploadService _imageUploadService = ImageUploadService();
  final ImagePicker _imagePicker = ImagePicker();

  int _currentStep = 0;
  String _discountType = 'percent';
  String _recurrenceType = 'weekly';
  int _recurrenceDay = DateTime.now().weekday; // Default to today's weekday
  TimeOfDay _startTime = const TimeOfDay(hour: 17, minute: 0); // Default 5pm
  TimeOfDay _endTime = const TimeOfDay(hour: 19, minute: 0); // Default 7pm
  bool _isLoading = false;
  bool _hasLimit = false;
  XFile? _coverImage;
  Uint8List? _coverImageBytes;
  String? _currentImageUrl; // Current image URL from recurring coupon (for edit mode)
  RecurringCouponLimitInfo? _limitInfo;
  String? _selectedTemplate;
  bool _isPremium = false;

  // Quick templates for common use cases
  final Map<String, Map<String, dynamic>> _quickTemplates = {
    'weekly_special': {
      'title': 'Weekly Special',
      'description': 'Check back every week for our special offer!',
      'recurrenceType': 'weekly',
      'startTime': const TimeOfDay(hour: 17, minute: 0), // 5pm
      'endTime': const TimeOfDay(hour: 19, minute: 0), // 7pm
      'discountType': 'percent',
      'discountValue': 20.0,
    },
    'monthly_deal': {
      'title': 'Monthly Deal',
      'description': 'Exclusive monthly offer for our valued customers',
      'recurrenceType': 'monthly',
      'startTime': const TimeOfDay(hour: 17, minute: 0), // 5pm
      'endTime': const TimeOfDay(hour: 19, minute: 0), // 7pm
      'discountType': 'percent',
      'discountValue': 25.0,
    },
    'weekend_promo': {
      'title': 'Weekend Promo',
      'description': 'Special weekend discount',
      'recurrenceType': 'weekly',
      'recurrenceDay': 6, // Saturday
      'startTime': const TimeOfDay(hour: 12, minute: 0), // 12pm
      'endTime': const TimeOfDay(hour: 15, minute: 0), // 3pm
      'discountType': 'percent',
      'discountValue': 15.0,
    },
    'first_of_month': {
      'title': 'First of Month Special',
      'description': 'Start your month with savings!',
      'recurrenceType': 'monthly',
      'recurrenceDay': 1,
      'startTime': const TimeOfDay(hour: 10, minute: 0), // 10am
      'endTime': const TimeOfDay(hour: 14, minute: 0), // 2pm
      'discountType': 'percent',
      'discountValue': 30.0,
    },
  };

  bool get _isEditMode => widget.recurringCoupon != null;

  @override
  void initState() {
    super.initState();
    _recurrenceDayController.text = _recurrenceDay.toString();
    
    // Pre-fill form if in edit mode
    if (_isEditMode && widget.recurringCoupon != null) {
      _loadRecurringCouponData(widget.recurringCoupon!);
      // Skip template selection step in edit mode - start at Step 2 (Details)
      _currentStep = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _pageController.jumpToPage(1);
        }
      });
    }
    
    _checkLimits();
    _checkSubscriptionBeforeAccess();
    _checkPremiumStatus();
  }

  void _loadRecurringCouponData(RecurringCoupon coupon) {
    final template = coupon.templateData;
    
    // Pre-fill all form fields
    _titleController.text = template.title;
    _descriptionController.text = template.description;
    _discountType = template.discountType;
    _discountValueController.text = template.discountValue.toString();
    _recurrenceType = coupon.recurrenceType;
    _recurrenceDay = coupon.recurrenceDay;
    _startTime = coupon.startTime;
    _endTime = coupon.endTime;
    _recurrenceDayController.text = _recurrenceDay.toString();
    
    if (template.totalLimit != null) {
      _hasLimit = true;
      _totalLimitController.text = template.totalLimit.toString();
    }
    
    if (template.couponCode != null && template.couponCode!.isNotEmpty) {
      _couponCodeController.text = template.couponCode!;
    }
    
    // Store current image URL for display in edit mode
    if (template.imagePath != null && template.imagePath!.isNotEmpty) {
      _currentImageUrl = template.imagePath;
    }
  }

  Future<void> _checkPremiumStatus() async {
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        final subscription = await _subscriptionRepo.getActiveSubscription(restaurant.id);
        if (mounted) {
          setState(() {
            _isPremium = subscription?.planType == 'premium';
          });
        }
      }
    } catch (e) {
      // Silently fail
    }
  }

  Future<void> _checkSubscriptionBeforeAccess() async {
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant == null) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please create a restaurant first before creating recurring coupons.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      final limitInfo = await _subscriptionRepo.checkRecurringCouponLimit(restaurant.id);
      if (!limitInfo.canCreate) {
        if (mounted) {
          // Get subscription to check plan type
          final subscription = await _subscriptionRepo.getActiveSubscription(restaurant.id);
          final isBasicPlan = subscription?.planType == 'basic';
          
          Navigator.pop(context);
          
          // Show dialog with navigation to add-on purchase for basic plan users
          if (isBasicPlan && limitInfo.reason == 'plan_limit') {
            _showAddonRequiredDialog(restaurant.id);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  limitInfo.reason == 'no_subscription'
                      ? 'You need an active subscription to create recurring coupons. Please subscribe to a plan.'
                      : 'You have reached your recurring coupon limit. Remove an existing one or upgrade.',
                ),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 5),
                action: limitInfo.reason == 'no_subscription'
                    ? SnackBarAction(
                        label: 'Subscribe',
                        textColor: Colors.white,
                        onPressed: () {
                          SubscriptionNavigationHelper.navigateToSubscriptionPlans(
                            context,
                            ref,
                            restaurantId: restaurant.id,
                          );
                        },
                      )
                    : null,
              ),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('Error checking subscription: $e');
    }
  }

  void _showAddonRequiredDialog(String restaurantId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.add_circle, color: Colors.blue.shade700, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Add Recurring Coupon Slots',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Basic plan users need to add recurring coupon slots to create recurring coupons.',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'What you\'ll get:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildFeatureItem('2 additional recurring coupon slots'),
                  _buildFeatureItem('\$15 CAD/month'),
                  _buildFeatureItem('Cancel anytime'),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Maybe Later'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              // Navigate to manage subscription screen with add-on focus
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ManageSubscriptionScreen(),
                ),
              ).then((_) {
                // Refresh limit info when returning
                _checkLimits();
              });
            },
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Add Slots Now'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: Colors.blue.shade700, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: Colors.blue.shade900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _checkLimits() async {
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        final limitInfo = await _subscriptionRepo.checkRecurringCouponLimit(restaurant.id);
        setState(() {
          _limitInfo = limitInfo;
        });
      }
    } catch (e) {
      // Silently fail
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _discountValueController.dispose();
    _totalLimitController.dispose();
    _couponCodeController.dispose();
    _recurrenceDayController.dispose();
    super.dispose();
  }

  void _applyTemplate(String templateKey) {
    final template = _quickTemplates[templateKey]!;
    setState(() {
      _selectedTemplate = templateKey;
      _titleController.text = template['title'] as String;
      _descriptionController.text = template['description'] as String;
      _recurrenceType = template['recurrenceType'] as String;
      _recurrenceDay = template['recurrenceDay'] as int? ?? DateTime.now().weekday;
      _startTime = template['startTime'] as TimeOfDay? ?? const TimeOfDay(hour: 17, minute: 0);
      _endTime = template['endTime'] as TimeOfDay? ?? const TimeOfDay(hour: 19, minute: 0);
      _discountType = template['discountType'] as String;
      _discountValueController.text = (template['discountValue'] as double).toString();
      _recurrenceDayController.text = _recurrenceDay.toString();
    });
    _nextStep();
  }

  void _nextStep() {
    if (_currentStep < 3) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _pickImage() async {
    try {
      // Pick image at full quality - no compression or resizing
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        // Removed imageQuality to preserve full image quality
      );
      if (image != null) {
        // Read image bytes for cropping
        final imageBytes = await image.readAsBytes();
        if (!mounted) return;
        
        debugPrint('🖼️ [RecurringCoupon] Starting image crop');
        debugPrint('🖼️ [RecurringCoupon] Image size: ${imageBytes.length} bytes');
        
        // Open the pure Flutter crop screen - free cropping for better user control
        final croppedBytes = await showCropScreen(
          context: context,
          imageBytes: imageBytes,
          title: 'Crop Cover Image',
          // Free cropping - no aspect ratio lock
          aspectRatio: null,
          lockAspectRatio: false,
        );
        
        if (croppedBytes == null) {
          debugPrint('🖼️ [RecurringCoupon] Cropping cancelled by user');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Image cropping was cancelled.'),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 2),
              ),
            );
          }
          return;
        }
        
        debugPrint('🖼️ [RecurringCoupon] ✅ Crop successful, size: ${croppedBytes.length} bytes');
        
        // Show confirmation dialog with preview
        if (!mounted) return;
        
        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => _buildImageConfirmationDialog(
            context: context,
            imagePath: image.path,
            imageBytes: croppedBytes,
          ),
        );

        if (confirmed == true) {
          // Save cropped bytes to temp file for upload
          final tempDir = Directory.systemTemp;
          final tempFile = File('${tempDir.path}/cropped_${DateTime.now().millisecondsSinceEpoch}.jpg');
          await tempFile.writeAsBytes(croppedBytes);
          
          setState(() {
            _coverImage = XFile(tempFile.path);
            _coverImageBytes = croppedBytes;
          });
          
          if (mounted) {
            _showSuccessSnackBar('Image selected successfully!');
          }
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Image selection cancelled.'),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 2),
              ),
            );
          }
        }
      }
    } on PlatformException catch (e) {
      if (e.code == 'photo_access_denied') {
        _showErrorSnackBar('Photo access denied. Please enable photo permissions in settings.');
      } else {
        _showErrorSnackBar('Error accessing gallery: ${e.message ?? e.toString()}');
      }
    } catch (e) {
      _showErrorSnackBar('Error picking image: ${e.toString()}');
    }
  }

  Future<void> _submitForm() async {
    // Validate form fields manually since we're on Step 4 (Form is not in widget tree)
    String? validationError = _validateFormFields();
    if (validationError != null) {
      _showErrorSnackBar(validationError);
      // Navigate back to Step 2 to show validation errors
      _pageController.animateToPage(
        1,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep = 1);
      return;
    }

    // Check subscription limits (only for create mode, not edit)
    if (!_isEditMode && _limitInfo != null && !_limitInfo!.canCreate) {
      // Get subscription to check plan type
      try {
        final restaurant = await ref.read(restaurantByOwnerProvider.future);
        if (restaurant != null) {
          final subscription = await _subscriptionRepo.getActiveSubscription(restaurant.id);
          final isBasicPlan = subscription?.planType == 'basic';
          
          // For basic plan users, show add-on purchase dialog
          if (isBasicPlan && _limitInfo!.reason == 'plan_limit') {
            _showAddonRequiredDialog(restaurant.id);
            return;
          }
        }
      } catch (e) {
        debugPrint('Error checking subscription: $e');
      }
      
      _showErrorSnackBar(
        _limitInfo!.reason == 'no_subscription'
            ? 'You need an active subscription to create recurring coupons'
            : 'You have reached your recurring coupon limit. Remove an existing one or upgrade.',
        action: _limitInfo!.reason == 'no_subscription'
            ? SnackBarAction(
                label: 'Subscribe',
                textColor: Colors.white,
                onPressed: () {
                  SubscriptionNavigationHelper.navigateToSubscriptionPlans(context, ref);
                },
              )
            : null,
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant == null) {
        throw Exception('Restaurant not found. Please create a restaurant first.');
      }

      String? imagePath;
      // Handle image upload/removal
      if (_coverImage != null) {
        // New image selected - upload it
        try {
          final couponId = _isEditMode 
              ? widget.recurringCoupon!.id 
              : const Uuid().v4();
          imagePath = await _imageUploadService.uploadCouponCoverImage(
            imageFile: File(_coverImage!.path),
            imageBytes: _coverImageBytes,
            couponId: couponId,
          );
        } catch (e) {
          throw Exception('Failed to upload image: ${e.toString()}');
        }
      } else if (_isEditMode && widget.recurringCoupon != null) {
        // In edit mode: if _currentImageUrl is null, user removed the image
        // Otherwise, keep existing image
        if (_currentImageUrl != null && _currentImageUrl!.isNotEmpty) {
          imagePath = widget.recurringCoupon!.templateData.imagePath;
        } else {
          // User removed the image - set to null
          imagePath = null;
        }
      }

      // Parse discount value with proper error handling
      double discountValue;
      if (_discountType == 'bogo' || _discountType == 'free_item') {
        discountValue = 0.0; // Default for BOGO and free_item
      } else {
        final discountText = _discountValueController.text.trim();
        if (discountText.isEmpty) {
          throw Exception('Discount value is required');
        }
        discountValue = double.tryParse(discountText) ?? 0;
        if (discountValue <= 0) {
          throw Exception('Discount value must be greater than 0');
        }
        if (_discountType == 'percent' && discountValue > 100) {
          throw Exception('Discount percentage cannot exceed 100%');
        }
      }

      final template = RecurringCouponTemplate(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        discountType: _discountType,
        discountValue: discountValue,
        imagePath: imagePath,
        totalLimit: _hasLimit && _totalLimitController.text.isNotEmpty
            ? int.tryParse(_totalLimitController.text) ?? 0
            : null,
        couponCode: _couponCodeController.text.trim().toUpperCase().isNotEmpty
            ? _couponCodeController.text.trim().toUpperCase()
            : null,
      );

      if (_isEditMode && widget.recurringCoupon != null) {
        // Update existing recurring coupon
        await _recurringCouponService.updateRecurringCoupon(
          widget.recurringCoupon!.id,
          {
            'template_data': template.toJson(),
            'recurrence_type': _recurrenceType,
            'recurrence_day': _recurrenceDay,
            'start_time': '${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}:00',
            'end_time': '${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}:00',
          },
        );

        if (mounted) {
          _showSuccessSnackBar('Recurring coupon updated successfully!');
          await Future.delayed(const Duration(milliseconds: 500));
          if (mounted) {
            Navigator.pop(context, true); // Return true to indicate success
          }
        }
      } else {
        // Create new recurring coupon
        await _recurringCouponService.createRecurringCoupon(
          restaurantId: restaurant.id,
          templateData: template,
          recurrenceType: _recurrenceType,
          recurrenceDay: _recurrenceDay,
          startTime: _startTime,
          endTime: _endTime,
        );

        if (mounted) {
          _showSuccessSnackBar('Recurring coupon template created successfully!');
          await Future.delayed(const Duration(milliseconds: 500));
          if (mounted) {
            Navigator.pop(context, true); // Return true to indicate success
          }
        }
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(
          e,
          _isEditMode ? 'updating recurring coupon' : 'creating recurring coupon',
        );
        _showErrorSnackBar(errorMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String? _validateFormFields() {
    // Validate title
    if (_titleController.text.trim().isEmpty) {
      return 'Please enter a coupon title';
    }
    if (_titleController.text.trim().length < 3) {
      return 'Title must be at least 3 characters long';
    }

    // Validate description
    if (_descriptionController.text.trim().isEmpty) {
      return 'Please enter a description';
    }
    if (_descriptionController.text.trim().length < 10) {
      return 'Description must be at least 10 characters long';
    }

    // Validate discount value (if not BOGO)
    if (_discountType != 'bogo') {
      if (_discountValueController.text.trim().isEmpty) {
        return 'Please enter a discount value';
      }
      final discountValue = double.tryParse(_discountValueController.text.trim());
      if (discountValue == null) {
        return 'Please enter a valid number for discount value';
      }
      if (discountValue <= 0) {
        return 'Discount value must be greater than 0';
      }
      if (_discountType == 'percent' && discountValue > 100) {
        return 'Discount percentage cannot exceed 100%';
      }
      if (_discountType == 'percent' && discountValue < 1) {
        return 'Discount percentage must be at least 1%';
      }
    }

    // Validate usage limit if enabled
    if (_hasLimit) {
      if (_totalLimitController.text.trim().isEmpty) {
        return 'Please enter a usage limit';
      }
      final limit = int.tryParse(_totalLimitController.text.trim());
      if (limit == null || limit <= 0) {
        return 'Usage limit must be a positive number';
      }
    }

    // Validate recurrence day
    if (_recurrenceType == 'monthly' && (_recurrenceDay < 1 || _recurrenceDay > 31)) {
      return 'Day of month must be between 1 and 31';
    }

    // Validate time window
    final startMinutes = _startTime.hour * 60 + _startTime.minute;
    final endMinutes = _endTime.hour * 60 + _endTime.minute;
    if (startMinutes == endMinutes) {
      return 'Start time and end time cannot be the same';
    }

    return null; // All validations passed
  }

  void _showErrorSnackBar(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
        action: action,
      ),
    );
  }

  void _showSuccessSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  String _getRecurrencePreview() {
    if (_recurrenceType == 'weekly') {
      final days = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      return 'Every ${days[_recurrenceDay]} from ${_startTime.format(context)} to ${_endTime.format(context)}';
    } else {
      return 'Monthly on day $_recurrenceDay from ${_startTime.format(context)} to ${_endTime.format(context)}';
    }
  }

  DateTime _getNextCreationDate() {
    final now = DateTime.now();
    final currentTime = TimeOfDay.fromDateTime(now);
    
    if (_recurrenceType == 'weekly') {
      final currentDay = now.weekday;
      
      // If today is the recurrence day and current time < start time, use today
      if (currentDay == _recurrenceDay && 
          (currentTime.hour < _startTime.hour || 
           (currentTime.hour == _startTime.hour && currentTime.minute < _startTime.minute))) {
        return DateTime(
          now.year,
          now.month,
          now.day,
          _startTime.hour,
          _startTime.minute,
        );
      }
      
      // Otherwise, calculate next occurrence
      int daysUntil = (_recurrenceDay - currentDay) % 7;
      if (daysUntil == 0) daysUntil = 7;
      final targetDate = now.add(Duration(days: daysUntil));
      return DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        _startTime.hour,
        _startTime.minute,
      );
    } else {
      // Monthly recurrence
      
      // If today is the recurrence day and current time < start time, use today
      if (now.day == _recurrenceDay && 
          (currentTime.hour < _startTime.hour || 
           (currentTime.hour == _startTime.hour && currentTime.minute < _startTime.minute))) {
        return DateTime(
          now.year,
          now.month,
          now.day,
          _startTime.hour,
          _startTime.minute,
        );
      }
      
      // Otherwise, use next month
      final nextMonth = DateTime(now.year, now.month + 1, 1);
      final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
      final targetDay = _recurrenceDay > lastDay ? lastDay : _recurrenceDay;
      return DateTime(
        nextMonth.year,
        nextMonth.month,
        targetDay,
        _startTime.hour,
        _startTime.minute,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Flexible(
              child: Text(
                _isEditMode ? 'Edit Recurring Coupon' : 'Create Recurring Coupon',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_isPremium) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.shade700,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star,
                      size: 12,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'PREMIUM',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_currentStep + 1) / 4,
            backgroundColor: Colors.grey.shade300,
            valueColor: AlwaysStoppedAnimation<Color>(
              _isPremium ? Colors.amber.shade700 : Theme.of(context).primaryColor,
            ),
          ),
        ),
      ),
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        onPageChanged: (index) {
          setState(() {
            _currentStep = index;
          });
        },
        children: [
          _buildStep1Template(),
          _buildStep2Details(),
          _buildStep3Schedule(),
          _buildStep4Preview(),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 4,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Row(
            children: [
              if (_currentStep > 0)
                Expanded(
                  child: OutlinedButton(
                    onPressed: _previousStep,
                    child: const Text('Back'),
                  ),
                ),
              if (_currentStep > 0) const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _currentStep == 3
                      ? (_isLoading ? null : _submitForm)
                      : _nextStep,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: _isPremium && _currentStep == 3
                        ? Colors.amber.shade700
                        : null,
                    foregroundColor: _isPremium && _currentStep == 3
                        ? Colors.white
                        : null,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isPremium && _currentStep == 3) ...[
                              const Icon(Icons.star, size: 18),
                              const SizedBox(width: 4),
                            ],
                            Text(_currentStep == 3
                                ? (_isEditMode 
                                    ? 'Update Coupon' 
                                    : (_isPremium ? 'Create Premium Coupon' : 'Create Coupon'))
                                : 'Next'),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Step 1: Choose Template
  Widget _buildStep1Template() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSectionCard(
            title: 'Choose a Template',
            icon: Icons.auto_awesome,
            children: [
              Text(
                _isPremium
                    ? 'Premium templates for your recurring promotions'
                    : 'Start with a template or create from scratch',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey.shade600,
                    ),
              ),
              const SizedBox(height: 20),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.85,
                ),
                itemCount: _quickTemplates.length,
                itemBuilder: (context, index) {
                  final entry = _quickTemplates.entries.elementAt(index);
                  final isSelected = _selectedTemplate == entry.key;
                  return InkWell(
                    onTap: () => _applyTemplate(entry.key),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isSelected 
                            ? Theme.of(context).primaryColor.withValues(alpha: 0.1) 
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected 
                              ? Theme.of(context).primaryColor 
                              : Colors.grey.shade300,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            entry.key.contains('weekly') ? Icons.repeat : Icons.calendar_month,
                            color: isSelected 
                                ? Theme.of(context).primaryColor 
                                : Colors.grey.shade600,
                            size: 24,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            entry.value['title'] as String,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isSelected 
                                      ? Theme.of(context).primaryColor 
                                      : null,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Text(
                              entry.value['description'] as String,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Colors.grey.shade600,
                                  ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() => _selectedTemplate = null);
                    _nextStep();
                  },
                  icon: const Icon(Icons.edit),
                  label: const Text('Create from Scratch'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Step 2: Coupon Details
  Widget _buildStep2Details() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Basic Information Section
            _buildSectionCard(
              title: 'Basic Information',
              icon: Icons.info_outline,
              children: [
                TextFormField(
                  controller: _titleController,
                  decoration: InputDecoration(
                    labelText: 'Coupon Title *',
                    hintText: 'e.g., Weekly Pizza Special',
                    prefixIcon: const Icon(Icons.title),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).primaryColor,
                        width: 2,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.red, width: 2),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Title is required';
                    }
                    if (v.trim().length < 3) {
                      return 'Title must be at least 3 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descriptionController,
                  decoration: InputDecoration(
                    labelText: 'Description *',
                    hintText: 'Describe your coupon offer',
                    prefixIcon: const Icon(Icons.description),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).primaryColor,
                        width: 2,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.red, width: 2),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  maxLines: 3,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Description is required';
                    }
                    if (v.trim().length < 10) {
                      return 'Description must be at least 10 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _couponCodeController,
                  decoration: InputDecoration(
                    labelText: 'Coupon Code (Optional)',
                    hintText: 'e.g., WEEKLY25',
                    prefixIcon: const Icon(Icons.qr_code),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).primaryColor,
                        width: 2,
                      ),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Discount Details Section
            _buildSectionCard(
              title: 'Discount Details',
              icon: Icons.discount,
              children: [
                DropdownButtonFormField<String>(
                  value: _discountType,
                  decoration: InputDecoration(
                    labelText: 'Discount Type *',
                    prefixIcon: const Icon(Icons.local_offer),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).primaryColor,
                        width: 2,
                      ),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'percent', child: Text('Percentage Off')),
                    DropdownMenuItem(value: 'fixed', child: Text('Fixed Amount Off')),
                    DropdownMenuItem(value: 'bogo', child: Text('Buy One Get One')),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _discountType = v!;
                      if (v == 'bogo') {
                        _discountValueController.clear();
                      }
                    });
                  },
                ),
                if (_discountType != 'bogo') ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _discountValueController,
                    decoration: InputDecoration(
                      labelText: _discountType == 'percent' ? 'Discount Percentage *' : 'Discount Amount (CAD) *',
                      hintText: _discountType == 'percent' ? 'e.g., 25' : 'e.g., 10.00',
                      prefixIcon: Icon(
                        _discountType == 'percent' ? Icons.percent : Icons.attach_money,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: Theme.of(context).primaryColor,
                          width: 2,
                        ),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.red, width: 2),
                      ),
                      filled: true,
                      fillColor: Colors.grey.shade50,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      if (v == null || v.isEmpty) {
                        return 'Discount value is required';
                      }
                      final val = double.tryParse(v);
                      if (val == null) {
                        return 'Please enter a valid number';
                      }
                      if (_discountType == 'percent') {
                        if (val < 1 || val > 100) {
                          return 'Must be between 1 and 100';
                        }
                      } else {
                        if (val <= 0) {
                          return 'Must be greater than 0';
                        }
                      }
                      return null;
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            
            // Usage Settings Section
            _buildSectionCard(
              title: 'Usage Settings',
              icon: Icons.settings,
              children: [
                SwitchListTile(
                  title: const Text('Set Usage Limit'),
                  subtitle: const Text('Limit total redemptions per instance'),
                  value: _hasLimit,
                  onChanged: (v) => setState(() => _hasLimit = v),
                  contentPadding: EdgeInsets.zero,
                ),
                if (_hasLimit) ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _totalLimitController,
                    decoration: InputDecoration(
                      labelText: 'Usage Limit *',
                      hintText: 'e.g., 100',
                      prefixIcon: const Icon(Icons.numbers),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: Theme.of(context).primaryColor,
                          width: 2,
                        ),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.red, width: 2),
                      ),
                      filled: true,
                      fillColor: Colors.grey.shade50,
                    ),
                    keyboardType: TextInputType.number,
                    validator: _hasLimit
                        ? (v) {
                            if (v == null || v.isEmpty) {
                              return 'Usage limit is required';
                            }
                            final val = int.tryParse(v);
                            if (val == null) {
                              return 'Please enter a valid number';
                            }
                            if (val <= 0) {
                              return 'Must be a positive number';
                            }
                            return null;
                          }
                        : null,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            
            // Cover Image Section
            _buildCoverImageSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    color: Theme.of(context).colorScheme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildCoverImageSection() {
    final hasNewImage = _coverImage != null;
    final hasCurrentImage = _currentImageUrl != null && _currentImageUrl!.isNotEmpty;
    final hasImage = hasNewImage || hasCurrentImage;
    
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ExpansionTile(
        initiallyExpanded: !hasImage,
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        leading: Icon(
          Icons.image_outlined,
          color: hasImage ? Colors.green : Theme.of(context).colorScheme.primary,
        ),
        title: Row(
          children: [
            const Flexible(
              child: Text(
                'Coupon Cover Image',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '(Optional)',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.normal,
              ),
            ),
            if (hasImage) ...[
              const SizedBox(width: 6),
              const Icon(Icons.check_circle, color: Colors.green, size: 16),
            ],
          ],
        ),
        subtitle: hasImage
            ? Text(
                hasNewImage ? 'New image selected' : 'Current image',
                style: const TextStyle(fontSize: 12, color: Colors.green),
              )
            : const Text(
                'Add a cover image to make your coupon stand out',
                style: TextStyle(fontSize: 12),
              ),
        children: [
          if (hasNewImage) ...[
            Container(
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(_coverImage!.path),
                  fit: BoxFit.cover,
                  width: double.infinity,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ] else if (hasCurrentImage) ...[
            Container(
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  _currentImageUrl!,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Container(
                      color: Colors.grey.shade200,
                      child: Center(
                        child: CircularProgressIndicator(
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                              : null,
                        ),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: Colors.grey.shade200,
                      child: const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.broken_image, size: 48, color: Colors.grey),
                            SizedBox(height: 8),
                            Text(
                              'Failed to load image',
                              style: TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(Icons.image),
                  label: Text(hasImage ? 'Change Image' : 'Select Image'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: Theme.of(context).primaryColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              if (hasImage) ...[
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _coverImage = null;
                      _coverImageBytes = null;
                      // In edit mode, clearing the image means we want to remove it
                      if (_isEditMode) {
                        _currentImageUrl = null;
                      }
                    });
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: const BorderSide(color: Colors.red),
                    foregroundColor: Colors.red,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // Step 3: Schedule
  Widget _buildStep3Schedule() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Recurrence Type Section
          _buildSectionCard(
            title: 'Recurrence Type',
            icon: Icons.repeat,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'weekly',
                    label: Text('Weekly'),
                    icon: Icon(Icons.repeat),
                  ),
                  ButtonSegment(
                    value: 'monthly',
                    label: Text('Monthly'),
                    icon: Icon(Icons.calendar_month),
                  ),
                ],
                selected: {_recurrenceType},
                onSelectionChanged: (Set<String> newSelection) {
                  setState(() {
                    _recurrenceType = newSelection.first;
                    if (_recurrenceType == 'weekly') {
                      _recurrenceDay = DateTime.now().weekday;
                    } else {
                      _recurrenceDay = DateTime.now().day;
                    }
                    _recurrenceDayController.text = _recurrenceDay.toString();
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Day Selection Section
          if (_recurrenceType == 'weekly')
            _buildSectionCard(
              title: 'Day of Week',
              icon: Icons.calendar_today,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(7, (index) {
                    final day = index + 1;
                    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
                    final isSelected = _recurrenceDay == day;
                    return FilterChip(
                      label: Text(days[index]),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _recurrenceDay = day;
                            _recurrenceDayController.text = day.toString();
                          });
                        }
                      },
                      selectedColor: Theme.of(context).primaryColor.withValues(alpha: 0.2),
                      checkmarkColor: Theme.of(context).primaryColor,
                    );
                  }),
                ),
              ],
            )
          else
            _buildSectionCard(
              title: 'Day of Month',
              icon: Icons.calendar_today,
              children: [
                TextFormField(
                  controller: _recurrenceDayController,
                  decoration: InputDecoration(
                    labelText: 'Day (1-31)',
                    hintText: 'e.g., 1 for 1st of month',
                    helperText: 'The day of each month when the coupon will be created',
                    prefixIcon: const Icon(Icons.calendar_today),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).primaryColor,
                        width: 2,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.red, width: 2),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (v) {
                    final day = int.tryParse(v);
                    if (day != null && day >= 1 && day <= 31) {
                      setState(() {
                        _recurrenceDay = day;
                      });
                    }
                  },
                ),
              ],
            ),
          const SizedBox(height: 16),
          
          // Time Window Section
          _buildSectionCard(
            title: 'Active Time Window',
            icon: Icons.access_time,
            children: [
              Text(
                'When should the coupon be active on the selected day?',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.grey.shade600,
                    ),
              ),
              const SizedBox(height: 16),
              // Start Time
              ListTile(
                leading: const Icon(Icons.play_arrow, color: Colors.green),
                title: const Text('Start Time'),
                subtitle: Text(
                  _startTime.format(context),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _startTime,
                    helpText: 'Select start time',
                  );
                  if (picked != null) {
                    setState(() {
                      _startTime = picked;
                      // Ensure end time is after start time
                      if (_endTime.hour * 60 + _endTime.minute <= picked.hour * 60 + picked.minute) {
                        _endTime = TimeOfDay(
                          hour: (picked.hour + 2) % 24,
                          minute: picked.minute,
                        );
                      }
                    });
                  }
                },
              ),
              const Divider(),
              // End Time
              ListTile(
                leading: const Icon(Icons.stop, color: Colors.red),
                title: const Text('End Time'),
                subtitle: Text(
                  _endTime.format(context),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _endTime,
                    helpText: 'Select end time',
                  );
                  if (picked != null) {
                    final startMinutes = _startTime.hour * 60 + _startTime.minute;
                    final endMinutes = picked.hour * 60 + picked.minute;
                    if (endMinutes <= startMinutes) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('End time must be after start time'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }
                    setState(() {
                      _endTime = picked;
                    });
                  }
                },
              ),
              const SizedBox(height: 8),
              Text(
                'Note: The coupon will only be active during this time window on the selected day.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.grey.shade600,
                      fontStyle: FontStyle.italic,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Step 4: Preview
  Widget _buildStep4Preview() {
    final nextDate = _getNextCreationDate();
    final dateFormat = DateFormat('MMM dd, yyyy');
    final daysUntil = nextDate.difference(DateTime.now()).inDays;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Coupon Preview Card
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: _isPremium ? Colors.amber.shade200 : Colors.grey.shade200,
                width: _isPremium ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_coverImage != null)
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    child: Stack(
                      children: [
                        Image.file(
                          File(_coverImage!.path),
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                        if (_isPremium)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade700,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'PREMIUM',
                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 9,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Discount Badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _isPremium ? Colors.amber.shade700 : const Color(0xFFFF6B35),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isPremium ? Icons.star : Icons.local_offer,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _discountType == 'percent'
                                    ? '${_discountValueController.text}% OFF'
                                    : _discountType == 'fixed'
                                        ? '\$${_discountValueController.text} OFF'
                                        : 'Buy One Get One',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Title
                      Text(
                        _titleController.text.isEmpty ? 'Coupon Title' : _titleController.text,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      // Description
                      Text(
                        _descriptionController.text.isEmpty
                            ? 'Coupon description will appear here'
                            : _descriptionController.text,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.grey.shade600,
                              height: 1.4,
                            ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Schedule Summary Section
          _buildSectionCard(
            title: 'Schedule Summary',
            icon: Icons.schedule,
            children: [
                  _buildPreviewInfoRow(
                    Icons.repeat,
                    'Recurrence',
                    _getRecurrencePreview(),
                    Colors.purple,
                  ),
                  const SizedBox(height: 16),
                  _buildPreviewInfoRow(
                    Icons.calendar_today,
                    'Next Creation',
                    daysUntil <= 0
                        ? 'Today (${dateFormat.format(nextDate)})'
                        : daysUntil == 1
                            ? 'Tomorrow (${dateFormat.format(nextDate)})'
                            : 'In $daysUntil days (${dateFormat.format(nextDate)})',
                    daysUntil <= 3 ? Colors.orange : Colors.blue,
                  ),
                  const SizedBox(height: 16),
                  _buildPreviewInfoRow(
                    Icons.timer,
                    'Duration',
                    '${_startTime.format(context)} - ${_endTime.format(context)}',
                    Colors.teal,
                  ),
                  if (_hasLimit && _totalLimitController.text.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _buildPreviewInfoRow(
                      Icons.info_outline,
                      'Usage Limit',
                      '${_totalLimitController.text} uses per instance',
                      Colors.indigo,
                    ),
                  ],
                  if (_couponCodeController.text.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _buildPreviewInfoRow(
                      Icons.tag,
                      'Coupon Code',
                      _couponCodeController.text.toUpperCase(),
                      Colors.green,
                    ),
                  ],
            ],
          ),
          if (_limitInfo != null) ...[
            const SizedBox(height: 16),
            _buildLimitInfoCard(),
          ],
          if (_isPremium) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.shade200, width: 2),
              ),
              child: Row(
                children: [
                  Icon(Icons.star, color: Colors.amber.shade700, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Premium Recurring Coupon',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Colors.amber.shade900,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Your recurring coupon will be automatically created on schedule',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Colors.amber.shade800,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreviewInfoRow(IconData icon, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLimitInfoCard() {
    if (_limitInfo == null) return const SizedBox.shrink();

    final canCreate = _limitInfo!.canCreate;
    final remaining = _limitInfo!.remaining;
    final used = _limitInfo!.used;
    final limit = _limitInfo!.limit;

    return Card(
      color: canCreate ? Colors.blue.shade50 : Colors.orange.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(
              canCreate ? Icons.info_outline : Icons.warning_amber,
              color: canCreate ? Colors.blue : Colors.orange,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    canCreate
                        ? 'Recurring Coupon Slots Available'
                        : 'Recurring Coupon Limit Reached',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    canCreate
                        ? '$remaining of $limit slots remaining'
                        : 'You have $used active recurring coupons. Remove one to create more.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageConfirmationDialog({
    required BuildContext context,
    required String imagePath,
    required Uint8List imageBytes,
  }) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: screenHeight * 0.9,
          maxWidth: screenWidth * 0.95,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header - Fixed height
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                color: primaryColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.image, color: Colors.white, size: 28),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Confirm Your Image',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 24),
                    onPressed: () => Navigator.of(context).pop(false),
                    tooltip: 'Cancel',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
            // Image Preview - Responsive and scrollable
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Large, responsive image preview
                    Container(
                      width: double.infinity,
                      constraints: BoxConstraints(
                        maxHeight: screenHeight * 0.5,
                        minHeight: 200,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: primaryColor, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(alpha: 0.3),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.memory(
                            imageBytes,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.broken_image, size: 64, color: Colors.grey),
                                      SizedBox(height: 12),
                                      Text(
                                        'Failed to load image',
                                        style: TextStyle(
                                          fontSize: 16,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Info text with better styling
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.blue.shade200, width: 1),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'Review your cropped image',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  color: Colors.blue.shade900,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Make sure the image looks good before confirming',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.blue.shade700,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Action Buttons - ALWAYS VISIBLE AT BOTTOM (Fixed)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // PRIMARY CONFIRM BUTTON - LARGE AND PROMINENT
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 6,
                        shadowColor: Colors.green.shade800,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(25),
                            ),
                            child: const Icon(
                              Icons.check_circle,
                              size: 28,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'USE THIS IMAGE',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Cancel button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        side: BorderSide(color: Colors.grey.shade400, width: 2),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
