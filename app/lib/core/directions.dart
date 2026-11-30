import 'domain.dart';
import 'location.dart';

final class BookingDestination {
  final GeoPoint point;
  final String address;
  final String accessInstructions;

  const BookingDestination({
    required this.point,
    required this.address,
    required this.accessInstructions,
  });

  factory BookingDestination.fromJson(Json value) => BookingDestination(
    point: GeoPoint.fromJson(value),
    address: '${value['address'] ?? 'Booked destination'}',
    accessInstructions: '${value['access_instructions'] ?? ''}',
  );
}

final class RouteStep {
  final String instruction;
  final double distanceMeters;
  const RouteStep(this.instruction, this.distanceMeters);
}

final class RouteGuide {
  final BookingDestination destination;
  final GeoPoint origin;
  final List<GeoPoint> points;
  final List<RouteStep> steps;
  final double distanceMeters;
  final int durationSeconds;

  RouteGuide({
    required this.destination,
    required this.origin,
    required List<GeoPoint> points,
    required List<RouteStep> steps,
    required this.distanceMeters,
    required this.durationSeconds,
  }) : points = List.unmodifiable(points), steps = List.unmodifiable(steps);

  String get distanceLabel => '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  String get durationLabel {
    final minutes = (durationSeconds / 60).ceil().clamp(1, 100000);
    return minutes < 60 ? '$minutes min' : '${minutes ~/ 60} h ${minutes % 60} min';
  }

  factory RouteGuide.fromOsrm(Json result, {
    required BookingDestination destination,
    required GeoPoint origin,
  }) {
    if (result['code'] != 'Ok' || records(result['routes']).isEmpty) {
      throw const FormatException('No road route is available for these locations.');
    }
    final route = records(result['routes']).first;
    final coordinates = object(route['geometry'])['coordinates'];
    if (coordinates is! List || coordinates.length < 2 || coordinates.length > 20000) {
      throw const FormatException('No usable route geometry was returned.');
    }
    final points = <GeoPoint>[];
    for (final coordinate in coordinates) {
      if (coordinate is! List || coordinate.length < 2) {
        throw const FormatException('Invalid route geometry.');
      }
      points.add(GeoPoint(coordinate[1], coordinate[0]));
    }
    final steps = <RouteStep>[];
    for (final leg in records(route['legs'])) {
      for (final step in records(leg['steps'])) {
        if (steps.length >= 2000) {
          throw const FormatException('The route has too many instructions.');
        }
        final maneuver = object(step['maneuver']);
        final type = '${maneuver['type'] ?? 'continue'}';
        final modifier = label(maneuver['modifier']);
        final road = '${step['name'] ?? ''}'.trim();
        final action = switch (type) {
          'depart' => 'Start',
          'arrive' => 'Arrive at your booked destination',
          'turn' => modifier.isEmpty ? 'Turn' : 'Turn $modifier',
          'roundabout' || 'rotary' => whole(maneuver['exit']) > 0
              ? 'At the roundabout, take exit ${whole(maneuver['exit'])}'
              : 'Enter the roundabout',
          'merge' => 'Merge${modifier.isEmpty ? '' : ' $modifier'}',
          'fork' => 'Keep${modifier.isEmpty ? ' on the route' : ' $modifier'}',
          _ => modifier.isEmpty ? 'Continue' : 'Continue $modifier',
        };
        final instruction = road.isEmpty || type == 'arrive' ? action : '$action onto $road';
        steps.add(RouteStep(instruction, _nonNegative(step['distance'])));
      }
    }
    return RouteGuide(
      destination: destination,
      origin: origin,
      points: points,
      steps: steps,
      distanceMeters: _nonNegative(route['distance']),
      durationSeconds: _nonNegative(route['duration']).ceil(),
    );
  }

  /// Parses a Google Directions API JSON response into a [RouteGuide].
  factory RouteGuide.fromGoogleDirections(
    Json result, {
    required BookingDestination destination,
    required GeoPoint origin,
  }) {
    if ('${result['status']}' != 'OK' || records(result['routes']).isEmpty) {
      throw const FormatException(
        'No road route is available for these locations.',
      );
    }
    final route = records(result['routes']).first;
    final encoded = '${object(route['overview_polyline'])['points'] ?? ''}';
    final points = decodeGooglePolyline(encoded);
    if (points.length < 2) {
      throw const FormatException('No usable route geometry was returned.');
    }
    var totalDistance = 0.0;
    var totalDuration = 0;
    final steps = <RouteStep>[];
    for (final leg in records(route['legs'])) {
      totalDistance += _nonNegative(object(leg['distance'])['value']);
      totalDuration += _nonNegative(object(leg['duration'])['value']).ceil();
      for (final step in records(leg['steps'])) {
        if (steps.length >= 2000) break;
        final rawHtml = '${step['html_instructions'] ?? ''}'.trim();
        final plain = rawHtml
            .replaceAll(RegExp(r'<[^>]*>'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        steps.add(
          RouteStep(
            plain.isEmpty ? 'Continue on route' : plain,
            _nonNegative(object(step['distance'])['value']),
          ),
        );
      }
    }
    return RouteGuide(
      destination: destination,
      origin: origin,
      points: points,
      steps: steps,
      distanceMeters: totalDistance,
      durationSeconds: totalDuration,
    );
  }

  static double _nonNegative(Object? value) {
    if (value is! num || !value.isFinite || value < 0) {
      throw const FormatException('Invalid route distance or travel time.');
    }
    return value.toDouble();
  }
}

/// Decodes Google's standard Encoded Polyline Algorithm Format into [GeoPoint]s.
List<GeoPoint> decodeGooglePolyline(String encoded) {
  final points = <GeoPoint>[];
  var index = 0;
  var lat = 0;
  var lng = 0;
  while (index < encoded.length && points.length < 20000) {
    var shift = 0;
    var result = 0;
    int byte;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    shift = 0;
    result = 0;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    final pt = GeoPoint.tryFromJson({'latitude': lat / 1e5, 'longitude': lng / 1e5});
    if (pt != null) points.add(pt);
  }
  return points;
}
