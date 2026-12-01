import 'package:flutter/foundation.dart';

import 'location.dart';

/// Public map-service configuration. No privileged keys belong in this class.
abstract final class MapSettings {
  static const googleMapsAndroidKey = String.fromEnvironment(
    'GOOGLE_MAPS_ANDROID_KEY',
  );
  static const googleMapsWebKey = String.fromEnvironment(
    'GOOGLE_MAPS_WEB_KEY',
  );
  static const routingBaseUrl = String.fromEnvironment(
    'ROUTING_BASE_URL',
    defaultValue: 'https://routing.openstreetmap.de/routed-car/route/v1/driving',
  );
  static const userAgent = 'ParkNCharge/1.0 (pk.parkncharge.app)';
  static const mapAttribution = 'MapLibre · OpenFreeMap · © OSM';

  /// Free, zero-key MapLibre GL vector tile styles hosted by OpenFreeMap.
  static const mapLibreLightStyleUrl =
      'https://tiles.openfreemap.org/styles/positron';
  static const mapLibreDarkStyleUrl =
      'https://tiles.openfreemap.org/styles/dark';
  static const mapLibreLibertyStyleUrl =
      'https://tiles.openfreemap.org/styles/liberty';

  static String styleUrlForBrightness(bool dark) =>
      dark ? mapLibreDarkStyleUrl : mapLibreLightStyleUrl;

  static String get activeGoogleMapsKey {
    if (kIsWeb) {
      return googleMapsWebKey.trim().isNotEmpty
          ? googleMapsWebKey.trim()
          : googleMapsAndroidKey.trim();
    }
    return googleMapsAndroidKey.trim().isNotEmpty
        ? googleMapsAndroidKey.trim()
        : googleMapsWebKey.trim();
  }

  static bool get hasGoogleMapsKey => activeGoogleMapsKey.isNotEmpty;

  static Uri routingUri(String coordinates) {
    final base = Uri.tryParse(routingBaseUrl);
    if (base == null ||
        base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const FormatException('The directions service is not configured.');
    }
    return base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/$coordinates',
      queryParameters: {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'true',
        'alternatives': 'false',
      },
    );
  }

  static Uri googleDirectionsUri(
    GeoPoint origin,
    GeoPoint destination, {
    String? apiKey,
  }) => Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
    'origin': '${origin.latitude},${origin.longitude}',
    'destination': '${destination.latitude},${destination.longitude}',
    'mode': 'driving',
    'alternatives': 'false',
    'key': (apiKey ?? activeGoogleMapsKey).trim(),
  });

  static Uri googleGeocodingUri(String query, {String? apiKey}) =>
      Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
        'address': query,
        'components': 'country:PK',
        'key': (apiKey ?? activeGoogleMapsKey).trim(),
      });

  static Uri googleReverseGeocodingUri(GeoPoint point, {String? apiKey}) =>
      Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
        'latlng': '${point.latitude},${point.longitude}',
        'key': (apiKey ?? activeGoogleMapsKey).trim(),
      });

  static Uri photonSearchUri(String query) =>
      Uri.https('photon.komoot.io', '/api', {
        'q': query,
        'lat': '${GeoPoint.lahore.latitude}',
        'lon': '${GeoPoint.lahore.longitude}',
        'limit': '6',
        'lang': 'en',
      });

  static Uri nominatimSearchUri(String query) =>
      Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'jsonv2',
        'limit': '5',
        'countrycodes': 'pk',
        'addressdetails': '1',
      });

  static Uri nominatimReverseUri(GeoPoint point) =>
      Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': point.latitude.toStringAsFixed(6),
        'lon': point.longitude.toStringAsFixed(6),
        'format': 'jsonv2',
      });
}
