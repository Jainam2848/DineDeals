import '../utils/date_time_helper.dart';

class OperatingHours {
  final String? open;
  final String? close;
  final bool isClosed;

  OperatingHours({
    this.open,
    this.close,
    this.isClosed = false,
  });

  factory OperatingHours.fromJson(Map<String, dynamic>? json) {
    if (json == null) return OperatingHours(isClosed: true);
    return OperatingHours(
      open: json['open'] as String?,
      close: json['close'] as String?,
      isClosed: json['closed'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'open': open,
      'close': close,
      'closed': isClosed,
    };
  }
}

class Restaurant {
  final String id;
  final String ownerId;
  final String name;
  final String description;
  final String address;
  final double? lat;
  final double? lon;
  final bool verified;
  final String? imageUrl;
  final String? coverImageUrl; // Hero/cover image for coupon backgrounds
  final List<String> photos;
  final String? phone;
  final String? website;
  final String? facebook;
  final String? instagram;
  final String? twitter;
  final String? cuisineType;
  final List<String> categories;
  final String priceRange;
  final Map<String, OperatingHours> operatingHours;
  final String? city;
  final String? state;
  final String? zipCode;
  final String? country;
  final double? latitude;
  final double? longitude;
  final bool isFeatured;
  final DateTime createdAt;

  Restaurant({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.description,
    required this.address,
    this.lat,
    this.lon,
    this.verified = false,
    this.imageUrl,
    this.coverImageUrl,
    this.photos = const [],
    this.phone,
    this.website,
    this.facebook,
    this.instagram,
    this.twitter,
    this.cuisineType,
    this.categories = const [],
    this.priceRange = '\$\$',
    this.operatingHours = const {},
    this.city,
    this.state,
    this.zipCode,
    this.country,
    this.latitude,
    this.longitude,
    this.isFeatured = false,
    required this.createdAt,
  });

  factory Restaurant.fromJson(Map<String, dynamic> json) {
    // Parse operating hours
    Map<String, OperatingHours> hours = {};
    if (json['operating_hours'] != null) {
      final hoursJson = json['operating_hours'] as Map<String, dynamic>;
      hoursJson.forEach((day, data) {
        hours[day] = OperatingHours.fromJson(data as Map<String, dynamic>?);
      });
    }

    // Validate required fields with proper error messages
    final id = json['id'] as String?;
    if (id == null) throw Exception('Missing required field: id');
    
    final ownerId = json['owner_id'] as String?;
    if (ownerId == null) throw Exception('Missing required field: owner_id');
    
    final name = json['name'] as String?;
    if (name == null) throw Exception('Missing required field: name');
    
    final address = json['address'] as String?;
    if (address == null) throw Exception('Missing required field: address');

    return Restaurant(
      id: id,
      ownerId: ownerId,
      name: name,
      description: json['description'] as String? ?? '',
      address: address,
      lat: json['lat'] != null ? (json['lat'] as num).toDouble() : null,
      lon: json['lon'] != null ? (json['lon'] as num).toDouble() : null,
      verified: json['verified'] as bool? ?? false,
      imageUrl: json['image_url'] as String?,
      coverImageUrl: json['cover_image_url'] as String?,
      photos: json['photos'] != null 
          ? List<String>.from(json['photos'] as List)
          : [],
      phone: json['phone'] as String?,
      website: json['website'] as String?,
      facebook: json['facebook'] as String?,
      instagram: json['instagram'] as String?,
      twitter: json['twitter'] as String?,
      cuisineType: json['cuisine_type'] as String?,
      categories: json['categories'] != null
          ? List<String>.from(json['categories'] as List)
          : [],
      priceRange: json['price_range'] as String? ?? '\$\$',
      operatingHours: hours,
      city: json['city'] as String?,
      state: json['state'] as String?,
      zipCode: json['zip_code'] as String?,
      country: json['country'] as String?,
      latitude: json['latitude'] != null ? (json['latitude'] as num).toDouble() : null,
      longitude: json['longitude'] != null ? (json['longitude'] as num).toDouble() : null,
      isFeatured: json['is_featured'] as bool? ?? false,
      createdAt: DateTimeHelper.parseRequiredDateTime(
        json['created_at'] as String?,
        fieldName: 'created_at',
      ),
    );
  }

  Map<String, dynamic> toJson() {
    final hoursJson = <String, dynamic>{};
    operatingHours.forEach((day, hours) {
      hoursJson[day] = hours.toJson();
    });

    return {
      'id': id,
      'owner_id': ownerId,
      'name': name,
      'description': description,
      'address': address,
      'lat': lat,
      'lon': lon,
      'verified': verified,
      'image_url': imageUrl,
      'cover_image_url': coverImageUrl,
      'photos': photos,
      'phone': phone,
      'website': website,
      'facebook': facebook,
      'instagram': instagram,
      'twitter': twitter,
      'cuisine_type': cuisineType,
      'categories': categories,
      'price_range': priceRange,
      'operating_hours': hoursJson,
      'city': city,
      'state': state,
      'zip_code': zipCode,
      'country': country,
      'latitude': latitude,
      'longitude': longitude,
      'is_featured': isFeatured,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Restaurant copyWith({
    String? id,
    String? ownerId,
    String? name,
    String? description,
    String? address,
    double? lat,
    double? lon,
    bool? verified,
    String? imageUrl,
    String? coverImageUrl,
    List<String>? photos,
    String? phone,
    String? website,
    String? facebook,
    String? instagram,
    String? twitter,
    String? cuisineType,
    List<String>? categories,
    String? priceRange,
    Map<String, OperatingHours>? operatingHours,
    String? city,
    String? state,
    String? zipCode,
    String? country,
    double? latitude,
    double? longitude,
    bool? isFeatured,
    DateTime? createdAt,
  }) {
    return Restaurant(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      name: name ?? this.name,
      description: description ?? this.description,
      address: address ?? this.address,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      verified: verified ?? this.verified,
      imageUrl: imageUrl ?? this.imageUrl,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      photos: photos ?? this.photos,
      phone: phone ?? this.phone,
      website: website ?? this.website,
      facebook: facebook ?? this.facebook,
      instagram: instagram ?? this.instagram,
      twitter: twitter ?? this.twitter,
      cuisineType: cuisineType ?? this.cuisineType,
      categories: categories ?? this.categories,
      priceRange: priceRange ?? this.priceRange,
      operatingHours: operatingHours ?? this.operatingHours,
      city: city ?? this.city,
      state: state ?? this.state,
      zipCode: zipCode ?? this.zipCode,
      country: country ?? this.country,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isFeatured: isFeatured ?? this.isFeatured,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  String get fullAddress {
    final parts = <String>[
      address,
      if (city != null) city!,
      if (state != null) state!,
      if (zipCode != null) zipCode!,
    ];
    return parts.join(', ');
  }

  bool get isOpenNow {
    final now = DateTime.now();
    final dayName = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'][now.weekday - 1];
    final hours = operatingHours[dayName];
    
    // Fixed: Explicit null checks before using ! operator
    if (hours == null || hours.isClosed) {
      return false;
    }
    
    final openTime = hours.open;
    final closeTime = hours.close;
    
    if (openTime == null || closeTime == null) {
      return false;
    }

    final currentTime = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return currentTime.compareTo(openTime) >= 0 && currentTime.compareTo(closeTime) <= 0;
  }

  String get displayPhotos {
    if (photos.isNotEmpty) return photos.first;
    return imageUrl ?? '';
  }

  // Backward compatibility getters for existing code
  List<String>? get cuisineTypes => cuisineType != null ? [cuisineType!] : (categories.isNotEmpty ? categories : null);
}
