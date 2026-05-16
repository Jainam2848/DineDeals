import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode, debugPrint;
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../shared/supabase_service.dart';
import '../../core/constants/app_constants.dart';

class ImageUploadService {
  final SupabaseClient _client = SupabaseService.client;

  Future<String> uploadRestaurantCoverImage({
    File? imageFile,
    Uint8List? imageBytes,
    required String restaurantId,
  }) async {
    return _uploadProcessedImage(
      bucket: AppConstants.restaurantImagesBucket,
      path: 'restaurants/$restaurantId/cover_image.jpg',
      imageFile: imageFile,
      imageBytes: imageBytes,
    );
  }

  Future<String> uploadCouponCoverImage({
    File? imageFile,
    Uint8List? imageBytes,
    required String couponId,
  }) async {
    return _uploadProcessedImage(
      bucket: AppConstants.couponImagesBucket,
      path: 'coupons/$couponId/cover_image.jpg',
      imageFile: imageFile,
      imageBytes: imageBytes,
    );
  }

  Future<void> deleteRestaurantCoverImage(String restaurantId) async {
    try {
      final filePath = 'restaurants/$restaurantId/cover_image.jpg';
      await _client.storage.from(AppConstants.restaurantImagesBucket).remove([filePath]);
      if (kDebugMode) {
        debugPrint('✅ Cover image deleted for restaurant: $restaurantId');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to delete cover image: $e');
      }
    }
  }

  Future<String> _uploadProcessedImage({
    required String bucket,
    required String path,
    File? imageFile,
    Uint8List? imageBytes,
  }) async {
    try {
      final processed = await _processImageBytes(imageFile: imageFile, imageBytes: imageBytes);

      if (kIsWeb) {
        await _client.storage.from(bucket).uploadBinary(
              path,
              processed,
              fileOptions: const FileOptions(
                upsert: true,
                contentType: 'image/jpeg',
              ),
            );
      } else {
        final tempDir = Directory.systemTemp;
        final tempFile = File('${tempDir.path}/${DateTime.now().millisecondsSinceEpoch}.jpg');
        await tempFile.writeAsBytes(processed);

        try {
          await _client.storage.from(bucket).upload(
                path,
                tempFile,
                fileOptions: const FileOptions(
                  upsert: true,
                  contentType: 'image/jpeg',
                ),
              );
        } finally {
          try {
            if (await tempFile.exists()) {
              await tempFile.delete();
            }
          } catch (_) {}
        }
      }

      final publicUrl = _client.storage.from(bucket).getPublicUrl(path);
      if (kDebugMode) {
        debugPrint('✅ Uploaded image: $publicUrl');
      }
      return publicUrl;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to upload image: $e');
      }
      
      String errorMessage = 'Failed to upload image';
      final errorString = e.toString().toLowerCase();
      
      if (errorString.contains('network') || errorString.contains('timeout') || errorString.contains('connection')) {
        errorMessage = 'Network error. Please check your connection and try again.';
      } else if (errorString.contains('quota') || errorString.contains('storage') || errorString.contains('limit')) {
        errorMessage = 'Storage quota exceeded. Please contact support.';
      } else if (errorString.contains('format') || errorString.contains('decode') || errorString.contains('invalid')) {
        errorMessage = 'Invalid image format. Please use JPG or PNG.';
      } else if (errorString.contains('permission') || errorString.contains('denied')) {
        errorMessage = 'Permission denied. Please check your storage permissions.';
      } else if (errorString.contains('size') || errorString.contains('too large')) {
        errorMessage = 'Image is too large. Please use a smaller image.';
      }
      
      throw Exception(errorMessage);
    }
  }

  Future<Uint8List> _processImageBytes({
    File? imageFile,
    Uint8List? imageBytes,
  }) async {
    Uint8List bytes;
    if (kIsWeb) {
      if (imageBytes == null) {
        throw Exception('imageBytes is required for web platform');
      }
      bytes = imageBytes;
    } else {
      if (imageFile == null) {
        throw Exception('imageFile is required for mobile platform');
      }
      bytes = await imageFile.readAsBytes();
    }

    final originalImage = img.decodeImage(bytes);
    if (originalImage == null) {
      throw Exception('Failed to decode image');
    }

    // Preserve user's crop - only resize if image is too large
    // Maximum dimensions to prevent huge uploads while maintaining quality
    const maxWidth = 2400;
    const maxHeight = 2400;
    
    img.Image processedImage = originalImage;
    
    // Only resize if image exceeds maximum dimensions, maintaining aspect ratio
    if (originalImage.width > maxWidth || originalImage.height > maxHeight) {
      double scale = 1.0;
      if (originalImage.width > maxWidth) {
        scale = maxWidth / originalImage.width;
      }
      if (originalImage.height > maxHeight) {
        final heightScale = maxHeight / originalImage.height;
        if (heightScale < scale) {
          scale = heightScale;
        }
      }
      
      final newWidth = (originalImage.width * scale).round();
      final newHeight = (originalImage.height * scale).round();
      
      processedImage = img.copyResize(
        originalImage,
        width: newWidth,
        height: newHeight,
        interpolation: img.Interpolation.cubic, // Better quality interpolation
      );
    }

    // Use high quality compression (95%) to preserve image quality
    // User has already cropped the image, so we preserve their crop exactly
    return Uint8List.fromList(img.encodeJpg(processedImage, quality: 95));
  }
}
