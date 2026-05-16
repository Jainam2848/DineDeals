import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class PlaceSuggestion {
  final String displayName;
  final double lat;
  final double lon;
  final Map<String, dynamic> address; // structured components

  PlaceSuggestion({
    required this.displayName,
    required this.lat,
    required this.lon,
    required this.address,
  });
}

/// A lightweight PlacesService backed by OpenStreetMap Nominatim.
///
/// This is intentionally small and zero-key so it works out-of-the-box for
/// development. For production replace with a billing-aware provider (Google
/// Places, Mapbox, Here, etc.) and implement session tokens.
class PlacesService {
  final Dio _dio;
  final Map<String, List<PlaceSuggestion>> _cache = {};
  static const Duration _cacheExpiry = Duration(minutes: 10);
  final Map<String, DateTime> _cacheTimestamps = {};
  
  PlacesService({Dio? dio}) : _dio = dio ?? Dio() {
    // Set default timeout
    _dio.options.connectTimeout = const Duration(seconds: 5);
    _dio.options.receiveTimeout = const Duration(seconds: 5);
  }

  /// Parse address query into structured components
  Map<String, String?> _parseAddressQuery(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return {};
    
    // Pattern: "123 Main St, City, Province, Postal Code, Country"
    final parts = trimmed.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    
    // Try to extract house number and street
    final streetMatch = RegExp(r'^(\d+\w?)\s+(.+)$', caseSensitive: false).firstMatch(parts.isNotEmpty ? parts[0] : '');
    
    String? houseNumber;
    String? street;
    String? city;
    String? state;
    String? postcode;
    String? country;
    
    if (streetMatch != null) {
      houseNumber = streetMatch.group(1);
      street = streetMatch.group(2);
    } else if (parts.isNotEmpty) {
      street = parts[0];
    }
    
    // Parse remaining parts
    if (parts.length > 1) city = parts[1];
    if (parts.length > 2) state = parts[2];
    if (parts.length > 3) {
      // Check if it's a postal code (contains digits and letters)
      final postcodeMatch = RegExp(r'^[A-Za-z]\d[A-Za-z]\s?\d[A-Za-z]\d$|^\d{5}(-\d{4})?$').firstMatch(parts[3]);
      if (postcodeMatch != null) {
        postcode = parts[3];
        if (parts.length > 4) country = parts[4];
      } else {
        country = parts[3];
        if (parts.length > 4) postcode = parts[4];
      }
    }
    
    return {
      'house_number': houseNumber,
      'street': street,
      'city': city,
      'state': state,
      'postcode': postcode,
      'country': country,
    };
  }

  Future<List<PlaceSuggestion>> suggest(String query, {String? countryCode, int limit = 6, double? biasLat, double? biasLon, CancelToken? cancelToken}) async {
    if (query.trim().isEmpty) return [];
    
    // Check cache first
    final cacheKey = '$query|$countryCode|$biasLat|$biasLon';
    if (_cache.containsKey(cacheKey)) {
      final timestamp = _cacheTimestamps[cacheKey];
      if (timestamp != null && DateTime.now().difference(timestamp) < _cacheExpiry) {
        debugPrint('📦 Using cached results for: $query');
        return _cache[cacheKey]!;
      } else {
        // Cache expired, remove it
        _cache.remove(cacheKey);
        _cacheTimestamps.remove(cacheKey);
      }
    }
    
    final params = <String, Object>{
      'format': 'jsonv2',
      'addressdetails': 1,
      'namedetails': 1,
      'extratags': 1,
      'limit': limit >= 1 ? limit : 6,
      'accept-language': 'en',
    };

    // Parse query into structured components
    final parsed = _parseAddressQuery(query);
    
    // Use structured query if we have enough components
    if (parsed['house_number'] != null && parsed['street'] != null) {
      // Building-level query with house number
      params['street'] = '${parsed['house_number']} ${parsed['street']}';
      if (parsed['city'] != null) params['city'] = parsed['city']!;
      if (parsed['state'] != null) params['state'] = parsed['state']!;
      if (parsed['postcode'] != null) params['postcode'] = parsed['postcode']!;
      if (parsed['country'] != null) {
        params['countrycodes'] = parsed['country']!.toLowerCase();
      } else if (countryCode != null && countryCode.isNotEmpty) {
        params['countrycodes'] = countryCode.toLowerCase();
      }
      debugPrint('🏠 Structured query (house): ${params['street']}');
    } else if (parsed['street'] != null && parsed['city'] != null) {
      // Street + city query
      params['street'] = parsed['street']!;
      params['city'] = parsed['city']!;
      if (parsed['state'] != null) params['state'] = parsed['state']!;
      if (parsed['postcode'] != null) params['postcode'] = parsed['postcode']!;
      if (parsed['country'] != null) {
        params['countrycodes'] = parsed['country']!.toLowerCase();
      } else if (countryCode != null && countryCode.isNotEmpty) {
        params['countrycodes'] = countryCode.toLowerCase();
      }
      debugPrint('📍 Structured query (street+city): ${params['street']}, ${params['city']}');
    } else if (parsed['city'] != null && parsed['state'] != null) {
      // City + state query
      params['city'] = parsed['city']!;
      params['state'] = parsed['state']!;
      if (parsed['postcode'] != null) params['postcode'] = parsed['postcode']!;
      if (parsed['country'] != null) {
        params['countrycodes'] = parsed['country']!.toLowerCase();
      } else if (countryCode != null && countryCode.isNotEmpty) {
        params['countrycodes'] = countryCode.toLowerCase();
      }
      debugPrint('🏙️ Structured query (city+state): ${params['city']}, ${params['state']}');
    } else {
      // Fallback to free-form query only if we can't parse structure
      params['q'] = query.trim();
      if (countryCode != null && countryCode.isNotEmpty) {
        params['countrycodes'] = countryCode.toLowerCase();
      }
      debugPrint('🔍 Free-form query: ${params['q']}');
    }

    // Bias location
    if (biasLat != null && biasLon != null) {
      params['lat'] = biasLat;
      params['lon'] = biasLon;
    } else if (countryCode == 'CA') {
      params['lat'] = 54.0;
      params['lon'] = -106.0;
    }

    try {
      final response = await _dio.get(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: params,
        options: Options(
          headers: {
            'User-Agent': 'restaurantcoupon/1.0 (+https://example.com)'
          },
        ),
        cancelToken: cancelToken,
      );

      final data = response.data as List<dynamic>;
      final List<PlaceSuggestion> parsed = [];
      
      for (final e in data) {
        final lat = double.tryParse(e['lat']?.toString() ?? '') ?? 0.0;
        final lon = double.tryParse(e['lon']?.toString() ?? '') ?? 0.0;
        final addr = (e['address'] as Map?)?.cast<String, dynamic>() ?? {};

        // Build display label with house number prominently shown
        String label = e['display_name'] ?? '';
        final house = (addr['house_number'] ?? addr['house'])?.toString();
        final road = (addr['road'] ?? addr['street'])?.toString();
        final city = (addr['city'] ?? addr['town'] ?? addr['village'])?.toString();
        final state = (addr['state'] ?? '')?.toString();
        final country = (addr['country'] ?? '')?.toString();

        // Prioritize showing house number in label
        if (house != null && house.isNotEmpty && road != null && road.isNotEmpty) {
          final parts = <String>[];
          parts.add('$house $road');
          if (city != null && city.isNotEmpty) parts.add(city);
          if (state != null && state.isNotEmpty) parts.add(state);
          if (country != null && country.isNotEmpty) parts.add(country);
          label = parts.join(', ');
        } else if (road != null && road.isNotEmpty && city != null && city.isNotEmpty) {
          final parts = <String>[];
          parts.add(road);
          parts.add(city);
          if (state != null && state.isNotEmpty) parts.add(state);
          if (country != null && country.isNotEmpty) parts.add(country);
          label = parts.join(', ');
        }

        parsed.add(PlaceSuggestion(displayName: label, lat: lat, lon: lon, address: addr));
      }

      // Score suggestions - heavily favor house numbers
      int scoreFor(Map<String, dynamic> raw) {
        final Map<String, dynamic> rAddr = (raw['address'] as Map?)?.cast<String, dynamic>() ?? {};
        var score = 0;
        if ((rAddr['house_number'] ?? rAddr['house']) != null) score += 100;
        if ((rAddr['road'] ?? rAddr['street']) != null) score += 30;
        final cls = (raw['class'] ?? '')?.toString() ?? '';
        final typ = (raw['type'] ?? '')?.toString() ?? '';
        if (['house', 'building', 'residential', 'address'].contains(typ)) score += 50;
        if (cls == 'place') score += 5;
        return score;
      }

      // Sort by score
      final List<Map<String, dynamic>> rawList = data.map((e) => (e as Map).cast<String, dynamic>()).toList();
      final zipped = <Map<String, dynamic>, PlaceSuggestion>{};
      for (var i = 0; i < rawList.length && i < parsed.length; i++) {
        zipped[rawList[i]] = parsed[i];
      }

      final sorted = rawList
          .map((r) => MapEntry(r, zipped[r]!))
          .toList()
        ..sort((a, b) => scoreFor(b.key).compareTo(scoreFor(a.key)));

      var result = sorted.map((e) => e.value).toList();
      
      // Cache the results
      _cache[cacheKey] = result;
      _cacheTimestamps[cacheKey] = DateTime.now();
      
      return result.cast<PlaceSuggestion>();
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        debugPrint('🚫 Request cancelled');
        return [];
      }
      rethrow;
    }
  }

  Future<PlaceSuggestion?> reverseGeocode(double lat, double lon, {CancelToken? cancelToken}) async {
    try {
      final response = await _dio.get(
        'https://nominatim.openstreetmap.org/reverse',
        queryParameters: {
          'lat': lat,
          'lon': lon,
          'format': 'jsonv2',
          'addressdetails': 1,
        },
        options: Options(
          headers: {
            'User-Agent': 'restaurantcoupon/1.0 (+https://example.com)'
          },
        ),
        cancelToken: cancelToken,
      );

      final d = response.data;
      if (d == null) return null;
      final displayName = d['display_name'] ?? '';
      final address = (d['address'] as Map?)?.cast<String, dynamic>() ?? {};
      return PlaceSuggestion(displayName: displayName, lat: lat, lon: lon, address: address);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        debugPrint('🚫 Reverse geocode cancelled');
        return null;
      }
      rethrow;
    }
  }
}