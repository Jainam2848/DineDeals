import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io';
import '../../../core/providers.dart';
import '../../../core/constants/cuisine_types.dart';
import 'address_providers.dart';
import '../../../../models/restaurant.dart';
import '../../../core/utils/validators.dart';
import '../../../services/shared/image_upload_service.dart';
import '../../../utils/error_message_helper.dart';
import '../../../widgets/crop_image_screen.dart';

class EditRestaurantScreen extends ConsumerStatefulWidget {
  final Restaurant restaurant;

  const EditRestaurantScreen({super.key, required this.restaurant});

  @override
  ConsumerState<EditRestaurantScreen> createState() =>
      _EditRestaurantScreenState();
}

class _EditRestaurantScreenState extends ConsumerState<EditRestaurantScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  TextEditingController? _unitNumberController;
  late final TextEditingController _addressController;
  
  TextEditingController get unitNumberController {
    _unitNumberController ??= TextEditingController();
    return _unitNumberController!;
  }
  late final TextEditingController _cityController;
  late final TextEditingController _stateController;
  late final TextEditingController _zipCodeController;
  late final TextEditingController _countryController;
  late final TextEditingController _phoneController;
  late final TextEditingController _websiteController;
  late final TextEditingController _facebookController;
  late final TextEditingController _instagramController;
  late final TextEditingController _twitterController;
  String? _selectedCuisineType;
  late final TextEditingController _categoriesController;
  late final TextEditingController _imageUrlController;

  String _priceRange = '\$\$';
  final Map<String, Map<String, String>> _operatingHours = {};
  final List<String> _daysOfWeek = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];

  bool _isLoading = false;
  XFile? _pickedImage;
  final ImagePicker _imagePicker = ImagePicker();
  final ImageUploadService _imageUploadService = ImageUploadService();
  // Coordinates from place suggestions
  double? _selectedLat;
  double? _selectedLon;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.restaurant.name);
    _descriptionController = TextEditingController(
      text: widget.restaurant.description,
    );
    // Try to extract unit number from existing address (format: "Unit X, Address" or "Suite X, Address")
    String? unitNumber;
    String address = widget.restaurant.address;
    final unitMatch = RegExp(r'^(Unit\s+\w+|Suite\s+\w+|[A-Z]?\d+[A-Z]?)\s*,\s*(.+)', caseSensitive: false).firstMatch(address);
    if (unitMatch != null) {
      unitNumber = unitMatch.group(1);
      address = unitMatch.group(2) ?? address;
    }
    unitNumberController.text = unitNumber ?? '';
    _addressController = TextEditingController(text: address);
    _cityController = TextEditingController(text: widget.restaurant.city ?? '');
    _stateController = TextEditingController(
      text: widget.restaurant.state ?? '',
    );
    _zipCodeController = TextEditingController(
      text: widget.restaurant.zipCode ?? '',
    );
    _countryController = TextEditingController(
      text: widget.restaurant.country ?? 'CA',
    );
    _phoneController = TextEditingController(
      text: widget.restaurant.phone ?? '',
    );
    _websiteController = TextEditingController(
      text: widget.restaurant.website ?? '',
    );
    _facebookController = TextEditingController(
      text: widget.restaurant.facebook ?? '',
    );
    _instagramController = TextEditingController(
      text: widget.restaurant.instagram ?? '',
    );
    _twitterController = TextEditingController(
      text: widget.restaurant.twitter ?? '',
    );
    _selectedCuisineType = widget.restaurant.cuisineType;
    _categoriesController = TextEditingController(
      text: widget.restaurant.categories.join(', '),
    );
    _imageUrlController = TextEditingController(
      text: widget.restaurant.imageUrl ?? '',
    );
    // Coordinates are set via address autocomplete
    // Store existing coordinates
    _selectedLat = widget.restaurant.lat ?? widget.restaurant.latitude;
    _selectedLon = widget.restaurant.lon ?? widget.restaurant.longitude;

    _priceRange = widget.restaurant.priceRange;

    // Add listeners for progress tracking
    _nameController.addListener(() => setState(() {}));
    _imageUrlController.addListener(() => setState(() {}));
    _addressController.addListener(() => setState(() {}));
    _phoneController.addListener(() => setState(() {}));
    _websiteController.addListener(() => setState(() {}));
    _facebookController.addListener(() => setState(() {}));
    _instagramController.addListener(() => setState(() {}));
    _twitterController.addListener(() => setState(() {}));
    _categoriesController.addListener(() => setState(() {}));

    // map removed — no map initialization

    // Initialize operating hours
    for (var day in _daysOfWeek) {
      final hours = widget.restaurant.operatingHours[day];
      _operatingHours[day] = {
        'open': hours?.open ?? '',
        'close': hours?.close ?? '',
        'openPeriod': 'AM',
        'closePeriod': 'PM',
        'closed': hours?.isClosed == true ? 'true' : 'false',
      };
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _unitNumberController?.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _zipCodeController.dispose();
    _countryController.dispose();
    _phoneController.dispose();
    _websiteController.dispose();
    _facebookController.dispose();
    _instagramController.dispose();
    _twitterController.dispose();
    _categoriesController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }


  Future<void> _pickImage(ImageSource source) async {
    try {
      // Request permissions before picking image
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

      // Pick image at full quality - no compression or resizing
      final XFile? image = await _imagePicker.pickImage(
        source: source,
        // Removed maxWidth, maxHeight, and imageQuality to preserve full image quality
      );

      if (image == null) return;
      
      // Read image bytes for cropping
      final imageBytes = await image.readAsBytes();
      if (!mounted) return;
      
      debugPrint('🖼️ [EditRestaurant] Starting image crop');
      debugPrint('🖼️ [EditRestaurant] Image size: ${imageBytes.length} bytes');
      
      // Open the pure Flutter crop screen - no native code issues!
      final croppedBytes = await showCropScreen(
        context: context,
        imageBytes: imageBytes,
        title: 'Crop Restaurant Image',
        // Free cropping - no aspect ratio lock
        aspectRatio: null,
        lockAspectRatio: false,
      );
      
      if (croppedBytes == null) {
        debugPrint('🖼️ [EditRestaurant] Cropping cancelled by user');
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
      
      debugPrint('🖼️ [EditRestaurant] ✅ Crop successful, size: ${croppedBytes.length} bytes');
      
      // Save cropped bytes to temp file
      final tempDir = Directory.systemTemp;
      final tempFile = File('${tempDir.path}/cropped_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await tempFile.writeAsBytes(croppedBytes);
      
      if (mounted) {
        setState(() {
          _pickedImage = XFile(tempFile.path);
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image cropped successfully'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'picking image');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _updateRestaurant() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // Parse categories
      final categories = _categoriesController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      // Build operating hours JSON
      final operatingHoursJson = <String, dynamic>{};
      for (var day in _daysOfWeek) {
        final dayData = _operatingHours[day]!;
        final isClosed = dayData['closed'] == 'true';
        if (isClosed) {
          operatingHoursJson[day] = {'closed': true};
        } else if (dayData['open']!.isNotEmpty &&
            dayData['close']!.isNotEmpty) {
          final openTime = '${dayData['open']} ${dayData['openPeriod']}';
          final closeTime = '${dayData['close']} ${dayData['closePeriod']}';
          operatingHoursJson[day] = {
            'open': openTime,
            'close': closeTime,
            'closed': false,
          };
        }
      }

      // Get coordinates - priority: 1) Selected from autocomplete, 2) Manual entry, 3) Existing, 4) Try geocoding
      double? latitude;
      double? longitude;
      
      // First, check if coordinates were selected from autocomplete
      if (_selectedLat != null && _selectedLon != null &&
          _selectedLat! >= -90 && _selectedLat! <= 90 &&
          _selectedLon! >= -180 && _selectedLon! <= 180) {
        latitude = _selectedLat;
        longitude = _selectedLon;
        debugPrint('✅ Using coordinates from autocomplete: $latitude, $longitude');
      }
      // Coordinates are set via address autocomplete
      // Third, use existing coordinates
      else {
        latitude = widget.restaurant.lat ?? widget.restaurant.latitude;
        longitude = widget.restaurant.lon ?? widget.restaurant.longitude;
      }
      
      // Coordinates are set via address autocomplete
      // If coordinates are missing, they will be null (acceptable)

      // Build address with unit number if provided
      String fullAddress = _addressController.text.trim();
      if (unitNumberController.text.trim().isNotEmpty) {
        fullAddress = '${unitNumberController.text.trim()}, ${fullAddress}';
      }

      final updates = <String, dynamic>{
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'address': fullAddress,
        'city': _cityController.text.trim().isEmpty
            ? null
            : _cityController.text.trim(),
        'state': _stateController.text.trim().isEmpty
            ? null
            : _stateController.text.trim(),
        'zip_code': _zipCodeController.text.trim().isEmpty
            ? null
            : _zipCodeController.text.trim(),
        'country': _countryController.text.trim().isEmpty
            ? null
            : _countryController.text.trim(),
        'phone': _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        'website': _websiteController.text.trim().isEmpty
            ? null
            : _websiteController.text.trim(),
        'facebook': _facebookController.text.trim().isEmpty
            ? null
            : _facebookController.text.trim(),
        'instagram': _instagramController.text.trim().isEmpty
            ? null
            : _instagramController.text.trim(),
        'twitter': _twitterController.text.trim().isEmpty
            ? null
            : _twitterController.text.trim(),
        'cuisine_type': _selectedCuisineType,
        'categories': categories,
        'price_range': _priceRange,
        'image_url': _imageUrlController.text.trim().isEmpty
            ? null
            : _imageUrlController.text.trim(),
        'operating_hours': operatingHoursJson,
      };

      // Check if we have valid coordinates
      final hasValidCoordinates = latitude != null && longitude != null &&
          latitude >= -90 && latitude <= 90 &&
          longitude >= -180 && longitude <= 180;
      
      // Update coordinates in database if available (use lat/lon columns)
      if (hasValidCoordinates) {
        updates['lat'] = latitude;
        updates['lon'] = longitude;
        debugPrint('✅ Coordinates saved: $latitude, $longitude');
      }

      // Upload main restaurant image if selected
      if (_pickedImage != null) {
        try {
          final imageUrl = await _imageUploadService.uploadRestaurantCoverImage(
            imageFile: File(_pickedImage!.path),
            imageBytes: null,
            restaurantId: widget.restaurant.id,
          );
          updates['image_url'] = imageUrl;
        } catch (e) {
          if (mounted) {
            final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'uploading restaurant image');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(errorMessage),
                backgroundColor: Colors.orange,
              ),
            );
          }
        }
      }

      final repository = ref.read(restaurantRepositoryProvider);
      await repository.updateRestaurant(widget.restaurant.id, updates);

      // Invalidate providers to refresh
      ref.invalidate(restaurantByOwnerProvider);
      ref.invalidate(restaurantsProvider);
      ref.invalidate(restaurantByIdProvider(widget.restaurant.id));
      ref.invalidate(restaurantDashboardStatsProvider);

      if (mounted) {
        String message;
        final hasValidCoords = latitude != null && longitude != null &&
            latitude >= -90 && latitude <= 90 &&
            longitude >= -180 && longitude <= 180;
        if (hasValidCoords) {
          message = 'Restaurant updated successfully! Location coordinates have been set.';
        } else {
          message = 'Restaurant updated! Note: Coordinates are missing - restaurant will not appear on map.';
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'updating restaurant');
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

  Widget _buildSectionCard(BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
    Color? iconColor,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  color: iconColor ?? colorScheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }

  double _calculateProgress() {
    int completedSections = 0;
    int totalSections = 6; // Basic Info, Image, Location, Contact, Social, Details

    // Section 1: Basic Information (required: name)
    if (_nameController.text.trim().isNotEmpty) {
      completedSections++;
    }

    // Section 2: Image (optional, count as complete if URL or picked image exists)
    if (_imageUrlController.text.trim().isNotEmpty || _pickedImage != null) {
      completedSections++;
    }

    // Section 2.5: Cuisine Type (optional)
    if (_selectedCuisineType != null && _selectedCuisineType!.isNotEmpty) {
      completedSections++;
    }

    // Section 3: Location (required: address)
    if (_addressController.text.trim().isNotEmpty) {
      completedSections++;
    }

    // Section 4: Contact Information (at least one field filled)
    if (_phoneController.text.trim().isNotEmpty || 
        _websiteController.text.trim().isNotEmpty) {
      completedSections++;
    }

    // Section 5: Social Media (at least one field filled)
    if (_facebookController.text.trim().isNotEmpty ||
        _instagramController.text.trim().isNotEmpty ||
        _twitterController.text.trim().isNotEmpty) {
      completedSections++;
    }

    // Section 6: Restaurant Details (at least cuisine or categories filled)
    if ((_selectedCuisineType != null && _selectedCuisineType!.isNotEmpty) ||
        _categoriesController.text.trim().isNotEmpty) {
      completedSections++;
    }

    return completedSections / totalSections;
  }

  int _getCurrentStep() {
    int completedSections = 0;
    if (_nameController.text.trim().isNotEmpty) completedSections++;
    if (_imageUrlController.text.trim().isNotEmpty || _pickedImage != null) completedSections++;
    if (_addressController.text.trim().isNotEmpty) completedSections++;
    if (_phoneController.text.trim().isNotEmpty || _websiteController.text.trim().isNotEmpty) completedSections++;
    if (_facebookController.text.trim().isNotEmpty || _instagramController.text.trim().isNotEmpty || _twitterController.text.trim().isNotEmpty) completedSections++;
    if (_selectedCuisineType != null && _selectedCuisineType!.isNotEmpty) completedSections++;
    if (_categoriesController.text.trim().isNotEmpty) completedSections++;
    return completedSections + 1; // +1 because we're on the current step
  }

  Widget _buildProgressIndicator() {
    final progress = _calculateProgress();
    final percentage = (progress * 100).toInt();
    final currentStep = _getCurrentStep();
    const totalSteps = 6;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Step $currentStep of $totalSteps',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade600,
                ),
              ),
              Text(
                '$percentage% Complete',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: percentage == 100 ? Colors.green.shade600 : colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(
                percentage == 100 ? Colors.green : colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperatingHoursContent() {
    return Column(
      children: [
        // Days list
        ..._daysOfWeek.map((day) {
          final dayData = _operatingHours[day]!;
          final isClosed = dayData['closed'] == 'true';

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: isClosed ? Colors.grey.shade50 : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isClosed ? Colors.grey.shade200 : Colors.blue.shade100,
              ),
            ),
            child: Row(
              children: [
                // Day name (3 letters)
                SizedBox(
                  width: 40,
                  child: Text(
                    day.substring(0, 3).toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: isClosed ? Colors.grey : Colors.black87,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                
                if (!isClosed) ...[
                  // Open time chip
                  Expanded(
                    child: InkWell(
                      onTap: _isLoading ? null : () => _selectTime(day, true),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.wb_sunny, size: 12, color: Colors.green.shade700),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _formatTime24To12(dayData['open'] ?? '09:00'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                  color: Colors.green.shade800,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.remove, size: 14, color: Colors.grey.shade400),
                  const SizedBox(width: 4),
                  // Close time chip
                  Expanded(
                    child: InkWell(
                      onTap: _isLoading ? null : () => _selectTime(day, false),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.nightlight, size: 12, color: Colors.orange.shade700),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _formatTime24To12(dayData['close'] ?? '22:00'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                  color: Colors.orange.shade800,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ] else
                  Expanded(
                    child: Center(
                      child: Text(
                        'CLOSED',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: Colors.red.shade400,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                
                const SizedBox(width: 8),
                // Toggle closed/open
                IconButton(
                  icon: Icon(
                    isClosed ? Icons.toggle_off : Icons.toggle_on,
                    color: isClosed ? Colors.grey : Colors.green,
                    size: 28,
                  ),
                  onPressed: _isLoading ? null : () {
                    setState(() {
                      _operatingHours[day]!['closed'] = isClosed ? 'false' : 'true';
                      if (isClosed) {
                        // Set default times when opening
                        _operatingHours[day]!['open'] = '09:00';
                        _operatingHours[day]!['close'] = '22:00';
                      }
                    });
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),
          );
        }).toList(),
      ],
    );
  }

  Future<void> _selectTime(String day, bool isOpenTime) async {
    final currentTime = isOpenTime 
        ? _operatingHours[day]!['open'] ?? '09:00'
        : _operatingHours[day]!['close'] ?? '22:00';
    
    final parts = currentTime.split(':');
    final initialHour = int.tryParse(parts[0]) ?? 9;
    final initialMinute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        final timeString = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
        if (isOpenTime) {
          _operatingHours[day]!['open'] = timeString;
        } else {
          _operatingHours[day]!['close'] = timeString;
        }
      });
    }
  }

  String _formatTime24To12(String time24) {
    if (time24.isEmpty) return '--:--';
    final parts = time24.split(':');
    if (parts.length != 2) return time24;
    
    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = parts[1];
    
    if (hour == 0) return '12:$minute AM';
    if (hour < 12) return '$hour:$minute AM';
    if (hour == 12) return '12:$minute PM';
    return '${hour - 12}:$minute PM';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        foregroundColor: colorScheme.onSurface,
        title: const Text('Edit Restaurant', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: colorScheme.primary),
                  const SizedBox(height: 16),
                  Text('Updating restaurant...', style: theme.textTheme.bodyLarge),
                ],
              ),
            )
          : SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Progress Indicator
              _buildProgressIndicator(),

              // Basic Information Section
              _buildSectionCard(
                context,
                title: 'Basic Information',
                icon: Icons.info_outline_rounded,
                iconColor: Colors.orange,
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: 'Restaurant Name *',
                      prefixIcon: Icon(Icons.restaurant, color: colorScheme.primary),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    validator: (value) =>
                        Validators.validateRequired(value, 'Restaurant name'),
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descriptionController,
                    decoration: InputDecoration(
                      labelText: 'Description',
                      prefixIcon: Icon(Icons.description_outlined, color: colorScheme.primary),
                      hintText: 'Describe your restaurant...',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    maxLines: 4,
                    enabled: !_isLoading,
                  ),
                ],
              ),

              // Image Section
              _buildSectionCard(
                context,
                title: 'Restaurant Image',
                icon: Icons.image_outlined,
                iconColor: Colors.blue,
                children: [
                  TextFormField(
                    controller: _imageUrlController,
                    decoration: InputDecoration(
                      labelText: 'Image URL',
                      prefixIcon: Icon(Icons.link_rounded, color: colorScheme.primary),
                      hintText: 'https://example.com/image.jpg',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    keyboardType: TextInputType.url,
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isLoading ? null : () => _pickImage(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_rounded, size: 20),
                          label: const Text('Gallery'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                            backgroundColor: colorScheme.primaryContainer,
                            foregroundColor: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isLoading ? null : () => _pickImage(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_rounded, size: 20),
                          label: const Text('Camera'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                            backgroundColor: colorScheme.secondaryContainer,
                            foregroundColor: colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
              if (_pickedImage != null) ...[ 
                  const SizedBox(height: 16),
                  Container(
                    height: 220,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colorScheme.primary.withOpacity(0.3), width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: colorScheme.primary.withOpacity(0.1),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.file(
                                  File(_pickedImage!.path),
                                  width: double.infinity,
                                  height: 220,
                                  fit: BoxFit.cover,
                                ),
                        ),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: Material(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(20),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                setState(() {
                                  _pickedImage = null;
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colorScheme.primary.withOpacity(0.2)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: colorScheme.primary, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Selected: ${_pickedImage!.name}',
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ], // End of if _pickedImage != null spread
              ], // End of Image Section _buildSectionCard children
              ), // End of Image Section _buildSectionCard

              // Location Section
              _buildSectionCard(
                context,
                title: 'Location',
                icon: Icons.location_on_outlined,
                iconColor: Colors.red,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, color: Colors.blue.shade700, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Enter an address or pick a suggestion to autofill fields.',
                            style: TextStyle(
                              color: Colors.blue.shade900,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Unit Number field
                  TextFormField(
                    controller: unitNumberController,
                    decoration: const InputDecoration(
                      labelText: 'Unit Number',
                      hintText: 'e.g., Unit 101, Suite 200',
                      prefixIcon: Icon(Icons.door_front_door),
                    ),
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: 12),

                  // Address autocomplete
                  Consumer(
                builder: (context, ref, _) {
                  final suggestionsAsync = ref.watch(placeSuggestionsProvider);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _addressController,
                        decoration: const InputDecoration(
                          labelText: 'Address *',
                          prefixIcon: Icon(Icons.location_on),
                        ),
                        validator: (value) => Validators.validateRequired(value, 'Address'),
                        enabled: !_isLoading,
                        onChanged: (q) {
                          final countryCode = _countryController.text.isEmpty ? null : _countryController.text;
                          ref.read(placeSuggestionsProvider.notifier).setQuery(q, countryCode: countryCode);
                        },
                      ),
                      const SizedBox(height: 8),
                      suggestionsAsync.when(
                        data: (list) {
                          if (list.isEmpty) return const SizedBox.shrink();
                          return Container(
                            constraints: const BoxConstraints(maxHeight: 220),
                            decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6)]),
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: list.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final s = list[i];
                                return ListTile(
                                  title: Text(s.displayName, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  onTap: () async {
                                    // apply suggestion to fields and store coordinates
                                    setState(() {
                                      _addressController.text = s.displayName;
                                      _cityController.text = (s.address['city'] ?? s.address['town'] ?? s.address['village'] ?? '').toString();
                                      _stateController.text = (s.address['state'] ?? '').toString();
                                      _zipCodeController.text = (s.address['postcode'] ?? '').toString();
                                      // enforce Canada
                                      _countryController.text = 'CA';
                                      // Store coordinates from suggestion
                                      _selectedLat = s.lat;
                                      _selectedLon = s.lon;
                                      // Coordinates stored in _selectedLat/_selectedLon
                                    });
                                    // save selection in form provider
                                    ref.read(addressFormProvider.notifier).updateFromSuggestion(s);
                                    // hide suggestions by clearing query
                                    ref.read(placeSuggestionsProvider.notifier).setQuery('');
                                  },
                                );
                              },
                            ),
                          );
                        },
                        loading: () => const SizedBox.shrink(),
                        error: (e, st) => const SizedBox.shrink(),
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _cityController,
                      decoration: const InputDecoration(
                        labelText: 'City',
                        prefixIcon: Icon(Icons.location_city),
                      ),
                      enabled: !_isLoading,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final provinces = ref.watch(provincesListProvider);
                        // Accept either a stored province name or code in the controller
                        String? selected;
                        final current = _stateController.text.trim();
                        if (current.isEmpty) {
                          selected = null;
                        } else {
                          // If controller holds code, map to name
                          final byCode = provinces.where((p) => p['code'] == current.toUpperCase()).toList();
                          if (byCode.isNotEmpty) {
                            selected = byCode.first['name'];
                          } else {
                            // If controller already has full name, keep it
                            final byName = provinces.where((p) => p['name'] == current).toList();
                            selected = byName.isNotEmpty ? byName.first['name'] : current;
                          }
                        }

                        return DropdownButtonFormField<String>(
                          initialValue: selected,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Province / Territory',
                            prefixIcon: Icon(Icons.map),
                          ),
                          items: provinces.map((p) => DropdownMenuItem(value: p['name'], child: Text(p['name']!, overflow: TextOverflow.ellipsis))).toList(),
                          onChanged: _isLoading
                              ? null
                              : (val) {
                                  setState(() {
                                    // store the province name in the controller
                                    _stateController.text = val ?? '';
                                  });
                                },
                        );
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),
              // Postal code and country (country is fixed to Canada)
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _zipCodeController,
                      decoration: const InputDecoration(
                        labelText: 'Postal Code',
                        prefixIcon: Icon(Icons.pin),
                      ),
                      enabled: !_isLoading,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final countries = ref.watch(countryListProvider);
                        final code = _countryController.text.trim().toUpperCase();
                        final match = countries.firstWhere((c) => c['code'] == code, orElse: () => {'code': 'CA', 'name': 'Canada'});
                        return TextFormField(
                          initialValue: match['name'],
                          decoration: const InputDecoration(
                            labelText: 'Country',
                            prefixIcon: Icon(Icons.public),
                          ),
                          enabled: false,
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
                ],
              ),

              // Contact Information Section
              _buildSectionCard(
                context,
                title: 'Contact Information',
                icon: Icons.phone_outlined,
                iconColor: Colors.green,
                children: [
                  TextFormField(
                    controller: _phoneController,
                    decoration: InputDecoration(
                      labelText: 'Phone Number',
                      prefixIcon: Icon(Icons.phone_rounded, color: colorScheme.primary),
                      hintText: '(555) 123-4567',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    keyboardType: TextInputType.phone,
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _websiteController,
                    decoration: InputDecoration(
                      labelText: 'Website',
                      prefixIcon: Icon(Icons.language_rounded, color: colorScheme.primary),
                      hintText: 'https://www.example.com',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    keyboardType: TextInputType.url,
                    enabled: !_isLoading,
                  ),
                ],
              ),

              // Social Media Section
              _buildSectionCard(
                context,
                title: 'Social Media',
                icon: Icons.share_outlined,
                iconColor: Colors.purple,
                children: [
                  TextFormField(
                    controller: _facebookController,
                    decoration: InputDecoration(
                      labelText: 'Facebook',
                      prefixIcon: Icon(Icons.facebook_rounded, color: colorScheme.primary),
                      hintText: 'https://facebook.com/yourpage',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    keyboardType: TextInputType.url,
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _instagramController,
                    decoration: InputDecoration(
                      labelText: 'Instagram',
                      prefixIcon: Icon(Icons.camera_alt_rounded, color: colorScheme.primary),
                      hintText: 'https://instagram.com/yourpage',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    keyboardType: TextInputType.url,
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _twitterController,
                    decoration: InputDecoration(
                      labelText: 'Twitter',
                      prefixIcon: Icon(Icons.alternate_email_rounded, color: colorScheme.primary),
                      hintText: 'https://twitter.com/yourpage',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    keyboardType: TextInputType.url,
                    enabled: !_isLoading,
                  ),
                ],
              ),

              // Restaurant Details Section
              _buildSectionCard(
                context,
                title: 'Restaurant Details',
                icon: Icons.restaurant_outlined,
                iconColor: Colors.deepOrange,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCuisineType,
                    decoration: InputDecoration(
                      labelText: 'Cuisine Type',
                      prefixIcon: Icon(Icons.restaurant_menu_rounded, color: colorScheme.primary),
                      hintText: 'Select cuisine type',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                    items: CuisineTypes.all.map((cuisine) {
                      return DropdownMenuItem<String>(
                        value: cuisine.name,
                        child: Row(
                          children: [
                            Icon(
                              cuisine.icon,
                              size: 20,
                              color: cuisine.color,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              cuisine.name,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: _isLoading
                        ? null
                        : (value) {
                            setState(() {
                              _selectedCuisineType = value;
                            });
                          },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _priceRange,
                    decoration: InputDecoration(
                      labelText: 'Price Range',
                      prefixIcon: Icon(Icons.attach_money_rounded, color: colorScheme.primary),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colorScheme.primary, width: 2),
                      ),
                    ),
                items: const [
                  DropdownMenuItem(
                    value: '\$',
                    child: Text('\$ - Budget Friendly'),
                  ),
                  DropdownMenuItem(
                    value: '\$\$',
                    child: Text('\$\$ - Moderate'),
                  ),
                  DropdownMenuItem(
                    value: '\$\$\$',
                    child: Text('\$\$\$ - Expensive'),
                  ),
                  DropdownMenuItem(
                    value: '\$\$\$\$',
                    child: Text('\$\$\$\$ - Very Expensive'),
                  ),
                ],
                onChanged: _isLoading
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _priceRange = value);
                        }
                      },
                  ),
                ],
              ),

              // Operating Hours Section
              _buildSectionCard(
                context,
                title: 'Operating Hours',
                icon: Icons.schedule_outlined,
                iconColor: Colors.teal,
                children: [
                  _buildOperatingHoursContent(),
                ],
              ),
              const SizedBox(height: 32),

              // Update Button
              Container(
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    colors: [colorScheme.primary, colorScheme.primary.withOpacity(0.8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updateRestaurant,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.save_rounded, size: 22),
                            const SizedBox(width: 8),
                            Text(
                              'Update Restaurant',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
