import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../features/restaurant/dashboard/places_service.dart';

/// Google Places API service with automatic fallback to Nominatim
/// 
/// This service provides accurate address autocomplete using Google Places API.
/// If the API key is not configured or if Google API fails, it automatically
/// falls back to the free Nominatim service.
class GooglePlacesService extends PlacesService {
  final Dio _dio;
  final String _apiKey;
  final PlacesService _nominatimFallback;
  String? _sessionToken;

  GooglePlacesService({super.dio})
      : _dio = dio ?? Dio(),
        _apiKey = dotenv.env['GOOGLE_PLACES_API_KEY'] ?? '',
        _nominatimFallback = PlacesService(dio: dio);

  /// Check if Google Places API is available (has API key)
  bool get isGooglePlacesAvailable => _apiKey.isNotEmpty;

  /// Generate a new session token for cost optimization
  String _generateSessionToken() {
    _sessionToken = DateTime.now().millisecondsSinceEpoch.toString();
    return _sessionToken!;
  }

  @override
  Future<List<PlaceSuggestion>> suggest(
    String query, {
    String? countryCode,
    int limit = 12,
    double? biasLat,
    double? biasLon,
    CancelToken? cancelToken,
  }) async {
    if (query.trim().isEmpty) return [];

    // If no API key, fallback to Nominatim immediately
    if (!isGooglePlacesAvailable) {
      return _nominatimFallback.suggest(
        query,
        countryCode: countryCode,
        limit: limit,
        biasLat: biasLat,
        biasLon: biasLon,
        cancelToken: cancelToken,
      );
    }

    try {
      // Generate session token for cost optimization
      final sessionToken = _generateSessionToken();

      // Build location bias if provided
      String? locationBias;
      if (biasLat != null && biasLon != null) {
        locationBias = '$biasLat,$biasLon';
      }

      // Build component restrictions for country
      String? components;
      if (countryCode != null && countryCode.isNotEmpty) {
        components = 'country:${countryCode.toUpperCase()}';
      }

      final params = <String, dynamic>{
        'input': query.trim(),
        'key': _apiKey,
        'types': 'address', // Restrict to addresses only
        'language': 'en',
        'sessiontoken': sessionToken,
      };

      if (components != null) {
        params['components'] = components;
      }

      if (locationBias != null) {
        params['location'] = locationBias;
        params['radius'] = 50000; // 50km radius
      }

      final response = await _dio.get(
        'https://maps.googleapis.com/maps/api/place/autocomplete/json',
        queryParameters: params,
        cancelToken: cancelToken,
      );

      // Check for API errors
      if (response.statusCode != 200) {
        throw Exception('Google Places API returned status ${response.statusCode}');
      }

      final status = response.data['status'] as String?;
      if (status != 'OK' && status != 'ZERO_RESULTS') {
        // For non-critical errors, fallback to Nominatim
        if (status == 'REQUEST_DENIED' || status == 'INVALID_REQUEST') {
          throw Exception('Google Places API error: $status');
        }
        // For OVER_QUERY_LIMIT or other errors, try Nominatim
        return _nominatimFallback.suggest(
          query,
          countryCode: countryCode,
          limit: limit,
          biasLat: biasLat,
          biasLon: biasLon,
          cancelToken: cancelToken,
        );
      }

      final predictions = response.data['predictions'] as List?;
      if (predictions == null || predictions.isEmpty) {
        // No results from Google, try Nominatim
        return _nominatimFallback.suggest(
          query,
          countryCode: countryCode,
          limit: limit,
          biasLat: biasLat,
          biasLon: biasLon,
          cancelToken: cancelToken,
        );
      }

      // Convert Google predictions to PlaceSuggestion format
      final List<PlaceSuggestion> suggestions = [];
      for (var prediction in predictions.take(limit)) {
        final placeId = prediction['place_id'] as String;
        
        // Get place details for coordinates and address components
        final details = await _getPlaceDetails(placeId, sessionToken);
        if (details != null) {
          suggestions.add(details);
        }
      }

      // If we got results, return them; otherwise fallback to Nominatim
      if (suggestions.isNotEmpty) {
        return suggestions;
      } else {
        return _nominatimFallback.suggest(
          query,
          countryCode: countryCode,
          limit: limit,
          biasLat: biasLat,
          biasLon: biasLon,
          cancelToken: cancelToken,
        );
      }
    } catch (e) {
      // On any error, fallback to Nominatim
      if (cancelToken?.isCancelled ?? false) {
        return [];
      }
      return _nominatimFallback.suggest(
        query,
        countryCode: countryCode,
        limit: limit,
        biasLat: biasLat,
        biasLon: biasLon,
        cancelToken: cancelToken,
      );
    }
  }

  /// Get detailed place information including coordinates
  Future<PlaceSuggestion?> _getPlaceDetails(String placeId, String sessionToken) async {
    try {
      final response = await _dio.get(
        'https://maps.googleapis.com/maps/api/place/details/json',
        queryParameters: {
          'place_id': placeId,
          'key': _apiKey,
          'fields': 'formatted_address,geometry,address_components,place_id',
          'language': 'en',
          'sessiontoken': sessionToken,
        },
      );

      if (response.statusCode != 200 || response.data['status'] != 'OK') {
        return null;
      }

      final result = response.data['result'];
      final geometry = result['geometry'];
      final location = geometry['location'];
      final lat = (location['lat'] as num).toDouble();
      final lon = (location['lng'] as num).toDouble();

      // Validate coordinates
      if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
        return null;
      }

      // Parse address components
      final components = result['address_components'] as List;
      final addressMap = <String, dynamic>{};
      
      for (var component in components) {
        final types = component['types'] as List;
        final longName = component['long_name'] as String;
        final shortName = component['short_name'] as String;
        
        if (types.contains('street_number')) {
          addressMap['house_number'] = longName;
        } else if (types.contains('route')) {
          addressMap['road'] = longName;
        } else if (types.contains('locality')) {
          addressMap['city'] = longName;
        } else if (types.contains('administrative_area_level_1')) {
          addressMap['state'] = longName;
        } else if (types.contains('postal_code')) {
          addressMap['postcode'] = longName;
        } else if (types.contains('country')) {
          addressMap['country'] = longName;
          addressMap['country_code'] = shortName;
        }
      }

      return PlaceSuggestion(
        displayName: result['formatted_address'] as String,
        lat: lat,
        lon: lon,
        address: addressMap,
      );
    } catch (e) {
      return null;
    }
  }

  @override
  Future<PlaceSuggestion?> reverseGeocode(double lat, double lon, {CancelToken? cancelToken}) async {
    if (!isGooglePlacesAvailable) {
      return _nominatimFallback.reverseGeocode(lat, lon, cancelToken: cancelToken);
    }

    try {
      final response = await _dio.get(
        'https://maps.googleapis.com/maps/api/geocode/json',
        queryParameters: {
          'latlng': '$lat,$lon',
          'key': _apiKey,
          'language': 'en',
        },
        cancelToken: cancelToken,
      );

      if (response.statusCode != 200 || 
          response.data['status'] != 'OK' ||
          (response.data['results'] as List).isEmpty) {
        return _nominatimFallback.reverseGeocode(lat, lon, cancelToken: cancelToken);
      }

      final result = response.data['results'][0];
      final geometry = result['geometry'];
      final location = geometry['location'];
      final addressMap = <String, dynamic>{};
      
      for (var component in result['address_components'] as List) {
        final types = component['types'] as List;
        final longName = component['long_name'] as String;
        final shortName = component['short_name'] as String;
        
        if (types.contains('street_number')) {
          addressMap['house_number'] = longName;
        } else if (types.contains('route')) {
          addressMap['road'] = longName;
        } else if (types.contains('locality')) {
          addressMap['city'] = longName;
        } else if (types.contains('administrative_area_level_1')) {
          addressMap['state'] = longName;
        } else if (types.contains('postal_code')) {
          addressMap['postcode'] = longName;
        } else if (types.contains('country')) {
          addressMap['country'] = longName;
          addressMap['country_code'] = shortName;
        }
      }

      return PlaceSuggestion(
        displayName: result['formatted_address'] as String,
        lat: (location['lat'] as num).toDouble(),
        lon: (location['lng'] as num).toDouble(),
        address: addressMap,
      );
    } catch (e) {
      if (cancelToken?.isCancelled ?? false) {
        return null;
      }
      return _nominatimFallback.reverseGeocode(lat, lon, cancelToken: cancelToken);
    }
  }
}

