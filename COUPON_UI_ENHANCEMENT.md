# Coupon UI Enhancement - Premium Redesign

## Overview
This document describes the comprehensive redesign of the coupon card UI to make it more premium, visually appealing, and uniquely branded for each restaurant.

## Changes Implemented

### 1. Database Schema Update
- **File**: `database/add_cover_image_url.sql`
- Added `cover_image_url` column to `restaurants` table
- Stores the hero/cover image URL used as background for all coupon cards
- Column is nullable (fallback to category-based images if not set)

### 2. Model Updates

#### Restaurant Model (`lib/models/restaurant.dart`)
- Added `coverImageUrl` field
- Updated `fromJson`, `toJson`, and `copyWith` methods

#### Coupon Model (`lib/models/coupon.dart`)
- Added `restaurantCoverImageUrl` field to store cover image from restaurant join
- Updated all serialization methods

### 3. Image Upload Service
- **File**: `lib/services/image_upload_service.dart`
- New service for uploading restaurant cover images
- Features:
  - Automatic resizing to 1200x675px (16:9 aspect ratio)
  - Image compression to 85% quality
  - Uploads to Supabase Storage: `restaurants/{restaurant_id}/cover_image.jpg`
  - Automatic cleanup of temporary files

### 4. Category Fallback System
- **File**: `lib/utils/category_fallback_images.dart`
- Provides category-based placeholder images when restaurant hasn't uploaded a cover image
- Supports multiple cuisine types: Asian, Italian, Fast Food, Cafe, Bar, Mexican, Seafood, Steakhouse, Mediterranean
- Falls back to default image if category not found

### 5. Premium Coupon Card Redesign
- **File**: `lib/widgets/coupon_card.dart`
- Complete redesign with premium features:

#### Visual Enhancements:
- **Hero Image Section** (180px height):
  - Restaurant cover image as full-width background
  - Dark gradient overlay for text readability
  - Fallback to category-based images if no cover image

- **Prominent Discount Badge**:
  - Large, bold text (36px for value, 18px for "OFF")
  - Orange color with white text
  - Drop shadow for depth
  - Rounded corners (12px)
  - Positioned bottom-left of hero image

- **Urgency Indicators**:
  - "Almost Gone!" (red) - when remaining < 10
  - "Ending Soon" (orange) - when expiring within 7 days
  - "New" (green) - when created < 3 days ago
  - Positioned top-right of hero image

- **Card Styling**:
  - Elevation: 4-6 for depth
  - Shadow: subtle, black with 15% opacity
  - Border radius: 16px
  - Tap animation (scale to 0.98)

- **Performance Optimizations**:
  - `RepaintBoundary` to isolate card repaints
  - `CachedNetworkImage` for image caching
  - Lazy loading support

### 6. Restaurant Edit Screen Updates
- **File**: `lib/features/restaurant/dashboard/edit_restaurant_screen.dart`
- Added cover image upload section:
  - Image picker with camera/gallery options
  - Automatic 16:9 aspect ratio cropping using `image_cropper`
  - Preview of current and new cover images
  - Upload on save

### 7. Repository Updates
- **File**: `lib/services/coupon_repository.dart`
- Updated queries to fetch `cover_image_url` from restaurants table
- Includes cover image in coupon data for UI rendering

### 8. Dependencies Added
- `image_cropper: ^5.0.1` - For 16:9 aspect ratio cropping
- `image: ^4.3.0` - For image processing (resize, compress, crop)

## Database Migration

Run the following SQL in your Supabase SQL Editor:

```sql
-- Add cover_image_url column to restaurants table
ALTER TABLE restaurants 
ADD COLUMN IF NOT EXISTS cover_image_url TEXT;
```

## Usage

### For Restaurant Owners:
1. Go to Restaurant Dashboard → Edit Restaurant
2. Scroll to "Cover Image (for Coupons)" section
3. Click "Gallery" or "Camera" to select an image
4. Crop image to 16:9 aspect ratio (enforced automatically)
5. Save restaurant - image will be uploaded automatically

### For Users:
- Coupon cards automatically display restaurant cover images
- If no cover image exists, category-based fallback images are used
- Premium design with prominent discount badges and urgency indicators

## Expected Outcomes

✅ Each coupon visually reflects the restaurant's brand  
✅ Users can instantly recognize restaurants from thumbnails  
✅ Premium, polished appearance comparable to major food apps  
✅ Discount value is impossible to miss  
✅ Urgency indicators drive action ("52 left", "Ending Soon")  
✅ Professional appearance increases perceived value  
✅ One-image approach keeps restaurant workflow simple  

## Technical Notes

- Cover images are stored in Supabase Storage bucket: `restaurant-images`
- Path format: `restaurants/{restaurant_id}/cover_image.jpg`
- Images are automatically resized to 1200x675px and compressed to 85% quality
- Fallback images should be placed in `assets/images/categories/` directory
- Category fallback mapping is defined in `CategoryFallbackImages` class

## Future Enhancements

- Add more category fallback images
- Implement image optimization on upload (WebP format)
- Add image CDN for faster loading
- Support for multiple cover images (seasonal themes)

