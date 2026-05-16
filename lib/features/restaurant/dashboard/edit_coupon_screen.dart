import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/providers.dart';
import '../../../../models/coupon.dart';
import '../../../core/utils/validators.dart';
import '../../../services/shared/image_upload_service.dart';
import '../../../utils/error_message_helper.dart';
import '../../../widgets/crop_image_screen.dart';

class EditCouponScreen extends ConsumerStatefulWidget {
  final String couponId;
  const EditCouponScreen({Key? key, required this.couponId}) : super(key: key);

  @override
  ConsumerState<EditCouponScreen> createState() => _EditCouponScreenState();
}

class _EditCouponScreenState extends ConsumerState<EditCouponScreen> {
  final _formKey = GlobalKey<FormState>();
  Coupon? _coupon;
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _discountValueController;
  late TextEditingController _couponCodeController;
  late TextEditingController _totalLimitController;
  String _discountType = 'percent';
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 30));
  bool _isActive = true;
  bool _hasLimit = false;
  bool _isLoading = false;

  // Image handling
  final ImagePicker _imagePicker = ImagePicker();
  final ImageUploadService _imageUploadService = ImageUploadService();
  XFile? _coverImage;
  Uint8List? _coverImageBytes;
  String? _currentImageUrl; // Current image URL from coupon

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _discountValueController = TextEditingController();
    _couponCodeController = TextEditingController();
    _totalLimitController = TextEditingController();
    _loadCoupon();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _discountValueController.dispose();
    _couponCodeController.dispose();
    _totalLimitController.dispose();
    super.dispose();
  }

  Future<void> _loadCoupon() async {
    setState(() => _isLoading = true);
    try {
      final repository = ref.read(couponRepositoryProvider);
      final coupon = await repository.fetchCouponById(widget.couponId);

      setState(() {
        _coupon = coupon;
        _titleController.text = coupon.title;
        _descriptionController.text = coupon.description;
        _discountType = coupon.discountType;
        _discountValueController.text = coupon.discountValue.toString();
        _couponCodeController.text = coupon.couponCode ?? '';
        _startDate = coupon.startAt;
        _endDate = coupon.endAt;
        _isActive = coupon.isActive;
        _hasLimit = coupon.totalLimit != null;
        if (coupon.totalLimit != null) {
          _totalLimitController.text = coupon.totalLimit.toString();
        }
        _currentImageUrl = coupon.imagePath; // Load current image URL
      });
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'loading coupon');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
        Navigator.pop(context);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _selectDate(BuildContext context, bool isStartDate) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStartDate ? _startDate : _endDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        if (isStartDate) {
          _startDate = picked;
          if (_endDate.isBefore(_startDate)) {
            _endDate = _startDate.add(const Duration(days: 30));
          }
        } else {
          _endDate = picked;
        }
      });
    }
  }

  Future<void> _updateCoupon() async {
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
      // Validate and parse discount value safely
      final discountValueText = _discountValueController.text.trim();
      final discountValue = double.tryParse(discountValueText);
      if (discountValue == null) {
        throw FormatException('Invalid discount value: $discountValueText');
      }

      // Validate and parse total limit safely if provided
      int? totalLimit;
      if (_hasLimit && _totalLimitController.text.isNotEmpty) {
        final limitText = _totalLimitController.text.trim();
        totalLimit = int.tryParse(limitText);
        if (totalLimit == null) {
          throw FormatException('Invalid total limit: $limitText');
        }
      }

      // Upload new image if selected
      String? imagePath;
      if (_coverImage != null) {
        try {
          imagePath = await _imageUploadService.uploadCouponCoverImage(
            imageFile: kIsWeb ? null : File(_coverImage!.path),
            imageBytes: kIsWeb ? _coverImageBytes : null,
            couponId: widget.couponId,
          );
        } catch (e) {
          if (mounted) {
            final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'uploading coupon image');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(errorMessage),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 4),
              ),
            );
          }
          // Continue with update even if image upload fails
        }
      }

      final updates = {
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'discount_type': _discountType,
        'discount_value': discountValue,
        'coupon_code': _couponCodeController.text.trim().toUpperCase(),
        'start_at': _startDate.toIso8601String(),
        'end_at': _endDate.toIso8601String(),
        'is_active': _isActive,
        'total_limit': totalLimit,
        if (imagePath != null) 'image_path': imagePath,
      };

      final repository = ref.read(couponRepositoryProvider);
      await repository.updateCoupon(widget.couponId, updates);

      // Invalidate both restaurant and user-side providers
      ref.invalidate(currentRestaurantCouponsProvider);
      ref.invalidate(restaurantDashboardStatsProvider);
      ref.invalidate(couponsProvider);
      ref.invalidate(filteredCouponsProvider(null));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Coupon updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'updating coupon');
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

  Future<void> _deleteCoupon() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Coupon'),
        content: const Text(
          'Are you sure you want to delete this coupon? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);
    try {
      final repository = ref.read(couponRepositoryProvider);
      await repository.deleteCoupon(widget.couponId); // was deactivateCoupon

      ref.invalidate(currentRestaurantCouponsProvider);
      ref.invalidate(restaurantDashboardStatsProvider);
      ref.invalidate(couponsProvider);
      ref.invalidate(filteredCouponsProvider(null));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Coupon deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'deleting coupon');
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
      return 'Please enter discount value';
    }
    final discount = double.tryParse(value);
    if (discount == null) {
      return 'Please enter a valid number';
    }
    if (_discountType == 'percent' && (discount <= 0 || discount > 100)) {
      return 'Percentage must be between 1 and 100';
    }
    if (_discountType == 'fixed' && discount <= 0) {
      return 'Discount amount must be greater than 0';
    }
    return null;
  }

  // Add validation
  String? _validateCouponCode(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter a coupon code';
    }
    if (value.trim().length < 3) {
      return 'Code must be at least 3 characters';
    }
    if (!RegExp(r'^[A-Z0-9-]+$').hasMatch(value.trim().toUpperCase())) {
      return 'Only uppercase letters, numbers, and dashes allowed';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _coupon == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Edit Coupon'),
          centerTitle: true,
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading coupon details...'),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Coupon'),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cover Image Section
              _buildSectionCard(
                title: 'Cover Image',
                icon: Icons.image,
                children: [
                  _buildCoverImageSection(),
                ],
              ),
              const SizedBox(height: 16),

              // Basic Information Section
              _buildSectionCard(
                title: 'Basic Information',
                icon: Icons.info_outline,
                children: [
                  _buildTextField(
                    controller: _titleController,
                    label: 'Coupon Title',
                    hint: 'e.g., 25% Off Any Large Pizza',
                    icon: Icons.local_offer,
                    validator: (value) => Validators.validateRequired(value, 'Title'),
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _descriptionController,
                    label: 'Description',
                    hint: 'Describe your offer in detail...',
                    icon: Icons.description,
                    maxLines: 3,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _couponCodeController,
                    decoration: InputDecoration(
                      labelText: 'Coupon Code',
                      hintText: 'SAVE25, SUMMER2024',
                      prefixIcon: const Icon(Icons.confirmation_number),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: _validateCouponCode,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Discount Details Section
              _buildSectionCard(
                title: 'Discount Details',
                icon: Icons.discount,
                children: [
                  _buildDiscountTypeSelector(),
                  const SizedBox(height: 16),
                  if (_discountType == 'percent' || _discountType == 'fixed')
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
                    )
                  else if (_discountType == 'bogo')
                    _buildBogoInfoCard()
                  else if (_discountType == 'free_item')
                    _buildFreeItemInfoCard(),
                ],
              ),
              const SizedBox(height: 16),

              // Validity Period Section
              _buildSectionCard(
                title: 'Validity Period',
                icon: Icons.calendar_month,
                children: [
                  _buildDateSelector(
                    title: 'Start Date',
                    date: _startDate,
                    icon: Icons.calendar_today,
                    onTap: () => _selectDate(context, true),
                  ),
                  const SizedBox(height: 12),
                  _buildDateSelector(
                    title: 'End Date',
                    date: _endDate,
                    icon: Icons.event,
                    onTap: () => _selectDate(context, false),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Usage Settings Section
              _buildSectionCard(
                title: 'Usage Settings',
                icon: Icons.settings,
                children: [
                  _buildSwitchTile(
                    title: 'Set Usage Limit',
                    subtitle: 'Limit total redemptions',
                    value: _hasLimit,
                    icon: Icons.confirmation_number,
                    onChanged: (value) => setState(() => _hasLimit = value),
                  ),
                  if (_hasLimit) ...[
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _totalLimitController,
                      label: 'Maximum Redemptions',
                      hint: '100',
                      icon: Icons.numbers,
                      keyboardType: TextInputType.number,
                      validator: _hasLimit
                          ? (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please enter a limit';
                              }
                              final limit = int.tryParse(value);
                              if (limit == null || limit <= 0) {
                                return 'Please enter a valid positive number';
                              }
                              return null;
                            }
                          : null,
                    ),
                  ],
                  const SizedBox(height: 12),
                  _buildSwitchTile(
                    title: 'Active Status',
                    subtitle: 'Make coupon visible to users',
                    value: _isActive,
                    icon: Icons.visibility,
                    onChanged: (value) => setState(() => _isActive = value),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: _buildDeleteButton(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: _buildUpdateButton(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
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
    int maxLines = 1,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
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
            color: Theme.of(context).colorScheme.primary,
            width: 2,
          ),
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      maxLines: maxLines,
      keyboardType: keyboardType,
      validator: validator,
      enabled: !_isLoading,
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
            const SizedBox(width: 12),
            Expanded(
              child: _buildDiscountTypeOption(
                type: 'fixed',
                label: 'Fixed',
                icon: Icons.attach_money,
                description: ' 4',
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
            const SizedBox(width: 12),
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
              setState(() => _discountType = type);
            },
      borderRadius: BorderRadius.circular(12),
      child: Container(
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
            Icon(
              icon,
              color: isSelected ? Colors.white : Colors.grey.shade700,
              size: 28,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey.shade700,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(
                color: isSelected ? Colors.white70 : Colors.grey.shade500,
                fontSize: 11,
              ),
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
          colors: [
            Colors.blue.shade50,
            Colors.blue.shade100,
          ],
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
                  'Customers get a free item with purchase',
                  style: TextStyle(
                    color: Colors.blue,
                    fontSize: 13,
                  ),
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
          colors: [
            Colors.purple.shade50,
            Colors.purple.shade100,
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purple.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.purple.shade400,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.card_giftcard,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Free Item Offer',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.purple.shade700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Offer a free item with any purchase. Perfect for sample items, sides, or beverages.',
                  style: TextStyle(
                    color: Colors.purple.shade700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateSelector({
    required String title,
    required DateTime date,
    required IconData icon,
    required VoidCallback onTap,
  }) {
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
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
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
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${date.day} ${_getMonthName(date.month)}, ${date.year}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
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
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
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

  Widget _buildDeleteButton() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red, width: 2),
      ),
      child: ElevatedButton(
        onPressed: _isLoading ? null : _deleteCoupon,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.red,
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
                  color: Colors.red,
                ),
              )
            : const Icon(Icons.delete_outline, size: 24),
      ),
    );
  }

  Widget _buildUpdateButton() {
    return ElevatedButton(
      onPressed: _isLoading ? null : _updateCoupon,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFFF6B35),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 2,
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
          : const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.save, size: 22),
                SizedBox(width: 8),
                Text(
                  'Update Coupon',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
    );
  }

  String _getMonthName(int month) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return months[month - 1];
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
        
        debugPrint('🖼️ [EditCoupon] Starting image crop');
        debugPrint('🖼️ [EditCoupon] Image size: ${imageBytes.length} bytes');
        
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
          debugPrint('🖼️ [EditCoupon] Cropping cancelled by user');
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
        
        debugPrint('🖼️ [EditCoupon] ✅ Crop successful, size: ${croppedBytes.length} bytes');
        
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
                        'Image selected successfully! You can now update the coupon.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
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
      }
    } on PlatformException catch (e) {
      if (mounted) {
        if (e.code == 'photo_access_denied') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Photo access denied. Please enable photo permissions in settings.'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 4),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error accessing gallery: ${e.message ?? e.toString()}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'picking image');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error picking image: $errorMessage'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _removeImage() {
    setState(() {
      _coverImage = null;
      _coverImageBytes = null;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Image removed. Current image will be kept if you don\'t upload a new one.'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildCoverImageSection() {
    final hasNewImage = _coverImage != null;
    final hasCurrentImage = _currentImageUrl != null && _currentImageUrl!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasNewImage || hasCurrentImage) ...[
          Container(
            height: 220,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: hasNewImage ? Colors.green.shade300 : Colors.grey.shade300,
                width: hasNewImage ? 2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasNewImage)
                    kIsWeb && _coverImageBytes != null
                        ? Image.memory(
                            _coverImageBytes!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                ),
                              );
                            },
                          )
                        : Image.file(
                            File(_coverImage!.path),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                ),
                              );
                            },
                          )
                  else if (hasCurrentImage)
                    Image.network(
                      _currentImageUrl!,
                      fit: BoxFit.cover,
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
                  // Gradient overlay for better button visibility
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.3),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Remove button
                  if (hasNewImage)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Material(
                        color: Colors.red.shade600,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          onTap: _removeImage,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            child: const Icon(Icons.close, color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ),
                  // New image badge
                  if (hasNewImage)
                    Positioned(
                      bottom: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.green.shade600,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle, color: Colors.white, size: 18),
                            SizedBox(width: 6),
                            Text(
                              'New Image Ready',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        ElevatedButton.icon(
          onPressed: _isLoading ? null : _pickImage,
          icon: Icon(hasNewImage ? Icons.refresh : Icons.add_photo_alternate),
          label: Text(
            hasNewImage 
                ? 'Change Image' 
                : hasCurrentImage 
                    ? 'Replace Image' 
                    : 'Add Cover Image',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 2,
          ),
        ),
        if (!hasNewImage && !hasCurrentImage) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Add a cover image to make your coupon stand out. Recommended: 16:9 aspect ratio, at least 1200x675px.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue.shade900,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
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
