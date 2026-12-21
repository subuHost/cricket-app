/// Geohash encoding, used to find things near each other.
///
/// Firestore has no "within X km" query. Instead each place stores a short
/// text code for the square it is in; nearby squares share a prefix, so a
/// few range queries find everything close by (Step 16).
///
/// Players store only 5 characters: a square of about 5 km, never their
/// exact position. Grounds can store more.
library;

const _base32 = '0123456789bcdefghjkmnpqrstuvwxyz';

/// Characters a geohash may contain.
final geohashPattern = RegExp(r'^[0-9b-hjkmnp-z]*$');

/// Encodes a latitude and longitude as a geohash of [precision] characters.
String encodeGeohash(double latitude, double longitude, {int precision = 5}) {
  assert(precision > 0 && precision <= 12);
  var latMin = -90.0, latMax = 90.0;
  var lngMin = -180.0, lngMax = 180.0;
  final out = StringBuffer();
  var bit = 0, value = 0;
  var evenBit = true;
  while (out.length < precision) {
    if (evenBit) {
      final mid = (lngMin + lngMax) / 2;
      if (longitude >= mid) {
        value = value * 2 + 1;
        lngMin = mid;
      } else {
        value = value * 2;
        lngMax = mid;
      }
    } else {
      final mid = (latMin + latMax) / 2;
      if (latitude >= mid) {
        value = value * 2 + 1;
        latMin = mid;
      } else {
        value = value * 2;
        latMax = mid;
      }
    }
    evenBit = !evenBit;
    if (++bit == 5) {
      out.write(_base32[value]);
      bit = 0;
      value = 0;
    }
  }
  return out.toString();
}

/// The coarse 5-character code that players may store (about 5 km square).
String coarseGeohash(double latitude, double longitude) =>
    encodeGeohash(latitude, longitude, precision: 5);
