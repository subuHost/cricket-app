import 'package:geolocator/geolocator.dart';

import 'geohash.dart';
import 'localities.dart';

/// The result of "use my location": only the coarse square and the nearest
/// listed area are kept. The exact position is never saved.
class CoarseLocation {
  const CoarseLocation({required this.geohash5, this.locality});

  final String geohash5;

  /// The nearest listed area, if one is close enough.
  final Locality? locality;
}

/// Why the location could not be read, shown to the person.
class LocationUnavailable implements Exception {
  const LocationUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads the phone's approximate location (Android "approximate" permission
/// is enough; we only need about 5 km).
class LocationService {
  const LocationService();

  Future<CoarseLocation> coarseLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationUnavailable('Turn on location on your phone.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const LocationUnavailable(
        'Location permission was not given. Pick your area from the list.',
      );
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return CoarseLocation(
      geohash5: coarseGeohash(pos.latitude, pos.longitude),
      locality: nearestLocality(pos.latitude, pos.longitude),
    );
  }
}
