import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io';
import '../../../core/providers.dart';
import '../../../core/constants/cuisine_types.dart';
import '../../../services/shared/supabase_service.dart';
import '../../../services/shared/image_upload_service.dart';
import '../../../core/utils/validators.dart';
import 'address_providers.dart';
import '../../../utils/error_message_helper.dart';
import '../../../widgets/crop_image_screen.dart';

class CreateRestaurantScreen extends ConsumerStatefulWidget {
  const CreateRestaurantScreen({super.key});

  @override
  ConsumerState<CreateRestaurantScreen> createState() => _CreateRestaurantScreenState();
}

class _CreateRestaurantScreenState extends ConsumerState<CreateRestaurantScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _unitNumberController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _phoneController = TextEditingController();
  final _websiteController = TextEditingController();
  
  String? _selectedCuisineType;
  double? _selectedLat;
  double? _selectedLon;
  
  // Operating hours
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

  @override
  void initState() {
    super.initState();
    // Set default state to Saskatchewan
    _stateController.text = 'Saskatchewan';
    
    // Initialize operating hours with default values
    for (var day in _daysOfWeek) {
      _operatingHours[day] = {
        'open': '9:00',
        'close': '10:00',
        'openPeriod': 'AM',
        'closePeriod': 'PM',
        'closed': 'false',
      };
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _unitNumberController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _postalCodeController.dispose();
    _phoneController.dispose();
    _websiteController.dispose();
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
      
      debugPrint('🖼️ [CreateRestaurant] Starting image crop');
      debugPrint('🖼️ [CreateRestaurant] Image size: ${imageBytes.length} bytes');
      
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
        debugPrint('🖼️ [CreateRestaurant] Cropping cancelled by user');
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
      
      debugPrint('🖼️ [CreateRestaurant] ✅ Crop successful, size: ${croppedBytes.length} bytes');
      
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

  Future<void> _createRestaurant() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final userId = SupabaseService.currentUserId;
      if (userId == null) {
        throw Exception('User not authenticated');
      }

      // Get coordinates - priority: 1) Selected from autocomplete, 2) Manual entry, 3) Try geocoding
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
      // Manual coordinate entry has been removed
      
      // Third, if still no coordinates, try Google Geocoding API as last resort
      if (latitude == null || longitude == null) {
        try {
          // Build address with unit number if provided
          // Address is built from individual fields when saving
          // Geocoding removed - coordinates must be entered manually
        } catch (e) {
          debugPrint('❌ Error processing address: $e');
        }
      }
      
      // Coordinates are set via address autocomplete
      // If coordinates are missing, they will be null (acceptable)

      // Build operating hours JSON
      final operatingHoursJson = <String, dynamic>{};
      for (var day in _daysOfWeek) {
        final dayData = _operatingHours[day]!;
        final isClosed = dayData['closed'] == 'true';
        if (isClosed) {
          operatingHoursJson[day] = {'closed': true};
        } else if (dayData['open']!.isNotEmpty && dayData['close']!.isNotEmpty) {
          final openTime = '${dayData['open']} ${dayData['openPeriod']}';
          final closeTime = '${dayData['close']} ${dayData['closePeriod']}';
          operatingHoursJson[day] = {
            'open': openTime,
            'close': closeTime,
            'closed': false,
          };
        }
      }

      final restaurantData = {
        'owner_id': userId,
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim().isEmpty 
            ? 'No description provided' 
            : _descriptionController.text.trim(),
        // Build address with unit number if provided
        'address': _unitNumberController.text.trim().isNotEmpty
            ? '${_unitNumberController.text.trim()}, ${_addressController.text.trim()}'
            : _addressController.text.trim(),
        'city': _cityController.text.trim(),
        'state': _stateController.text.trim(),
        'zip_code': _postalCodeController.text.trim(),
        // Use lat and lon (NOT latitude/longitude)
        'lat': latitude,
        'lon': longitude,
        'phone': _phoneController.text.trim().isEmpty ? null : _phoneController.text.trim(),
        'website': _websiteController.text.trim().isEmpty ? null : _websiteController.text.trim(),
        'cuisine_type': _selectedCuisineType,
        'operating_hours': operatingHoursJson,
        'verified': false,
      };

      final repository = ref.read(restaurantRepositoryProvider);
      final createdRestaurant = await repository.createRestaurant(restaurantData);

      // Upload image if selected
      if (_pickedImage != null) {
        try {
            // For mobile, use File
          final imageUrl = await _imageUploadService.uploadRestaurantCoverImage(
              imageFile: File(_pickedImage!.path),
              restaurantId: createdRestaurant.id,
            );
          
          // Update restaurant with image URL
          await repository.updateRestaurant(createdRestaurant.id, {
            'image_url': imageUrl,
          });
        } catch (e) {
          // Log error but don't fail the entire creation
          debugPrint('Failed to upload image: $e');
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

      // Invalidate providers to refresh lists
      ref.invalidate(restaurantByOwnerProvider);
      ref.invalidate(restaurantsProvider); // This will now update in real-time
      ref.invalidate(restaurantDashboardStatsProvider);
      
      // Give the provider a moment to refresh
      await Future.delayed(const Duration(milliseconds: 300));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Restaurant created successfully! It will be verified by admin.'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'creating restaurant');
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Create Restaurant'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header Section
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    colorScheme.primary,
                    colorScheme.primary.withOpacity(0.8),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.restaurant_menu,
                      size: 48,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Register Your Restaurant',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Create your restaurant profile to start offering coupons',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.9),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),

            // Form Section
            Transform.translate(
              offset: const Offset(0, -16),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Form(
                  key: _formKey,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Basic Information
                        _buildSectionTitle('Basic Information', Icons.info_outline),
                        const SizedBox(height: 16),
                        
                        _buildStyledTextField(
                          controller: _nameController,
                          label: 'Restaurant Name',
                          hint: 'Enter your restaurant name',
                          icon: Icons.restaurant_rounded,
                          validator: (value) => Validators.validateRequired(value, 'Restaurant name'),
                          required: true,
                        ),
                        const SizedBox(height: 16),

                        _buildStyledTextField(
                          controller: _descriptionController,
                          label: 'Description',
                          hint: 'Tell customers about your restaurant...',
                          icon: Icons.description_rounded,
                          maxLines: 4,
                        ),
                        const SizedBox(height: 16),

                        // Cuisine Type Dropdown
                        _buildCuisineTypeDropdown(),

                        const SizedBox(height: 32),

                        // Restaurant Image Section
                        _buildSectionTitle('Restaurant Image', Icons.image_rounded),
                        const SizedBox(height: 16),

                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isLoading ? null : () => _pickImage(ImageSource.gallery),
                                icon: const Icon(Icons.photo_library, size: 20),
                                label: const Text('Pick from Gallery'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isLoading ? null : () => _pickImage(ImageSource.camera),
                                icon: const Icon(Icons.camera_alt, size: 20),
                                label: const Text('Take Photo'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        if (_pickedImage != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            height: 200,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(11),
                                  child: Image.file(
                                          File(_pickedImage!.path),
                                          width: double.infinity,
                                          height: 200,
                                          fit: BoxFit.cover,
                                        ),
                                ),
                                Positioned(
                                  top: 8,
                                  right: 8,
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
                                        child: const Icon(Icons.close, color: Colors.white, size: 20),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 32),

                        // Location
                        _buildSectionTitle('Location', Icons.location_on_rounded),
                        const SizedBox(height: 16),

                        // Unit Number field
                        TextFormField(
                          controller: _unitNumberController,
                          decoration: InputDecoration(
                            hintText: 'e.g., Unit 101, Suite 200',
                            hintStyle: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 15,
                            ),
                            prefixIcon: Icon(Icons.door_front_door, size: 22, color: Colors.grey[600]),
                            filled: true,
                            fillColor: Colors.grey[50],
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: Colors.grey[300]!),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: Colors.grey[300]!),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: Theme.of(context).colorScheme.primary,
                                width: 2,
                              ),
                            ),
                          ),
                          enabled: !_isLoading,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Address autocomplete with suggestions
                        Consumer(
                          builder: (context, ref, _) {
                            final suggestionsAsync = ref.watch(placeSuggestionsProvider);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Address field with autocomplete
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          'Street Address',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.grey[800],
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Text(
                                          '*',
                                          style: TextStyle(
                                            color: Colors.red,
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller: _addressController,
                                      decoration: InputDecoration(
                                        hintText: 'Start typing address...',
                                        hintStyle: TextStyle(
                                          color: Colors.grey[400],
                                          fontSize: 15,
                                        ),
                                        prefixIcon: Icon(Icons.home_rounded, size: 22, color: Colors.grey[600]),
                                        filled: true,
                                        fillColor: Colors.grey[50],
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(12),
                                          borderSide: BorderSide(color: Colors.grey[300]!),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(12),
                                          borderSide: BorderSide(color: Colors.grey[300]!),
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
                                        focusedErrorBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(12),
                                          borderSide: const BorderSide(color: Colors.red, width: 2),
                                        ),
                                        errorStyle: const TextStyle(fontSize: 12),
                                      ),
                                      validator: (value) => Validators.validateRequired(value, 'Address'),
                                      enabled: !_isLoading,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      onChanged: (query) {
                                        // Trigger address suggestions with Canada country code
                                        ref.read(placeSuggestionsProvider.notifier).setQuery(query, countryCode: 'CA');
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                // Address suggestions dropdown
                                suggestionsAsync.when(
                                  data: (suggestions) {
                                    if (suggestions.isEmpty) return const SizedBox.shrink();
                                    return Container(
                                      constraints: const BoxConstraints(maxHeight: 220),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.grey.shade300),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.05),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: ListView.separated(
                                        shrinkWrap: true,
                                        itemCount: suggestions.length,
                                        separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                                        itemBuilder: (context, index) {
                                          final suggestion = suggestions[index];
                                          return ListTile(
                                            dense: true,
                                            leading: Icon(
                                              Icons.location_on_rounded,
                                              color: Theme.of(context).colorScheme.primary,
                                              size: 20,
                                            ),
                                            title: Text(
                                              suggestion.displayName,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 14),
                                            ),
                                            onTap: () {
                                              // Auto-fill all address fields from suggestion
                                              setState(() {
                                                _addressController.text = suggestion.displayName;
                                                _cityController.text = (suggestion.address['city'] ?? 
                                                    suggestion.address['town'] ?? 
                                                    suggestion.address['village'] ?? '').toString();
                                                // Set state to Saskatchewan
                                                _stateController.text = 'Saskatchewan';
                                                _postalCodeController.text = (suggestion.address['postcode'] ?? '').toString();
                                                // Store coordinates from suggestion
                                                _selectedLat = suggestion.lat;
                                                _selectedLon = suggestion.lon;
                                              });
                                              // Update address form provider
                                              ref.read(addressFormProvider.notifier).updateFromSuggestion(suggestion);
                                              // Clear suggestions
                                              ref.read(placeSuggestionsProvider.notifier).setQuery('');
                                            },
                                          );
                                        },
                                      ),
                                    );
                                  },
                                  loading: () => const SizedBox.shrink(),
                                  error: (_, __) => const SizedBox.shrink(),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 16),

                        // City field (auto-filled from suggestion)
                        _buildStyledTextField(
                          controller: _cityController,
                          label: 'City',
                          hint: 'City will auto-fill from address',
                          icon: Icons.location_city_rounded,
                          validator: (value) => Validators.validateRequired(value, 'City'),
                          required: true,
                        ),
                        const SizedBox(height: 16),

                        Row(
                          children: [
                            Expanded(
                              child: _buildStyledTextField(
                                controller: _stateController,
                                label: 'State/Province',
                                hint: 'Saskatchewan',
                                icon: Icons.map_rounded,
                                validator: (value) => Validators.validateRequired(value, 'State/Province'),
                                required: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildStyledTextField(
                                controller: _postalCodeController,
                                label: 'Postal Code',
                                hint: 'Postal code will auto-fill',
                                icon: Icons.markunread_mailbox_rounded,
                                validator: (value) => Validators.validateRequired(value, 'Postal Code'),
                                required: true,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        const SizedBox(height: 32),

                        // Contact
                        _buildSectionTitle('Contact Information', Icons.contact_phone_rounded),
                        const SizedBox(height: 16),

                        _buildStyledTextField(
                          controller: _phoneController,
                          label: 'Phone Number',
                          hint: '(555) 123-4567',
                          icon: Icons.phone_rounded,
                          keyboardType: TextInputType.phone,
                        ),
                        const SizedBox(height: 16),

                        _buildStyledTextField(
                          controller: _websiteController,
                          label: 'Website',
                          hint: 'https://www.yourrestaurant.com',
                          icon: Icons.language_rounded,
                          keyboardType: TextInputType.url,
                        ),

                        const SizedBox(height: 32),

                        // Operating Hours Section
                        _buildSectionTitle('Operating Hours', Icons.access_time_rounded),
                        const SizedBox(height: 16),

                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.grey[300]!),
                          ),
                          child: _buildOperatingHoursContent(),
                        ),

                        const SizedBox(height: 32),

                        // Notice
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.amber[50],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.amber[200]!),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.verified_user, color: Colors.amber[700], size: 24),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Admin Verification Required',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amber[900],
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Your restaurant will be reviewed before going live',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.amber[800],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 32),

                        // Submit Button
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _createRestaurant,
                            style: ElevatedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: _isLoading ? 0 : 3,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 24,
                                    width: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.check_circle, size: 24),
                                      const SizedBox(width: 12),
                                      Text(
                                        'Create Restaurant',
                                        style: theme.textTheme.titleMedium?.copyWith(
                                          color: Colors.white,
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
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            size: 22,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: Colors.grey[900],
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }

  Widget _buildCuisineTypeDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Cuisine Type',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey[800],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: DropdownButtonFormField<String>(
            initialValue: _selectedCuisineType,
            decoration: InputDecoration(
              hintText: 'Select cuisine type',
              hintStyle: TextStyle(
                color: Colors.grey[400],
                fontSize: 15,
              ),
              prefixIcon: Icon(
                Icons.restaurant_menu_rounded,
                size: 22,
                color: Colors.grey[600],
              ),
              filled: true,
              fillColor: Colors.grey[50],
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey[300]!),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey[300]!),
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
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red, width: 2),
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
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Colors.grey[600],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStyledTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int maxLines = 1,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey[800],
              ),
            ),
            if (required) ...[
              const SizedBox(width: 4),
              const Text(
                '*',
                style: TextStyle(
                  color: Colors.red,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: Colors.grey[400],
              fontSize: 15,
            ),
            prefixIcon: Icon(icon, size: 22, color: Colors.grey[600]),
            filled: true,
            fillColor: Colors.grey[50],
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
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
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red, width: 2),
            ),
            errorStyle: const TextStyle(fontSize: 12),
          ),
          validator: validator,
          keyboardType: keyboardType,
          maxLines: maxLines,
          enabled: !_isLoading,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildOperatingHoursContent() {
    return Column(
      children: _daysOfWeek.map((day) {
        final dayData = _operatingHours[day]!;
        final isClosed = dayData['closed'] == 'true';

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      day[0].toUpperCase() + day.substring(1),
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                  Checkbox(
                    value: !isClosed,
                    onChanged: (value) {
                      setState(() {
                        _operatingHours[day]!['closed'] = (value == false)
                            .toString();
                        if (value == false) {
                          _operatingHours[day]!['open'] = '';
                          _operatingHours[day]!['close'] = '';
                        }
                      });
                    },
                  ),
                  const Text('Open'),
                ],
              ),
              if (!isClosed) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        initialValue: dayData['open'],
                        decoration: const InputDecoration(
                          labelText: 'Open',
                          hintText: '9:00',
                        ),
                        onChanged: (value) {
                          _operatingHours[day]!['open'] = value;
                        },
                        enabled: !_isLoading,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: dayData['openPeriod'],
                        decoration: const InputDecoration(
                          labelText: 'Period',
                        ),
                        items: const [
                          DropdownMenuItem(value: 'AM', child: Text('AM')),
                          DropdownMenuItem(value: 'PM', child: Text('PM')),
                        ],
                        onChanged: _isLoading ? null : (value) {
                          setState(() {
                            _operatingHours[day]!['openPeriod'] = value ?? 'AM';
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        initialValue: dayData['close'],
                        decoration: const InputDecoration(
                          labelText: 'Close',
                          hintText: '10:00',
                        ),
                        onChanged: (value) {
                          _operatingHours[day]!['close'] = value;
                        },
                        enabled: !_isLoading,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: dayData['closePeriod'],
                        decoration: const InputDecoration(
                          labelText: 'Period',
                        ),
                        items: const [
                          DropdownMenuItem(value: 'AM', child: Text('AM')),
                          DropdownMenuItem(value: 'PM', child: Text('PM')),
                        ],
                        onChanged: _isLoading ? null : (value) {
                          setState(() {
                            _operatingHours[day]!['closePeriod'] = value ?? 'PM';
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}

