import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/location.dart';
import 'package:park_n_charge/data/directions_repository.dart';

import 'screen_test.dart' as fixtures;

class DirectionsApi extends fixtures.ScreenApi {
  bool allowed = true;
  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    requests.add({'action': action, ...data});
    if (!allowed) throw const FormatException('FORBIDDEN: Directions require your confirmed booking.');
    return {'latitude': 31.51, 'longitude': 74.345, 'address': 'Booked address', 'access_instructions': 'Gate 2'};
  }
}

String responseBody() => jsonEncode({
  'code': 'Ok', 'routes': [{
    'distance': 1200.0, 'duration': 120.0,
    'geometry': {'coordinates': [[74.3587, 31.5204], [74.345, 31.51]]},
    'legs': [{'steps': <Json>[]}],
  }],
});

void main() {
  test('Authorisation is checked before any routing request', () async {
    final api = DirectionsApi()..allowed = false;
    addTearDown(api.client.dispose);
    var networkCalls = 0;
    final repository = DirectionsRepository(api, requestGate: RouteRequestGate(), createClient: () => MockClient((request) async {
      networkCalls++;
      return http.Response(responseBody(), 200);
    }));
    await expectLater(repository.calculate('booking', GeoPoint.lahore), throwsFormatException);
    expect(networkCalls, 0);
    expect(api.requests.single['action'], 'directions_context');
  });

  test('Routes use the server-booked destination without sending auth credentials', () async {
    final api = DirectionsApi();
    addTearDown(api.client.dispose);
    final repository = DirectionsRepository(api, requestGate: RouteRequestGate(), createClient: () => MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.url.path, endsWith('74.3587,31.5204;74.345,31.51'));
      expect(request.url.queryParameters['steps'], 'true');
      expect(request.followRedirects, isFalse);
      expect(request.headers.containsKey('authorization'), isFalse);
      expect(request.headers.containsKey('apikey'), isFalse);
      return http.Response(responseBody(), 200);
    }));
    final result = await repository.calculate('booking', GeoPoint.lahore);
    expect(result.destination.address, 'Booked address');
    expect(result.destination.accessInstructions, 'Gate 2');
    expect(result.distanceLabel, '1.2 km');
  });

  test('Routing redirects, errors and oversized bodies fail safely', () async {
    for (final status in [302, 429, 503]) {
      final api = DirectionsApi();
      addTearDown(api.client.dispose);
      final repository = DirectionsRepository(api, requestGate: RouteRequestGate(), createClient: () => MockClient((request) async =>
        http.Response('', status, headers: {'location': 'https://other.invalid'})));
      await expectLater(repository.calculate('booking', GeoPoint.lahore), throwsFormatException);
    }
    final api = DirectionsApi();
    addTearDown(api.client.dispose);
    final repository = DirectionsRepository(api, requestGate: RouteRequestGate(), createClient: () => MockClient((request) async =>
      http.Response(List.filled(2 * 1024 * 1024 + 1, 'x').join(), 200)));
    await expectLater(repository.calculate('booking', GeoPoint.lahore), throwsFormatException);
  });

  test('Routing timeout returns a recoverable error', () async {
    final api = DirectionsApi();
    addTearDown(api.client.dispose);
    final repository = DirectionsRepository(api, requestGate: RouteRequestGate(), createClient: () => MockClient((request) async =>
      throw TimeoutException('network')));
    await expectLater(repository.calculate('booking', GeoPoint.lahore), throwsFormatException);
  });

  test('Shared request gate prevents concurrent and rapid repeated routes', () {
    var now = DateTime.utc(2026, 10, 26);
    final gate = RouteRequestGate(now: () => now);
    gate.begin();
    expect(gate.begin, throwsFormatException);
    gate.sent(); gate.finish();
    expect(gate.begin, throwsFormatException);
    now = now.add(const Duration(seconds: 1));
    gate.begin(); gate.finish();
  });
}
