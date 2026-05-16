import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../models/coupon.dart';
import '../../../models/restaurant.dart';

final savedCouponsProvider = FutureProvider<List<Coupon>>((ref) async {
  final repository = ref.watch(savedRepositoryProvider);
  return repository.fetchSavedCoupons();
});

final savedRestaurantsProvider = FutureProvider<List<Restaurant>>((ref) async {
  final repository = ref.watch(savedRepositoryProvider);
  return repository.fetchSavedRestaurants();
});

final isCouponSavedProvider = FutureProvider.family<bool, String>((
  ref,
  couponId,
) async {
  final repository = ref.watch(savedRepositoryProvider);
  return repository.isCouponSaved(couponId);
});

final isRestaurantSavedProvider = FutureProvider.family<bool, String>((
  ref,
  restaurantId,
) async {
  final repository = ref.watch(savedRepositoryProvider);
  return repository.isRestaurantSaved(restaurantId);
});
