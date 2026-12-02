import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/domain.dart';
import '../core/location.dart';
import '../core/map_settings.dart';
import '../core/session.dart';

/// Live real-world address search & reverse geocoding.
///
/// Uses Google Geocoding API when a Google Maps key is configured, and falls
/// back gracefully to OpenStreetMap Nominatim if Geocoding API is disabled on
/// the key or unreachable. Never attaches Supabase auth headers.
final class PlacesService {
  final http.Client Function() createClient;
  final String? apiKeyOverride;

  PlacesService({
    http.Client Function()? createClient,
    this.apiKeyOverride,
  }) : createClient = createClient ?? http.Client.new;

  String get _apiKey => (apiKeyOverride ?? MapSettings.activeGoogleMapsKey).trim();

  Future<List<RoutePlace>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];
    final client = createClient();
    try {
      if (!kIsWeb && _apiKey.isNotEmpty) {
        try {
          final google = await _searchGoogle(client, trimmed);
          if (google.isNotEmpty) return google;
        } catch (_) {
          // Continue to Photon and Nominatim fallback providers (#52).
        }
      }
      final photon = await _searchPhoton(client, trimmed);
      if (photon.isNotEmpty) return photon;
      try {
        return await _searchNominatim(client, trimmed);
      } catch (_) {
        return const [];
      }
    } finally {
      client.close();
    }
  }

  Future<List<RoutePlace>> _searchPhoton(
    http.Client client,
    String query,
  ) async {
    try {
      final uri = MapSettings.photonSearchUri(query);
      final resp = await client
          .get(
            uri,
            headers: kIsWeb ? null : {'User-Agent': MapSettings.userAgent},
          )
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return const [];
      final body = object(jsonDecode(resp.body));
      final features = records(body['features']);
      final places = <RoutePlace>[];
      for (final f in features) {
        final geom = object(f['geometry']);
        final coords = geom['coordinates'];
        if (coords is! List || coords.length < 2) continue;
        final lng = (coords[0] as num?)?.toDouble();
        final lat = (coords[1] as num?)?.toDouble();
        if (lat == null || lng == null) continue;
        final props = object(f['properties']);
        final countryCode = '${props['countrycode'] ?? ''}'.toUpperCase();
        if (countryCode.isNotEmpty && countryCode != 'PK') continue;
        final name = '${props['name'] ?? ''}'.trim();
        final street = '${props['street'] ?? ''}'.trim();
        final district = '${props['district'] ?? props['locality'] ?? ''}'.trim();
        final city = '${props['city'] ?? props['state'] ?? ''}'.trim();
        final title = name.isNotEmpty
            ? name
            : (street.isNotEmpty ? street : district);
        if (title.isEmpty) continue;
        final subParts = [
          if (street.isNotEmpty && street != title) street,
          if (district.isNotEmpty && district != title) district,
          if (city.isNotEmpty && city != title) city,
        ];
        final subtitle = subParts.isEmpty ? 'Lahore, Pakistan' : subParts.join(', ');
        if (places.any((p) => p.label.toLowerCase() == title.toLowerCase())) {
          continue;
        }
        places.add(
          RoutePlace(
            label: title,
            subtitle: subtitle,
            point: GeoPoint(lat, lng),
          ),
        );
        if (places.length >= 6) break;
      }
      return places;
    } catch (_) {
      return const [];
    }
  }

  Future<String?> reverseGeocode(GeoPoint point) async {
    final client = createClient();
    try {
      if (!kIsWeb && _apiKey.isNotEmpty) {
        try {
          final google = await _reverseGoogle(client, point);
          if (google != null && google.isNotEmpty) return google;
        } catch (_) {
          // Continue to Nominatim fallback (#52).
        }
      }
      try {
        return await _reverseNominatim(client, point);
      } catch (_) {
        return null;
      }
    } finally {
      client.close();
    }
  }

  Future<List<RoutePlace>> _searchGoogle(
    http.Client client,
    String query,
  ) async {
    final uri = MapSettings.googleGeocodingUri(query, apiKey: _apiKey);
    final resp = await client.get(uri).timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return const [];
    final body = object(jsonDecode(resp.body));
    if ('${body['status']}' != 'OK') return const [];
    final places = <RoutePlace>[];
    for (final item in records(body['results']).take(5)) {
      final loc = object(object(item['geometry'])['location']);
      final point = GeoPoint.tryFromJson({'latitude': loc['lat'], 'longitude': loc['lng']});
      if (point == null) continue;
      final formatted = '${item['formatted_address'] ?? ''}'.trim();
      if (formatted.isEmpty) continue;
      final parts = formatted.split(',').map((s) => s.trim()).toList();
      final title = parts.first;
      final subtitle = parts.length > 1 ? parts.skip(1).take(2).join(', ') : '';
      places.add(RoutePlace(label: title, subtitle: subtitle, point: point));
    }
    return places;
  }

  Future<String?> _reverseGoogle(http.Client client, GeoPoint point) async {
    final uri = MapSettings.googleReverseGeocodingUri(point, apiKey: _apiKey);
    final resp = await client.get(uri).timeout(const Duration(seconds: 5));
    if (resp.statusCode != 200) return null;
    final body = object(jsonDecode(resp.body));
    if ('${body['status']}' != 'OK') return null;
    final list = records(body['results']);
    if (list.isEmpty) return null;
    final formatted = '${list.first['formatted_address'] ?? ''}'.trim();
    if (formatted.isEmpty) return null;
    return formatted.split(',').take(2).map((s) => s.trim()).join(', ');
  }

  Future<List<RoutePlace>> _searchNominatim(
    http.Client client,
    String query,
  ) async {
    final uri = MapSettings.nominatimSearchUri(query);
    final resp = await client
        .get(
          uri,
          headers: kIsWeb ? null : {'User-Agent': MapSettings.userAgent},
        )
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return const [];
    final raw = jsonDecode(resp.body);
    if (raw is! List) return const [];
    final places = <RoutePlace>[];
    for (final entry in raw.take(5)) {
      final row = object(entry);
      final point = GeoPoint.tryFromJson({'latitude': row['lat'], 'longitude': row['lon']});
      if (point == null) continue;
      final display = '${row['display_name'] ?? ''}'.trim();
      if (display.isEmpty) continue;
      final parts = display.split(',').map((s) => s.trim()).toList();
      final name = '${row['name'] ?? ''}'.trim();
      final title = name.isNotEmpty ? name : parts.first;
      final subtitle = parts.length > 1 ? parts.skip(1).take(2).join(', ') : '';
      places.add(RoutePlace(label: title, subtitle: subtitle, point: point));
    }
    return places;
  }

  Future<String?> _reverseNominatim(http.Client client, GeoPoint point) async {
    final uri = MapSettings.nominatimReverseUri(point);
    final resp = await client
        .get(
          uri,
          headers: kIsWeb ? null : {'User-Agent': MapSettings.userAgent},
        )
        .timeout(const Duration(seconds: 5));
    if (resp.statusCode != 200) return null;
    final row = object(jsonDecode(resp.body));
    final display = '${row['display_name'] ?? ''}'.trim();
    if (display.isEmpty) return null;
    return display.split(',').take(2).map((s) => s.trim()).join(', ');
  }
}
