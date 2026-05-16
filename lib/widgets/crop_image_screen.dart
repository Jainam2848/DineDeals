import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:crop_your_image/crop_your_image.dart';

/// Aspect ratio option for the cropper
class AspectRatioOption {
  final String label;
  final double? ratio; // null for free
  final IconData icon;

  const AspectRatioOption({
    required this.label,
    this.ratio,
    required this.icon,
  });
}

/// A reusable image cropping screen using pure Flutter (no native code issues)
class CropImageScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final double? aspectRatio;
  final bool lockAspectRatio;
  final String title;
  final List<AspectRatioOption>? aspectRatioOptions;

  const CropImageScreen({
    required this.imageBytes,
    this.aspectRatio,
    this.lockAspectRatio = false,
    this.title = 'Crop Image',
    this.aspectRatioOptions,
    super.key,
  });

  @override
  State<CropImageScreen> createState() => _CropImageScreenState();
}

class _CropImageScreenState extends State<CropImageScreen> {
  late CropController _cropController; // Changed from 'late final' to 'late' to allow reassignment
  bool _isCropping = false;
  Size? _imageSize;
  double? _selectedAspectRatio;
  bool _isAspectRatioLocked = false;

  // Default aspect ratio options
  static const List<AspectRatioOption> _defaultAspectRatios = [
    AspectRatioOption(label: 'Free', icon: Icons.crop_free),
    AspectRatioOption(label: '1:1', ratio: 1.0, icon: Icons.crop_square),
    AspectRatioOption(label: '16:9', ratio: 16 / 9, icon: Icons.crop_landscape),
    AspectRatioOption(label: '4:3', ratio: 4 / 3, icon: Icons.crop_portrait),
    AspectRatioOption(label: '3:2', ratio: 3 / 2, icon: Icons.crop_rotate),
  ];

  @override
  void initState() {
    super.initState();
    _cropController = CropController();
    _decodeImage();
    _selectedAspectRatio = widget.aspectRatio;
    _isAspectRatioLocked = widget.lockAspectRatio;
  }

  void _onAspectRatioChanged(AspectRatioOption option) {
    // Recreate controller first to reset crop state
    _cropController = CropController();
    setState(() {
      _selectedAspectRatio = option.ratio;
      _isAspectRatioLocked = option.ratio != null;
    });
    // The ValueKey change forces complete widget rebuild, which will call initialRectBuilder again
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _decodeImage() async {
    final codec = await ui.instantiateImageCodec(widget.imageBytes);
    final frame = await codec.getNextFrame();
    if (mounted) {
      setState(() {
        _imageSize = Size(
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.title),
            if (_imageSize != null)
              Text(
                '${_imageSize!.width.toInt()} × ${_imageSize!.height.toInt()} px',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
              ),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context, null),
        ),
        actions: [
          // Confirm button - pure Flutter, no native issues!
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _isCropping
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.check, size: 28),
                    tooltip: 'Confirm',
                    onPressed: _onConfirm,
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Crop area
          Expanded(
            child: _imageSize == null
                ? Center(
                    child: CircularProgressIndicator(
                      color: primaryColor,
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      return Crop(
                        key: ValueKey('crop_${_selectedAspectRatio}_${_isAspectRatioLocked}'),
                        image: widget.imageBytes,
                        controller: _cropController,
                        aspectRatio: _selectedAspectRatio,
                        fixCropRect: _isAspectRatioLocked && _selectedAspectRatio != null,
                        onCropped: (croppedBytes) {
                          setState(() => _isCropping = false);
                          Navigator.pop(context, croppedBytes);
                        },
                        // Use initialRectBuilder to set crop area based on viewport and image
                        // Calculate crop area that respects the selected aspect ratio
                        initialRectBuilder: (viewportRect, imageRect) {
                          // If no aspect ratio is selected, return full image
                          if (_selectedAspectRatio == null) {
                            return imageRect;
                          }
                          
                          // Calculate crop area that fits within image and maintains aspect ratio
                          final imageAspect = imageRect.width / imageRect.height;
                          final targetAspect = _selectedAspectRatio!;
                          
                          double cropWidth, cropHeight;
                          double cropLeft, cropTop;
                          
                          if (imageAspect > targetAspect) {
                            // Image is wider than target - fit to height
                            cropHeight = imageRect.height;
                            cropWidth = cropHeight * targetAspect;
                            cropLeft = (imageRect.width - cropWidth) / 2;
                            cropTop = 0;
                          } else {
                            // Image is taller than target - fit to width
                            cropWidth = imageRect.width;
                            cropHeight = cropWidth / targetAspect;
                            cropLeft = 0;
                            cropTop = (imageRect.height - cropHeight) / 2;
                          }
                          
                          return Rect.fromLTWH(
                            imageRect.left + cropLeft,
                            imageRect.top + cropTop,
                            cropWidth,
                            cropHeight,
                          );
                        },
                        // Styling to match app theme
                        baseColor: Colors.black,
                        maskColor: Colors.black.withValues(alpha: 0.7),
                        cornerDotBuilder: (size, edgeAlignment) => Container(
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            color: primaryColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                        interactive: true,
                        progressIndicator: Center(
                          child: CircularProgressIndicator(
                            color: primaryColor,
                          ),
                        ),
                      );
                    },
                  ),
          ),
          
          // Aspect ratio selector and info bar
          Container(
            color: Colors.black87,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Aspect ratio buttons
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: (widget.aspectRatioOptions ?? _defaultAspectRatios).map((option) {
                        final isSelected = _selectedAspectRatio == option.ratio;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(option.icon, size: 18),
                                const SizedBox(width: 4),
                                Text(option.label),
                              ],
                            ),
                            selected: isSelected,
                            onSelected: (_) => _onAspectRatioChanged(option),
                            selectedColor: primaryColor,
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : Colors.white70,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                            side: BorderSide(
                              color: isSelected ? primaryColor : Colors.white30,
                              width: 1.5,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Image info and instructions
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: Colors.white.withValues(alpha: 0.7),
                              size: 16,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatSize(widget.imageBytes.length),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.touch_app,
                              color: Colors.white.withValues(alpha: 0.7),
                              size: 16,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Pinch to zoom, drag corners',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onConfirm() {
    if (_isCropping) return;
    
    setState(() => _isCropping = true);
    
    // Crop the image
    _cropController.crop();
  }
}

/// Helper function to show the crop screen and return cropped bytes
Future<Uint8List?> showCropScreen({
  required BuildContext context,
  required Uint8List imageBytes,
  double? aspectRatio,
  bool lockAspectRatio = false,
  String title = 'Crop Image',
  List<AspectRatioOption>? aspectRatioOptions,
}) async {
  return await Navigator.push<Uint8List>(
    context,
    MaterialPageRoute(
      builder: (context) => CropImageScreen(
        imageBytes: imageBytes,
        aspectRatio: aspectRatio,
        lockAspectRatio: lockAspectRatio,
        title: title,
        aspectRatioOptions: aspectRatioOptions,
      ),
    ),
  );
}

