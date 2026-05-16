import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'places_service.dart';
import '../../../services/google_places_service.dart';

// Simple coordinate class to replace LatLng from latlong2
class LatLng {
  final double latitude;
  final double longitude;
  LatLng(this.latitude, this.longitude);
}

// Minimal country list. Replace/expand with a full ISO dataset in assets.
final countryListProvider = Provider<List<Map<String, String>>>((ref) {
  return [
    {'code': 'CA', 'name': 'Canada'},
  ];
});

// Canadian provinces and territories list for dropdowns
final provincesListProvider = Provider<List<Map<String, String>>>((ref) {
  return [
    {'code': 'AB', 'name': 'Alberta'},
    {'code': 'BC', 'name': 'British Columbia'},
    {'code': 'MB', 'name': 'Manitoba'},
    {'code': 'NB', 'name': 'New Brunswick'},
    {'code': 'NL', 'name': 'Newfoundland and Labrador'},
    {'code': 'NS', 'name': 'Nova Scotia'},
    {'code': 'ON', 'name': 'Ontario'},
    {'code': 'PE', 'name': 'Prince Edward Island'},
    {'code': 'QC', 'name': 'Quebec'},
    {'code': 'SK', 'name': 'Saskatchewan'},
    {'code': 'YT', 'name': 'Yukon'},
    {'code': 'NT', 'name': 'Northwest Territories'},
    {'code': 'NU', 'name': 'Nunavut'},
  ];
});

// PlacesService provider - uses Google Places if available, otherwise Nominatim
final placesServiceProvider = Provider<PlacesService>((ref) {
  final googleService = GooglePlacesService();
  // If Google Places is available (has API key), use it; otherwise use Nominatim
  return googleService.isGooglePlacesAvailable ? googleService : PlacesService();
});

// Suggestions provider: debounced with request cancellation
final placeSuggestionsProvider = AsyncNotifierProvider<PlaceSuggestionsNotifier, List<PlaceSuggestion>>(PlaceSuggestionsNotifier.new);

class PlaceSuggestionsNotifier extends AsyncNotifier<List<PlaceSuggestion>> {
  Timer? _debounce;
  CancelToken? _currentCancelToken;

  @override
  Future<List<PlaceSuggestion>> build() async {
    return [];
  }

  void setQuery(String q, {String? countryCode}) {
    // Cancel any pending request
    _currentCancelToken?.cancel();
    _currentCancelToken = CancelToken();
    
    // Cancel any pending debounce
    _debounce?.cancel();
    
    // If query is empty, clear results immediately
    if (q.trim().isEmpty) {
      state = const AsyncValue.data([]);
      return;
    }
    
    // Set loading state
    state = const AsyncValue.loading();
    
    // Debounce the network call - increased to 600ms for better performance
    _debounce = Timer(const Duration(milliseconds: 600), () async {
      final svc = ref.read(placesServiceProvider);
      final token = _currentCancelToken;
      
      try {
        // Read current form location to bias suggestions toward nearby results
        final form = ref.read(addressFormProvider);
        final biasLat = form.location?.latitude;
        final biasLon = form.location?.longitude;
        
        final suggestions = await svc.suggest(
          q,
          countryCode: countryCode,
          biasLat: biasLat,
          biasLon: biasLon,
          cancelToken: token,
        );
        
        // Only update if this request hasn't been cancelled
        if (token != null && !token.isCancelled) {
          try {
            state = AsyncValue.data(suggestions);
          } catch (_) {
            // notifier likely disposed - ignore
          }
        }
      } catch (e, st) {
        // Don't show error if request was cancelled
        if (token != null && !token.isCancelled) {
          try {
            state = AsyncValue.error(e, st);
          } catch (_) {
            // notifier disposed
          }
        }
      }
    });
  }

  void dispose() {
    _debounce?.cancel();
    _currentCancelToken?.cancel();
  }
}

// Selected place details provider (form session-scoped)
final placeSelectionProvider = StateProvider<PlaceSuggestion?>((ref) => null);


// Form model that keeps components & coords in sync
class AddressFormModel {
  String name;
  String? description;
  String? photoUrl;

  String countryCode;
  String? state;
  String? city;
  String? postalCode;
  String addressLine;

  LatLng? location;

  AddressFormModel({
    required this.name,
    this.description,
    this.photoUrl,
    required this.countryCode,
    this.state,
    this.city,
    this.postalCode,
    required this.addressLine,
    this.location,
  });

  AddressFormModel copyWith({
    String? name,
    String? description,
    String? photoUrl,
    String? countryCode,
    String? state,
    String? city,
    String? postalCode,
    String? addressLine,
    LatLng? location,
  }) {
    return AddressFormModel(
      name: name ?? this.name,
      description: description ?? this.description,
      photoUrl: photoUrl ?? this.photoUrl,
      countryCode: countryCode ?? this.countryCode,
      state: state ?? this.state,
      city: city ?? this.city,
      postalCode: postalCode ?? this.postalCode,
      addressLine: addressLine ?? this.addressLine,
      location: location ?? this.location,
    );
  }
}

final addressFormProvider = StateNotifierProvider.autoDispose<AddressFormNotifier, AddressFormModel>((ref) {
  // initialize with sensible defaults. Callers who have a Restaurant model
  // should update this provider (e.g. when editing an existing restaurant).
  return AddressFormNotifier(ref, AddressFormModel(name: '', countryCode: 'CA', addressLine: ''));
});

class AddressFormNotifier extends StateNotifier<AddressFormModel> {
  final Ref ref;
  AddressFormNotifier(this.ref, AddressFormModel state) : super(state);

  void updateFromSuggestion(PlaceSuggestion suggestion) {
    final addr = suggestion.address;
    final country = (addr['country_code'] as String?)?.toUpperCase() ?? state.countryCode;
    final stateName = (addr['state'] as String?) ?? state.state;
    final city = (addr['city'] as String?) ?? (addr['town'] as String?) ?? (addr['village'] as String?);
    final postcode = (addr['postcode'] as String?) ?? state.postalCode;
    state = state.copyWith(
      countryCode: country,
      state: stateName,
      city: city,
      postalCode: postcode,
      addressLine: suggestion.displayName,
      location: LatLng(suggestion.lat, suggestion.lon),
    );
    ref.read(placeSelectionProvider.notifier).state = suggestion;
  }

  void updateCoordinates(LatLng latlng) {
    state = state.copyWith(location: latlng);
  }

  void updateField({String? countryCode, String? stateName, String? city, String? postalCode, String? addressLine}) {
    state = state.copyWith(
      countryCode: countryCode,
      state: stateName,
      city: city,
      postalCode: postalCode,
      addressLine: addressLine,
    );
  }
}
