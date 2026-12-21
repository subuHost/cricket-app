import 'dart:math';

import 'geohash.dart';

/// A named area people pick instead of sharing their location.
class Locality {
  const Locality(this.name, this.city, this.latitude, this.longitude);

  final String name;
  final String city;

  /// Rough centre of the area. Only its 5-character geohash is ever saved.
  final double latitude;
  final double longitude;

  String get geohash5 => coarseGeohash(latitude, longitude);

  /// Distance in km to a point (haversine).
  double distanceKm(double lat, double lng) {
    const r = 6371.0;
    double rad(double d) => d * pi / 180;
    final dLat = rad(lat - latitude);
    final dLng = rad(lng - longitude);
    final a =
        pow(sin(dLat / 2), 2) +
        cos(rad(latitude)) * cos(rad(lat)) * pow(sin(dLng / 2), 2);
    return 2 * r * asin(sqrt(a));
  }
}

/// The finder launches in Pune. Add more cities by appending to this list.
const localities = <Locality>[
  Locality('Akurdi', 'Pune', 18.6480, 73.7690),
  Locality('Aundh', 'Pune', 18.5580, 73.8075),
  Locality('Balewadi', 'Pune', 18.5770, 73.7790),
  Locality('Baner', 'Pune', 18.5590, 73.7868),
  Locality('Bavdhan', 'Pune', 18.5156, 73.7820),
  Locality('Bhosari', 'Pune', 18.6200, 73.8500),
  Locality('Bibwewadi', 'Pune', 18.4700, 73.8640),
  Locality('Camp', 'Pune', 18.5196, 73.8768),
  Locality('Chinchwad', 'Pune', 18.6446, 73.7926),
  Locality('Deccan', 'Pune', 18.5167, 73.8417),
  Locality('Dhanori', 'Pune', 18.5940, 73.9030),
  Locality('Dhayari', 'Pune', 18.4450, 73.8150),
  Locality('Hadapsar', 'Pune', 18.5089, 73.9260),
  Locality('Hinjewadi', 'Pune', 18.5913, 73.7389),
  Locality('Kalyani Nagar', 'Pune', 18.5463, 73.9033),
  Locality('Katraj', 'Pune', 18.4529, 73.8656),
  Locality('Kharadi', 'Pune', 18.5515, 73.9348),
  Locality('Kondhwa', 'Pune', 18.4776, 73.8907),
  Locality('Kothrud', 'Pune', 18.5074, 73.8077),
  Locality('Magarpatta', 'Pune', 18.5146, 73.9298),
  Locality('Moshi', 'Pune', 18.6720, 73.8480),
  Locality('Nigdi', 'Pune', 18.6510, 73.7700),
  Locality('Pashan', 'Pune', 18.5384, 73.7945),
  Locality('Pimple Saudagar', 'Pune', 18.5990, 73.7990),
  Locality('Pimpri', 'Pune', 18.6298, 73.7997),
  Locality('Shivajinagar', 'Pune', 18.5308, 73.8475),
  Locality('Sinhagad Road', 'Pune', 18.4800, 73.8250),
  Locality('Swargate', 'Pune', 18.5018, 73.8636),
  Locality('Undri', 'Pune', 18.4560, 73.9170),
  Locality('Viman Nagar', 'Pune', 18.5679, 73.9143),
  Locality('Vishrantwadi', 'Pune', 18.5730, 73.8780),
  Locality('Wagholi', 'Pune', 18.5808, 73.9787),
  Locality('Wakad', 'Pune', 18.5975, 73.7700),
  Locality('Warje', 'Pune', 18.4836, 73.8016),
  Locality('Yerawada', 'Pune', 18.5529, 73.8796),
];

Locality? localityNamed(String name) {
  for (final l in localities) {
    if (l.name == name) return l;
  }
  return null;
}

/// The listed locality closest to a point, if one is within [maxKm].
Locality? nearestLocality(double lat, double lng, {double maxKm = 8}) {
  Locality? best;
  var bestKm = maxKm;
  for (final l in localities) {
    final d = l.distanceKm(lat, lng);
    if (d <= bestKm) {
      best = l;
      bestKm = d;
    }
  }
  return best;
}
