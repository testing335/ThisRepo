import 'domain.dart';

/// A validated WGS84 coordinate, independent of any map SDK.
final class GeoPoint {
  final double latitude;
  final double longitude;

  const GeoPoint._(this.latitude, this.longitude);

  static const lahore = GeoPoint._(31.5204, 74.3587);

  factory GeoPoint(Object? latitude, Object? longitude) {
    double? coordinate(Object? value) => value is num
        ? value.toDouble()
        : value is String ? double.tryParse(value.trim()) : null;
    final lat = coordinate(latitude), lng = coordinate(longitude);
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite ||
        lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      throw const FormatException('Enter valid latitude and longitude.');
    }
    return GeoPoint._(lat, lng);
  }

  factory GeoPoint.fromJson(Json value) =>
      GeoPoint(value['latitude'], value['longitude']);

  static GeoPoint? tryFromJson(Json value) {
    try {
      return GeoPoint.fromJson(value);
    } on FormatException {
      return null;
    }
  }

  Json toJson() => {'latitude': latitude, 'longitude': longitude};

  String get routeCoordinate => '$longitude,$latitude';

  @override
  bool operator ==(Object other) => other is GeoPoint &&
      latitude == other.latitude && longitude == other.longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

/// Rejects truncated, oversized and out-of-range geometry before rendering.
List<GeoPoint> decodeRoutePolyline(String encoded) {
  if (encoded.isEmpty || encoded.length > 200000) {
    throw const FormatException('Invalid route geometry.');
  }
  var offset = 0, latitude = 0, longitude = 0;
  final points = <GeoPoint>[];
  int component() {
    var shift = 0, value = 0;
    while (true) {
      if (offset >= encoded.length || shift >= 30) {
        throw const FormatException('Invalid route geometry.');
      }
      final byte = encoded.codeUnitAt(offset++) - 63;
      if (byte < 0 || byte > 63) {
        throw const FormatException('Invalid route geometry.');
      }
      value |= (byte & 31) << shift;
      if (byte < 32) return value.isOdd ? ~(value >> 1) : value >> 1;
      shift += 5;
    }
  }

  while (offset < encoded.length) {
    if (points.length >= 20000) {
      throw const FormatException('The route is too large to display.');
    }
    latitude += component();
    longitude += component();
    points.add(GeoPoint(latitude / 1e5, longitude / 1e5));
  }
  if (points.length < 2) {
    throw const FormatException('No usable route geometry was returned.');
  }
  return List.unmodifiable(points);
}
