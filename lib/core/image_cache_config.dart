import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Global image cache configuration
/// Limits cache to 100 files (approximately 25-50MB) to reduce storage usage
class AppImageCacheManager {
  static CacheManager? _instance;

  static CacheManager get instance {
    _instance ??= CacheManager(
      Config(
        'app_image_cache',
        stalePeriod: const Duration(days: 3), // Reduced from 7 days to 3 days
        maxNrOfCacheObjects: 100, // Reduced from 200 to 100 images (~25-50MB)
        repo: JsonCacheInfoRepository(databaseName: 'app_image_cache'),
        fileService: HttpFileService(),
      ),
    );
    return _instance!;
  }

  /// Clear the image cache
  static Future<void> clearCache() async {
    await instance.emptyCache();
  }

  /// Get cache size (approximate number of cached files)
  static Future<int> getCacheSize() async {
    try {
      // Note: Getting exact cache size requires iterating through all cache entries
      // This is a simplified version that returns 0 as cache size tracking
      // would require additional implementation
      return 0;
    } catch (e) {
      return 0;
    }
  }
}

