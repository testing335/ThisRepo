import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/directions.dart';
import 'package:park_n_charge/core/location.dart';

void main() {
  test('Coordinates reject missing, non-finite and out-of-range input', () {
    for (final value in [null, 'NaN', 'Infinity', '-Infinity', '', 'north']) {
      expect(() => GeoPoint(value, 74), throwsFormatException);
      expect(() => GeoPoint(31, value), throwsFormatException);
    }
    expect(() => GeoPoint(91, 74), throwsFormatException);
    expect(() => GeoPoint(31, -181), throwsFormatException);
    expect(GeoPoint('31.5204', '74.3587'), GeoPoint.lahore);
    expect(GeoPoint.lahore.routeCoordinate, '74.3587,31.5204');
  });

  test('Polyline decodes real coordinates and rejects malformed geometry', () {
    final route = decodeRoutePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(route, [GeoPoint(38.5, -120.2), GeoPoint(40.7, -120.95), GeoPoint(43.252, -126.453)]);
    for (final value in ['', '_', '\u0000', '????~', '~~~~~~~~~~~~']) {
      expect(() => decodeRoutePolyline(value), throwsFormatException);
    }
  });

  test('Route guide preserves road distance, rounds travel time up and gives roundabout exits', () {
    final destination = BookingDestination(
      point: GeoPoint(31.51, 74.345), address: 'Booked address', accessInstructions: 'Use the gate',
    );
    final guide = RouteGuide.fromOsrm({
      'code': 'Ok', 'routes': [{
        'distance': 1550.5, 'duration': 61.1,
        'geometry': {'coordinates': [[74.35, 31.52], [74.345, 31.51]]},
        'legs': [{'steps': [
          {'distance': 100.0, 'name': 'Main Boulevard', 'maneuver': {'type': 'roundabout', 'exit': 2}},
          {'distance': 0.0, 'name': '', 'maneuver': {'type': 'arrive'}},
        ]}],
      }],
    }, destination: destination, origin: GeoPoint.lahore);
    expect(guide.distanceLabel, '1.6 km');
    expect(guide.durationLabel, '2 min');
    expect(guide.points.last, destination.point);
    expect(guide.steps.first.instruction, contains('exit 2'));
    expect(guide.steps.last.instruction, 'Arrive at your booked destination');
    expect(() => guide.points.add(GeoPoint.lahore), throwsUnsupportedError);
  });

  test('No route, invalid geometry and invalid metrics cannot become a route', () {
    final destination = BookingDestination(point: GeoPoint.lahore, address: 'Lahore', accessInstructions: '');
    for (final result in [
      {'code': 'NoRoute', 'routes': <Map<String, dynamic>>[]},
      {'code': 'Ok', 'routes': [{'geometry': {'coordinates': [[74, 31], [74, 'NaN']]}}]},
      {'code': 'Ok', 'routes': [{'distance': -1, 'duration': 2, 'geometry': {'coordinates': [[74, 31], [74.1, 31.1]]}}]},
    ]) {
      expect(() => RouteGuide.fromOsrm(result, destination: destination, origin: GeoPoint.lahore), throwsFormatException);
    }
  });
}
