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
  static const mapAttribution = '© OpenStreetMap · CARTO';
  static const lightTileUrl =
      'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png';
  static const darkTileUrl =
      'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png';
  static const tileSubdomains = ['a', 'b', 'c', 'd'];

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

  /// Crisp Blue & White Google Map style for light mode.
  static const String googleMapStyleLight = '''
[
  {"elementType":"geometry","stylers":[{"color":"#f2f6fc"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#3d5270"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#ffffff"},{"weight":2}]},
  {"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#0b5ed7"}]},
  {"featureType":"landscape.natural","elementType":"geometry","stylers":[{"color":"#e8f0fa"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#dcebf9"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#285c94"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#d8e4f2"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#e6effc"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#c2d6f2"}]},
  {"featureType":"road.local","elementType":"labels.text.fill","stylers":[{"color":"#5c7291"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#bfd9f8"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#25589c"}]}
]
''';

  /// Sleek Black & Blue dark Google Map style (default dark theme).
  static const String googleMapStyleDark = '''
[
  {"elementType":"geometry","stylers":[{"color":"#070c16"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#7f99bd"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#05080f"},{"weight":2}]},
  {"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#cfe2ff"}]},
  {"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#4da3ff"}]},
  {"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#0b1322"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#0c1c33"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#4c7bb8"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#111e33"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#08101d"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#172a47"}]},
  {"featureType":"road.arterial","elementType":"geometry.stroke","stylers":[{"color":"#0b1629"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#1f3961"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#0e1f38"}]},
  {"featureType":"road.local","elementType":"labels.text.fill","stylers":[{"color":"#657fa3"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#06152b"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#3b78bd"}]}
]
''';
}
