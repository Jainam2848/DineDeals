import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/providers.dart';
import '../../../core/utils/validators.dart';
import '../../../services/shared/image_upload_service.dart';
import '../../../services/subscription/subscription_repository.dart';
import '../../../models/subscription.dart';
import '../../../utils/date_time_helper.dart';
import '../../../utils/error_message_helper.dart';
import '../../../utils/subscription_navigation_helper.dart';
import '../../../widgets/crop_image_screen.dart';

class CreateCouponScreen extends ConsumerStatefulWidget {
  const CreateCouponScreen({super.key});

  @override
  ConsumerState<CreateCouponScreen> createState() => _CreateCouponScreenState();
}

class _CreateCouponScreenState extends ConsumerState<CreateCouponScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _discountValueController = TextEditingController();
  final _totalLimitController = TextEditingController();
  final _couponCodeController = TextEditingController(); // Add this
  final _titleFocusNode = FocusNode();

  String _discountType = 'percent';
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 30));
  bool _isActive = true;
  bool _isLoading = false;
  bool _hasLimit = false;
  bool _showPreview = false;
  int?
  _selectedQuickDuration; // Track selected quick duration (null = none selected)

  final ImagePicker _imagePicker = ImagePicker();
  final ImageUploadService _imageUploadService = ImageUploadService();
  final SubscriptionRepository _subscriptionRepo = SubscriptionRepository();
  XFile? _coverImage;
  Uint8List? _coverImageBytes;
  CouponLimitInfo? _limitInfo;

  // Field validation states
  bool _isTitleValid = false;
  bool _isDiscountValueValid = false;
  bool _isLimitValid = false;
  bool _isDescriptionValid = false;
  bool _isCouponCodeValid = false;

  // Debounce timers for validation
  Timer? _titleValidationTimer;
  Timer? _discountValidationTimer;
  Timer? _limitValidationTimer;

  // Auto-save draft
  Timer? _autoSaveTimer;
  bool _isDraftSaved = false;

  // Focus timer for delayed focus operations
  Timer? _focusTimer;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_checkTitleValidity);
    _titleController.addListener(_updateProgress);
    _descriptionController.addListener(_updateProgress);
    _discountValueController.addListener(_checkDiscountValueValidity);
    _discountValueController.addListener(_updateProgress);
    _totalLimitController.addListener(_checkLimitValidity);
    _titleController.addListener(_onFormChanged);
    _descriptionController.addListener(_onFormChanged);
    _discountValueController.addListener(_onFormChanged);

    // Auto-focus title field after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _titleFocusNode.requestFocus();
    });

    _loadDraft(); // Load saved draft if exists
    _loadLimitInfo(); // Load subscription limit info
    _checkSubscriptionBeforeAccess(); // Check subscription before allowing access
  }

  Future<void> _checkSubscriptionBeforeAccess() async {
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant == null) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please create a restaurant first before creating coupons.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      final limitInfo = await _subscriptionRepo.checkCouponCreationLimit(restaurant.id);
      if (!limitInfo.hasSubscription || !limitInfo.canCreate) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                limitInfo.hasSubscription
                    ? 'You have reached your coupon creation limit. Upgrade to Premium for unlimited coupons.'
                    : 'You need an active subscription to create coupons. Please subscribe to a plan.',
              ),
              backgroundColor: Colors.orange,
              action: SnackBarAction(
                label: 'Subscribe',
                textColor: Colors.white,
                onPressed: () {
                  SubscriptionNavigationHelper.navigateToSubscriptionPlans(
                    context,
                    ref,
                    restaurantId: restaurant.id,
                  );
                },
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error checking subscription: $e');
      // Allow access if check fails (graceful degradation)
    }
  }

  Future<void> _loadLimitInfo() async {
    try {
      final restaurant = await ref.read(restaurantByOwnerProvider.future);
      if (restaurant != null) {
        final limitInfo = await _subscriptionRepo.checkCouponCreationLimit(restaurant.id);
        if (mounted) {
          setState(() {
            _limitInfo = limitInfo;
          });
        }
      }
    } catch (e) {
      // Silently fail - will show error when creating
      debugPrint('Error loading limit info: $e');
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _discountValueController.dispose();
    _totalLimitController.dispose();
    _couponCodeController.dispose();
    _titleFocusNode.dispose();
    _titleValidationTimer?.cancel();
    _discountValidationTimer?.cancel();
    _limitValidationTimer?.cancel();
    _autoSaveTimer?.cancel();
    _focusTimer?.cancel();
    super.dispose();
  }

  void _updateProgress() {
    // Trigger rebuild to update progress bar
    setState(() {});
  }

  void _checkTitleValidity() {
    // Debounce validation - wait 300ms after user stops typing
    _titleValidationTimer?.cancel();
    _titleValidationTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final isValid = _titleController.text.trim().isNotEmpty;
      if (_isTitleValid != isValid) {
        setState(() => _isTitleValid = isValid);
      }
    });
  }

  void _checkDiscountValueValidity() {
    // Debounce validation - wait 300ms after user stops typing
    _discountValidationTimer?.cancel();
    _discountValidationTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (_discountType == 'bogo' || _discountType == 'free_item') {
        if (_isDiscountValueValid != true) {
          setState(() => _isDiscountValueValid = true);
        }
        return;
      }
      final value = _discountValueController.text.trim();
      if (value.isEmpty) {
        if (_isDiscountValueValid != false) {
          setState(() => _isDiscountValueValid = false);
        }
        return;
      }
      final discount = double.tryParse(value);
      if (discount == null) {
        if (_isDiscountValueValid != false) {
          setState(() => _isDiscountValueValid = false);
        }
        return;
      }
      final isValid =
          (_discountType == 'percent' && discount > 0 && discount <= 100) ||
          (_discountType == 'fixed' && discount > 0);
      if (_isDiscountValueValid != isValid) {
        setState(() => _isDiscountValueValid = isValid);
      }
    });
  }

  void _checkLimitValidity() {
    // Debounce validation - wait 300ms after user stops typing
    _limitValidationTimer?.cancel();
    _limitValidationTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (!_hasLimit) {
        if (_isLimitValid != true) {
          setState(() => _isLimitValid = true);
        }
        return;
      }
      final value = _totalLimitController.text.trim();
      if (value.isEmpty) {
        if (_isLimitValid != false) {
          setState(() => _isLimitValid = false);
        }
        return;
      }
      final limit = int.tryParse(value);
      final isValid = limit != null && limit > 0;
      if (_isLimitValid != isValid) {
        setState(() => _isLimitValid = isValid);
      }
    });
  }

  Future<void> _selectDate(
    BuildContext context,
    bool isStartDate, {
    bool autoAdvance = false,
  }) async {
    // Haptic feedback (only on user-initiated taps, not auto-advance)
    if (!autoAdvance) {
      HapticFeedback.lightImpact();
    }

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStartDate ? _startDate : _endDate,
      firstDate: isStartDate
          ? DateTime.now()
          : _startDate, // End date cannot be before start
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: isStartDate ? 'Select Start Date' : 'Select End Date',
    );

    if (picked != null) {
      setState(() {
        if (isStartDate) {
          _startDate = picked;
          // If end date is now before start, adjust it
          if (_endDate.isBefore(_startDate)) {
            _endDate = _startDate.add(const Duration(days: 30));
          }
          // Clear quick duration selection when manually changing dates
          _selectedQuickDuration = null;
        } else {
          _endDate = picked;
          // Clear quick duration selection when manually changing dates
          _selectedQuickDuration = null;
        }
        _updateProgress();
      });

      // Auto-advance: if start date was selected, automatically open end date picker
      if (isStartDate && mounted && !autoAdvance) {
        // Small delay to allow UI to update
        await Future.delayed(const Duration(milliseconds: 300));
        if (mounted) {
          _selectDate(context, false, autoAdvance: true);
        }
      }
    }
  }

  Future<void> _createCoupon() async {
    if (!_formKey.currentState!.validate()) return;
    
    // Validate coupon dates
    final dateError = Validators.validateCouponDates(
      startDate: _startDate,
      endDate: _endDate,
    );
    if (dateError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(dateError),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Directly fetch the restaurant from the service to ensure we get the latest data
      // This bypasses any provider cache issues
      final dashboardService = ref.read(restaurantDashboardServiceProvider);
      debugPrint('🔍 Fetching restaurant for coupon creation...');
      final restaurant = await dashboardService.getRestaurantByOwner();

      debugPrint(
        '📊 Restaurant fetch result: ${restaurant != null ? "Found (${restaurant.id})" : "NOT FOUND"}',
      );

      if (restaurant == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please create your restaurant profile first'),
              backgroundColor: Colors.red,
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      debugPrint(
        '✅ Restaurant found, creating coupon for restaurant: ${restaurant.id}',
      );

      final couponId = const Uuid().v4();
      String? coverImageUrl;

      if (_coverImage != null) {
        try {
          coverImageUrl = await _imageUploadService.uploadCouponCoverImage(
            imageFile: kIsWeb ? null : File(_coverImage!.path),
            imageBytes: kIsWeb ? _coverImageBytes : null,
            couponId: couponId,
          );
        } catch (e) {
          if (mounted) {
            final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'uploading coupon image');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(errorMessage),
                backgroundColor: Colors.orange,
              ),
            );
          }
        }
      }

      // Parse discount value - handle free_item and bogo types
      double discountValue;
      if (_discountType == 'bogo' || _discountType == 'free_item') {
        discountValue = 0.0; // Default value for BOGO and free item
      } else {
        discountValue = double.parse(_discountValueController.text);
      }

      final couponData = {
        'id': couponId,
        'restaurant_id': restaurant.id,
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'discount_type': _discountType,
        'discount_value': discountValue,
        'start_at': _startDate.toIso8601String(),
        'end_at': _endDate.toIso8601String(),
        'is_active': _isActive,
        'coupon_code': _couponCodeController.text
            .trim()
            .toUpperCase(), // Add this
        if (_hasLimit && _totalLimitController.text.isNotEmpty)
          'total_limit': int.parse(_totalLimitController.text),
        if (coverImageUrl != null) 'image_path': coverImageUrl,
      };

      final repository = ref.read(couponRepositoryProvider);
      await repository.createCoupon(couponData);

      // Invalidate providers to refresh lists (both restaurant and user side)
      ref.invalidate(currentRestaurantCouponsProvider);
      ref.invalidate(restaurantDashboardStatsProvider);
      // Also invalidate user-side providers so they refresh
      ref.invalidate(couponsProvider);
      ref.invalidate(filteredCouponsProvider(null));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Coupon created successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'creating coupon');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String? _validateDiscountValue(String? value) {
    if (value == null || value.isEmpty) {
      return _discountType == 'percent'
          ? 'Enter a percentage (e.g., 25 for 25% off)'
          : 'Enter an amount (e.g., 10.00 for \$10 off)';
    }
    final discount = double.tryParse(value);
    if (discount == null) {
      return _discountType == 'percent'
          ? 'Enter a number like 25 (not text)'
          : 'Enter a number like 10.00 (not text)';
    }
    if (_discountType == 'percent' && (discount <= 0 || discount > 100)) {
      return 'Enter 1-100 (e.g., 25 for 25% off)';
    }
    if (_discountType == 'fixed' && discount <= 0) {
      return 'Enter amount > 0 (e.g., 10.00)';
    }
    return null;
  }

  String? _validateTitle(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter a title (e.g., "25% Off Any Large Pizza")';
    }
    return null;
  }

  String? _validateLimit(String? value) {
    if (!_hasLimit) return null;
    if (value == null || value.isEmpty) {
      return 'Enter a number (e.g., 100)';
    }
    final limit = int.tryParse(value);
    if (limit == null || limit <= 0) {
      return 'Enter a positive number (e.g., 100)';
    }
    return null;
  }

  String? _validateCouponCode(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter a coupon code';
    }
    if (value.trim().length < 3) {
      return 'Code must be at least 3 characters';
    }
    if (value.trim().length > 20) {
      return 'Code must be 20 characters or less';
    }
    // Only allow alphanumeric and dashes
    if (!RegExp(r'^[A-Z0-9-]+$').hasMatch(value.trim().toUpperCase())) {
      return 'Only uppercase letters, numbers, and dashes allowed';
    }
    return null;
  }

  // Format date consistently as "19 Dec 2025" (no comma)
  String _formatDateDisplay(DateTime date) {
    return '${date.day} ${_getMonthName(date.month)} ${date.year}';
  }

  void _setQuickDate(int days) {
    // Haptic feedback
    HapticFeedback.lightImpact();

    setState(() {
      // Toggle: if already selected, unselect it (reset to default 30 days)
      if (_selectedQuickDuration == days) {
        _selectedQuickDuration = null;
        _endDate = _startDate.add(const Duration(days: 30));
      } else {
        // Set quick duration and compute End = Start + duration
        _selectedQuickDuration = days;
        _endDate = _startDate.add(Duration(days: days));
      }
      _updateProgress();
    });
  }

  void _resetForm() {
    // Haptic feedback
    HapticFeedback.mediumImpact();

    // Show confirmation dialog
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Form'),
        content: const Text(
          'Are you sure you want to clear all form data? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _performReset();
            },
            child: const Text('Reset', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _performReset() {
    // Clear all text fields first
    _titleController.clear();
    _descriptionController.clear();
    _discountValueController.clear();
    _totalLimitController.clear();
    _couponCodeController.clear(); // Add this

    setState(() {
      // Reset to defaults
      _discountType = 'percent';
      _startDate = DateTime.now();
      _endDate = DateTime.now().add(const Duration(days: 30));
      _isActive = true;
      _hasLimit = false;
      _showPreview = false;
      _selectedQuickDuration = null;
      _coverImage = null;
      _coverImageBytes = null;

      // Reset validation states
      _isTitleValid = false;
      _isDiscountValueValid = false;
      _isLimitValid = false;
    });

    // Clear form validation state
    _formKey.currentState?.reset();

    // Trigger validation updates to reflect cleared state
    _checkTitleValidity();
    _checkDiscountValueValidity();
    _checkLimitValidity();
    _updateProgress();

    // Refocus title field after reset
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusTimer?.cancel();
        _focusTimer = Timer(const Duration(milliseconds: 100), () {
          if (mounted) {
            _titleFocusNode.requestFocus();
          }
        });
      }
    });

    // Show confirmation
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Form reset successfully'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _pickCoverImage(ImageSource source) async {
    try {
      // Request permissions before picking image
      if (!kIsWeb) {
        PermissionStatus permissionStatus;
        
        if (source == ImageSource.camera) {
          permissionStatus = await Permission.camera.request();
          if (!permissionStatus.isGranted) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Camera permission is required to take photos'),
                  backgroundColor: Colors.orange,
                  action: SnackBarAction(
                    label: 'Settings',
                    onPressed: openAppSettings,
                  ),
                ),
              );
            }
            return;
          }
        } else {
          // For gallery, use photos permission (works for both iOS and Android 13+)
          // For Android < 13, permission_handler will automatically use storage permission
          permissionStatus = await Permission.photos.request();
          if (!permissionStatus.isGranted) {
            // Try storage permission for older Android versions
            if (Platform.isAndroid) {
              permissionStatus = await Permission.storage.request();
            }
            // iOS: Permission.photos is the only option, show error if denied
            if (!permissionStatus.isGranted) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Photo library permission is required to select images'),
                    backgroundColor: Colors.orange,
                    action: SnackBarAction(
                      label: 'Settings',
                      onPressed: openAppSettings,
                    ),
                  ),
                );
              }
              return;
            }
          }
        }
      }

      // Pick image at full quality - no compression or resizing
      final XFile? image = await _imagePicker.pickImage(
        source: source,
        // Removed maxWidth, maxHeight, and imageQuality to preserve full image quality
      );

      if (image == null) return;
      
      // Read image bytes for cropping
      final imageBytes = await image.readAsBytes();
      if (!mounted) return;
      
      debugPrint('🖼️ [CropImage] Starting image crop');
      debugPrint('🖼️ [CropImage] Image size: ${imageBytes.length} bytes');
      
      // Open the pure Flutter crop screen - no native code issues!
      final croppedBytes = await showCropScreen(
        context: context,
        imageBytes: imageBytes,
        title: 'Crop Cover Image',
        // Free cropping - no aspect ratio lock
        aspectRatio: null,
        lockAspectRatio: false,
      );
      
      if (croppedBytes == null) {
        debugPrint('🖼️ [CropImage] Cropping cancelled by user');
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
      
      debugPrint('🖼️ [CropImage] ✅ Crop successful, size: ${croppedBytes.length} bytes');
      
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Image selected successfully!',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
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
    } catch (e) {
      if (!mounted) return;
      final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'picking cover image');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildCoverImageSection() {
    final colorScheme = Theme.of(context).colorScheme;
    final hasImage = _coverImage != null;

    return ExpansionTile(
      initiallyExpanded: !hasImage,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      backgroundColor: Colors.white,
      collapsedBackgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      collapsedShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      leading: Icon(
        Icons.image_outlined,
        color: hasImage ? Colors.green : colorScheme.primary,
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
          ? const Text(
              'Image selected',
              style: TextStyle(fontSize: 12, color: Colors.green),
            )
          : const Text(
              'Add a cover image to make your coupon stand out',
              style: TextStyle(fontSize: 12),
            ),
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasImage)
                Container(
                  height: 160,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.primary.withOpacity(0.4),
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: kIsWeb
                        ? (_coverImageBytes != null
                              ? Image.memory(
                                  _coverImageBytes!,
                                  width: double.infinity,
                                  height: 160,
                                  fit: BoxFit.cover,
                                )
                              : const SizedBox.expand())
                        : Image.file(
                            File(_coverImage!.path),
                            width: double.infinity,
                            height: 160,
                            fit: BoxFit.cover,
                          ),
                  ),
                )
              else
                Container(
                  height: 140,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.grey.shade300,
                      style: BorderStyle.solid,
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.image_outlined,
                          size: 48,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No image selected',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '16:9 ratio • 1200x675px recommended',
                          style: TextStyle(
                            color: Colors.grey.shade500,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Gallery'),
                      onPressed: _isLoading
                          ? null
                          : () => _pickCoverImage(ImageSource.gallery),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: colorScheme.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('Camera'),
                      onPressed: _isLoading || kIsWeb
                          ? null
                          : () => _pickCoverImage(ImageSource.camera),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
              if (hasImage) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () {
                            setState(() {
                              _coverImage = null;
                              _coverImageBytes = null;
                            });
                          },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Remove'),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // Calculate completion percentage based on form fields
  double _calculateProgress() {
    int completedFields = 0;
    int totalFields = 4;

    // Field 1: Title (required)
    if (_titleController.text.trim().isNotEmpty) {
      completedFields++;
    }

    // Field 2: Discount value (required, except for BOGO and Free Item)
    if (_discountType == 'bogo' ||
        _discountType == 'free_item' ||
        _discountValueController.text.trim().isNotEmpty) {
      completedFields++;
    }

    // Field 3: Dates (check if dates are customized from defaults)
    final defaultStart = DateTime.now();
    final defaultEnd = DateTime.now().add(const Duration(days: 30));
    final startDateOnly = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
    );
    final endDateOnly = DateTime(_endDate.year, _endDate.month, _endDate.day);
    final defaultStartOnly = DateTime(
      defaultStart.year,
      defaultStart.month,
      defaultStart.day,
    );
    final defaultEndOnly = DateTime(
      defaultEnd.year,
      defaultEnd.month,
      defaultEnd.day,
    );

    if (startDateOnly != defaultStartOnly || endDateOnly != defaultEndOnly) {
      completedFields++;
    }

    // Field 4: Settings (at least one setting changed from default)
    // Default: _isActive = true, _hasLimit = false
    // If limit is enabled or active is false, consider it "completed"
    if (_hasLimit || !_isActive) {
      completedFields++;
    } else {
      // If description is filled, consider settings as "completed" (optional field)
      if (_descriptionController.text.trim().isNotEmpty) {
        completedFields++;
      }
    }

    return completedFields / totalFields;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create New Coupon'),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reset Form',
            onPressed: _isLoading ? null : _resetForm,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // REMOVED: Header Section
              // REMOVED: const SizedBox(height: 24),

              // Progress Bar
              _buildProgressBar(),
              const SizedBox(height: 24),
              
              // Subscription Limit Info
              if (_limitInfo != null) ...[
                _buildLimitInfoCard(),
                const SizedBox(height: 16),
              ],

              // Cover Image Section
              _buildCoverImageSection(),
              const SizedBox(height: 24),

              // Basic Information Section (ONLY ONCE)
              RepaintBoundary(
                child: _buildSectionCard(
                  title: 'Basic Information',
                  icon: Icons.info_outline,
                  children: [
                    _buildTextField(
                      controller: _titleController,
                      label: 'Coupon Title',
                      hint: 'e.g., 25% Off Any Large Pizza',
                      icon: Icons.title,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a title';
                        }
                        return null;
                      },
                      isValid: _isTitleValid,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _descriptionController,
                      label: 'Description',
                      hint: 'Describe your offer in detail',
                      icon: Icons.description,
                      maxLines: 3,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a description';
                        }
                        return null;
                      },
                      isValid: _isDescriptionValid,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _couponCodeController,
                      label: 'Coupon Code',
                      hint: 'e.g., PIZZA25',
                      icon: Icons.qr_code,
                      validator: _validateCouponCode,
                      textCapitalization: TextCapitalization.characters,
                      isValid: _isCouponCodeValid,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Discount Details Section
              RepaintBoundary(
                child: _buildSectionCard(
                  title: 'Discount Details',
                  icon: Icons.discount,
                  children: [
                    _buildDiscountTypeSelector(),
                    const SizedBox(height: 16),
                    if (_discountType != 'bogo' && _discountType != 'free_item')
                      _buildTextField(
                        controller: _discountValueController,
                        label: _discountType == 'percent'
                            ? 'Discount Percentage'
                            : 'Discount Amount (\$)',
                        hint: _discountType == 'percent' ? '25' : '10.00',
                        icon: _discountType == 'percent'
                            ? Icons.percent
                            : Icons.attach_money,
                        keyboardType: TextInputType.number,
                        validator: _validateDiscountValue,
                        isValid: _isDiscountValueValid,
                      )
                    else if (_discountType == 'bogo')
                      _buildBogoInfoCard()
                    else
                      _buildFreeItemInfoCard(),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Validity Period Section
              RepaintBoundary(
                child: _buildSectionCard(
                  title: 'Validity Period',
                  icon: Icons.calendar_month,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildDateField(
                            label: 'Start Date',
                            date: _startDate,
                            onTap: () => _selectDate(context, true),
                            icon: Icons.play_circle_outline,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildDateField(
                            label: 'End Date',
                            date: _endDate,
                            onTap: () => _selectDate(context, false),
                            icon: Icons.stop_circle_outlined,
                          ),
                        ),
                      ],
                    ),
                    if (_endDate.isBefore(_startDate)) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: Colors.red.shade700,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'End date cannot be before start date',
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _buildQuickDateButtons(),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Usage Settings Section
              RepaintBoundary(
                child: _buildSectionCard(
                  title: 'Usage Settings',
                  icon: Icons.settings,
                  children: [
                    _buildSwitchTile(
                      title: 'Set Usage Limit',
                      subtitle: 'Limit total redemptions',
                      value: _hasLimit,
                      icon: Icons.confirmation_number,
                      onChanged: (value) {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _hasLimit = value;
                          _updateProgress();
                        });
                      },
                    ),
                    if (_hasLimit) ...[
                      const SizedBox(height: 16),
                      _buildTextField(
                        controller: _totalLimitController,
                        label: 'Maximum Redemptions',
                        hint: '100',
                        icon: Icons.numbers,
                        keyboardType: TextInputType.number,
                        validator: _validateLimit,
                        isValid: _isLimitValid,
                      ),
                    ],
                    const SizedBox(height: 12),
                    _buildSwitchTile(
                      title: 'Active Status',
                      subtitle: 'Make coupon visible to users',
                      value: _isActive,
                      icon: Icons.visibility,
                      onChanged: (value) {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _isActive = value;
                          _updateProgress();
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Coupon Preview
              RepaintBoundary(child: _buildCouponPreview()),
              const SizedBox(height: 16),

              // Create Button
              RepaintBoundary(child: _buildCreateButton()),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    final progress = _calculateProgress();
    final percentage = (progress * 100).toInt();
    final currentStep = _getCurrentStep();
    final totalSteps = 4;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Step $currentStep of $totalSteps',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                  ),
                ),
                Text(
                  '$percentage% Complete',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(
                  Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _getCurrentStep() {
    // Determine current step based on what's been completed
    if (_titleController.text.trim().isEmpty) return 1;
    if (_discountValueController.text.trim().isEmpty &&
        _discountType != 'bogo' &&
        _discountType != 'free_item')
      return 2;

    // Check if dates are still default
    final defaultStart = DateTime.now();
    final defaultEnd = DateTime.now().add(const Duration(days: 30));
    final startDateOnly = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
    );
    final endDateOnly = DateTime(_endDate.year, _endDate.month, _endDate.day);
    final defaultStartOnly = DateTime(
      defaultStart.year,
      defaultStart.month,
      defaultStart.day,
    );
    final defaultEndOnly = DateTime(
      defaultEnd.year,
      defaultEnd.month,
      defaultEnd.day,
    );

    if (startDateOnly == defaultStartOnly && endDateOnly == defaultEndOnly)
      return 3;
    return 4;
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
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    color: Theme.of(context).colorScheme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int? maxLines = 1,
    bool isValid = false,
    TextCapitalization textCapitalization =
        TextCapitalization.none, // Add this parameter
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: isValid
            ? const Icon(Icons.check_circle, color: Colors.green)
            : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.primary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red),
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      validator: validator,
      keyboardType: keyboardType,
      maxLines: maxLines,
      textCapitalization: textCapitalization, // Use the parameter here
      enabled: !_isLoading,
      onChanged: (_) {
        setState(() {
          _updateProgress();
        });
      },
    );
  }

  Widget _buildDiscountTypeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Discount Type',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildDiscountTypeOption(
                type: 'percent',
                label: 'Percentage',
                icon: Icons.percent,
                description: '%',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildDiscountTypeOption(
                type: 'fixed',
                label: 'Fixed',
                icon: Icons.attach_money,
                description: '\$',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildDiscountTypeOption(
                type: 'bogo',
                label: 'BOGO',
                icon: Icons.redeem,
                description: 'B1G1',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildDiscountTypeOption(
                type: 'free_item',
                label: 'Free Item',
                icon: Icons.card_giftcard,
                description: 'FREE',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDiscountTypeOption({
    required String type,
    required String label,
    required IconData icon,
    required String description,
  }) {
    final isSelected = _discountType == type;
    return InkWell(
      onTap: _isLoading
          ? null
          : () {
              // Haptic feedback
              HapticFeedback.lightImpact();
              setState(() {
                _discountType = type;
                if (type == 'bogo') {
                  _discountValueController.text = '1';
                }
                _checkDiscountValueValidity(); // Re-validate when type changes
                _updateProgress(); // Update progress when type changes
              });
            },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primary
              : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                icon,
                key: ValueKey('icon_$type'),
                color: isSelected ? Colors.white : Colors.grey.shade700,
                size: 28,
              ),
            ),
            const SizedBox(height: 8),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey.shade700,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              child: Text(label),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey.shade500,
                fontSize: 11,
              ),
              child: Text(description),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBogoInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blue.shade50, Colors.blue.shade100],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.blue,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.card_giftcard,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buy One Get One Free',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                    fontSize: 16,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Offer a second item for free',
                  style: TextStyle(color: Colors.blue, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFreeItemInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.purple.shade50, Colors.pink.shade50],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purple.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.purple.shade100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.card_giftcard,
              color: Colors.purple.shade700,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Free Item Offer',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.purple.shade900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Offer a free item with any purchase. Perfect for sample items, sides, or beverages.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.purple.shade700,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateField({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
    required IconData icon,
  }) {
    final formattedDate = _formatDateDisplay(date);

    return InkWell(
      onTap: _isLoading ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                color: Theme.of(context).colorScheme.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    formattedDate,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: Colors.grey.shade400,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required IconData icon,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: value
                  ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.1)
                  : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              color: value
                  ? Theme.of(context).colorScheme.primary
                  : Colors.grey.shade600,
              size: 20,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: _isLoading ? null : onChanged,
            activeThumbColor: Theme.of(context).colorScheme.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildCreateButton() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: const Color(0xFFFF6B35),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF6B35).withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isLoading
            ? null
            : (_limitInfo != null && !_limitInfo!.canCreate) 
                ? null 
                : () {
                    HapticFeedback.mediumImpact();
                    _createCoupon();
                  },
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _isLoading
            ? const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_circle, size: 24),
                  SizedBox(width: 12),
                  Text(
                    (_limitInfo != null && !_limitInfo!.canCreate) 
                        ? 'Limit Reached' 
                        : 'Create Coupon',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildQuickDateButtons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Duration',
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildQuickDateButton(
                label: '1 Week',
                days: 7,
                onTap: () => _setQuickDate(7),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildQuickDateButton(
                label: '1 Month',
                days: 30,
                onTap: () => _setQuickDate(30),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildQuickDateButton(
                label: '3 Months',
                days: 90,
                onTap: () => _setQuickDate(90),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickDateButton({
    required String label,
    required int days,
    required VoidCallback onTap,
  }) {
    final isSelected = _selectedQuickDuration == days;
    return InkWell(
      onTap: _isLoading ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)
              : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.grey.shade700,
              letterSpacing: 0.2,
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }

  Widget _buildCouponPreview() {
    // Always show preview card if user has started filling the form
    final hasAnyContent =
        _titleController.text.trim().isNotEmpty ||
        _descriptionController.text.trim().isNotEmpty ||
        _discountValueController.text.trim().isNotEmpty ||
        _hasLimit;

    if (!hasAnyContent && !_showPreview) {
      return const SizedBox.shrink();
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _showPreview = !_showPreview);
            },
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.05),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.preview,
                    color: Theme.of(context).colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Coupon Preview',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Icon(
                    _showPreview ? Icons.expand_less : Icons.expand_more,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
          if (_showPreview)
            Padding(
              padding: const EdgeInsets.all(20),
              child: _buildPreviewContent(),
            ),
        ],
      ),
    );
  }

  Widget _buildPreviewContent() {
    final title = _titleController.text.trim().isEmpty
        ? 'Your Coupon Title'
        : _titleController.text.trim();
    final description = _descriptionController.text.trim().isEmpty
        ? 'Coupon description will appear here...'
        : _descriptionController.text.trim();

    String discountText = '';
    if (_discountType == 'percent') {
      final value = _discountValueController.text.trim();
      discountText = value.isEmpty ? 'XX%' : '$value%';
      discountText += ' OFF';
    } else if (_discountType == 'fixed') {
      final value = _discountValueController.text.trim();
      discountText = value.isEmpty ? '\$XX' : '\$$value';
      discountText += ' OFF';
    } else if (_discountType == 'bogo') {
      discountText = 'BOGO';
    } else {
      discountText = 'FREE ITEM';
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero Image Section with Discount Badge
            Container(
              height: 180,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Background - Cover image or fallback gradient
                  _coverImage != null
                      ? (kIsWeb && _coverImageBytes != null
                            ? Image.memory(_coverImageBytes!, fit: BoxFit.cover)
                            : Image.file(
                                File(_coverImage!.path),
                                fit: BoxFit.cover,
                              ))
                      : Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.3),
                                Theme.of(
                                  context,
                                ).colorScheme.secondary.withValues(alpha: 0.3),
                              ],
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              Icons.restaurant,
                              size: 64,
                              color: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.5),
                            ),
                          ),
                        ),

                  // Dark gradient overlay for readability
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.4),
                        ],
                      ),
                    ),
                  ),

                  // Discount Badge (bottom-left)
                  Positioned(
                    left: 16,
                    bottom: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_offer,
                            size: 18,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            discountText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Preview Badge (top-right)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Text(
                        'PREVIEW',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Info Section
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Restaurant Name (placeholder)
                  Text(
                    'Your Restaurant',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      letterSpacing: -0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),

                  // Coupon Title
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Colors.grey.shade800,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),

                  // Validity Period
                  Row(
                    children: [
                      // Days remaining
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.access_time,
                              size: 14,
                              color: Colors.green.shade700,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${_endDate.difference(_startDate).inDays} days',
                              style: TextStyle(
                                color: Colors.green.shade700,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // End date
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              Icons.calendar_today,
                              size: 14,
                              color: Colors.grey.shade600,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _formatDateDisplay(_endDate),
                                style: TextStyle(
                                  color: Colors.grey.shade700,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Remaining count (if limit set)
                      if (_hasLimit &&
                          _totalLimitController.text.trim().isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.local_fire_department,
                              size: 14,
                              color: Colors.orange.shade700,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _totalLimitController.text.trim(),
                              style: TextStyle(
                                color: Colors.orange.shade700,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),

                  // Description
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      description,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 13,
                        height: 1.4,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],

                  // Status indicator
                  if (!_isActive) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.visibility_off,
                            size: 14,
                            color: Colors.orange.shade700,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'This coupon will be inactive',
                            style: TextStyle(
                              color: Colors.orange.shade700,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getMonthName(int month) {
    const months = [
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
      'Dec',
    ];
    return months[month - 1];
  }

  Widget _buildQuickTemplates() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, size: 20, color: Colors.blue.shade700),
              const SizedBox(width: 8),
              Text(
                'Quick Templates',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.blue.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildTemplateChip('25% Off', () {
                _titleController.text = '25% Off Any Order';
                _discountType = 'percent';
                _discountValueController.text = '25';
                _descriptionController.text =
                    'Get 25% discount on your entire order!';
                setState(() {});
              }),
              _buildTemplateChip('BOGO', () {
                _titleController.text = 'Buy One Get One Free';
                _discountType = 'bogo';
                _discountValueController.text = '1';
                _descriptionController.text =
                    'Buy one item and get another one free!';
                setState(() {});
              }),
              _buildTemplateChip('\$10 Off', () {
                _titleController.text = '\$10 Off Orders Over \$50';
                _discountType = 'fixed';
                _discountValueController.text = '10';
                _descriptionController.text = 'Save \$10 on orders over \$50!';
                setState(() {});
              }),
              _buildTemplateChip('Happy Hour', () {
                _titleController.text = 'Happy Hour Special - 30% Off';
                _discountType = 'percent';
                _discountValueController.text = '30';
                _descriptionController.text =
                    'Enjoy 30% off during happy hour!';
                setState(() {});
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateChip(String label, VoidCallback onTap) {
    return ActionChip(
      label: Text(label),
      onPressed: onTap,
      backgroundColor: Colors.white,
      side: BorderSide(color: Colors.blue.shade300),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Colors.blue.shade700,
      ),
      avatar: Icon(Icons.flash_on, size: 16, color: Colors.blue.shade700),
    );
  }

  void _onFormChanged() {
    _isDraftSaved = false;
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(seconds: 3), _saveDraft);
  }

  Future<void> _saveDraft() async {
    try {
      // Get restaurant ID to make draft restaurant-specific
      final dashboardService = ref.read(restaurantDashboardServiceProvider);
      final restaurant = await dashboardService.getRestaurantByOwner();
      
      if (restaurant == null) {
        // Can't save draft without restaurant
        if (mounted) {
          debugPrint('⚠️ Cannot save draft: Restaurant not found');
        }
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final draft = {
        'title': _titleController.text,
        'description': _descriptionController.text,
        'discountType': _discountType,
        'discountValue': _discountValueController.text,
        'couponCode': _couponCodeController.text,
        'hasLimit': _hasLimit,
        'limit': _totalLimitController.text,
        'isActive': _isActive,
        'startDate': _startDate.toIso8601String(),
        'endDate': _endDate.toIso8601String(),
      };
      
      // Use restaurant ID in key to make it restaurant-specific
      final draftKey = 'coupon_draft_${restaurant.id}';
      await prefs.setString(draftKey, jsonEncode(draft));
      
      if (mounted) {
        setState(() => _isDraftSaved = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.cloud_done, color: Colors.white, size: 16),
                SizedBox(width: 8),
                Text('Draft saved'),
              ],
            ),
            duration: Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving draft: $e');
      // Don't show error to user - draft saving is non-critical
    }
  }

  Future<void> _loadDraft() async {
    try {
      // Get restaurant ID to load restaurant-specific draft
      final dashboardService = ref.read(restaurantDashboardServiceProvider);
      final restaurant = await dashboardService.getRestaurantByOwner();
      
      if (restaurant == null) {
        // Can't load draft without restaurant
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      // Use restaurant ID in key to get restaurant-specific draft
      final draftKey = 'coupon_draft_${restaurant.id}';
      final draftString = prefs.getString(draftKey);
      
      if (draftString != null) {
        final shouldLoad = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Load Draft?'),
            content: const Text(
              'You have an unsaved draft. Would you like to continue where you left off?',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  prefs.remove(draftKey);
                  Navigator.pop(context, false);
                },
                child: const Text('Discard'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Load Draft'),
              ),
            ],
          ),
        );

        if (shouldLoad == true) {
          final draft = jsonDecode(draftString);
          setState(() {
            _titleController.text = draft['title'] ?? '';
            _descriptionController.text = draft['description'] ?? '';
            _discountType = draft['discountType'] ?? 'percent';
            _discountValueController.text = draft['discountValue'] ?? '';
            _couponCodeController.text = draft['couponCode'] ?? '';
            _hasLimit = draft['hasLimit'] ?? false;
            _totalLimitController.text = draft['limit'] ?? '';
            _isActive = draft['isActive'] ?? true;
            if (draft['startDate'] != null) {
              try {
                _startDate = DateTimeHelper.parseRequiredDateTime(
                  draft['startDate'] as String?,
                  fieldName: 'draft startDate',
                );
              } catch (e) {
                // If draft date is invalid, use current date as fallback
                debugPrint('⚠️ Invalid draft startDate, using current date: $e');
                _startDate = DateTime.now();
              }
            }
            if (draft['endDate'] != null) {
              try {
                _endDate = DateTimeHelper.parseRequiredDateTime(
                  draft['endDate'] as String?,
                  fieldName: 'draft endDate',
                );
              } catch (e) {
                // If draft date is invalid, use default end date as fallback
                debugPrint('⚠️ Invalid draft endDate, using default: $e');
                _endDate = DateTime.now().add(const Duration(days: 30));
              }
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading draft: $e');
    }
  }

  Widget _buildLimitInfoCard() {
    if (_limitInfo == null) return const SizedBox.shrink();

    final canCreate = _limitInfo!.canCreate;
    final remaining = _limitInfo!.remaining;
    final used = _limitInfo!.used;
    final limit = _limitInfo!.limit;
    final planType = _limitInfo!.planType;

    return Card(
      color: canCreate ? Colors.blue.shade50 : Colors.orange.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                            ? 'Coupon Creation Limit'
                            : 'Coupon Creation Limit Reached',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 4),
                      if (limit == null)
                        Text(
                          'Unlimited (Premium Plan)',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.w500,
                              ),
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$used of $limit coupons used this month',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            // Fix #13: Clarify that recurring coupons count toward the limit
                            Text(
                              'Note: This includes both regular and recurring coupons',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Colors.grey.shade600,
                                    fontSize: 11,
                                    fontStyle: FontStyle.italic,
                                  ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (limit != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: canCreate ? Colors.green : Colors.orange,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      remaining != null ? '$remaining left' : '0 left',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            if (!canCreate && planType == 'basic') ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.star, color: Colors.amber.shade700, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Upgrade to Premium for unlimited coupon creations',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.amber.shade900,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                    // Fix #13: Clarify that recurring coupons count toward the limit
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 28),
                      child: Text(
                        'Your basic plan allows $limit total coupons (regular + recurring) per 30 days. Recurring coupons count toward this limit.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.amber.shade800,
                              fontSize: 11,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
