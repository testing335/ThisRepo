import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:park_n_charge/core/directions.dart';
import 'package:park_n_charge/core/location.dart';
import 'package:park_n_charge/data/places_service.dart';

void main() {
  test('decodeGooglePolyline decodes standard encoded coordinates', () {
    // Classic Google encoded polyline example: (38.5,-120.2), (40.7,-120.95), (43.252,-126.453)
    final points = decodeGooglePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(points.length, 3);
    expect(points[0].latitude, closeTo(38.5, 0.001));
    expect(points[0].longitude, closeTo(-120.2, 0.001));
    expect(points[2].latitude, closeTo(43.252, 0.001));
    expect(points[2].longitude, closeTo(-126.453, 0.001));
  });

  test('RouteGuide.fromGoogleDirections parses polyline, distance, duration and steps', () {
    final guide = RouteGuide.fromGoogleDirections(
      {
        'status': 'OK',
        'routes': [
          {
            'overview_polyline': {'points': '_p~iF~ps|U_ulLnnqC'},
            'legs': [
              {
                'distance': {'value': 3400},
                'duration': {'value': 540},
                'steps': [
                  {
                    'html_instructions': 'Head <b>north</b> on Main Blvd',
                    'distance': {'value': 1200},
                  },
                ],
              },
            ],
          },
        ],
      },
      destination: BookingDestination(
        point: GeoPoint(31.5112, 74.3519),
        address: 'Gulberg III',
        accessInstructions: '',
      ),
      origin: GeoPoint(31.4839, 74.3258),
    );
    expect(guide.points.length, 2);
    expect(guide.distanceLabel, '3.4 km');
    expect(guide.durationLabel, '9 min');
    expect(guide.steps.single.instruction, 'Head north on Main Blvd');
  });

  test('PlacesService uses Google Geocoding first and falls back to Nominatim', () async {
    var calls = 0;
    final service = PlacesService(
      apiKeyOverride: 'TEST_KEY',
      createClient: () => MockClient((req) async {
        calls++;
        if (req.url.host == 'maps.googleapis.com') {
          return http.Response(
            jsonEncode({'status': 'REQUEST_DENIED'}),
            200,
          );
        }
        if (req.url.host == 'photon.komoot.io') {
          return http.Response(jsonEncode({'features': <Object>[]}), 200);
        }
        return http.Response(
          jsonEncode([
            {
              'name': 'Packages Mall',
              'display_name': 'Packages Mall, Walton Road, Lahore, Pakistan',
              'lat': '31.4715',
              'lon': '74.3550',
            },
          ]),
          200,
        );
      }),
    );

    final results = await service.search('Packages Mall');
    expect(calls, 3);
    expect(results.length, 1);
    expect(results.first.label, 'Packages Mall');
    expect(results.first.point.latitude, closeTo(31.4715, 0.001));
  });
}
