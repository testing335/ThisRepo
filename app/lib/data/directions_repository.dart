import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/directions.dart';
import '../core/domain.dart';
import '../core/location.dart';
import '../core/map_settings.dart';
import 'api.dart';

/// Rechecks the booked destination before contacting the routing service.
final class DirectionsRepository {
  final PncApi api;
  final http.Client Function() createClient;
  final RouteRequestGate requestGate;
  static final _sharedGate = RouteRequestGate();

  DirectionsRepository(this.api, {
    http.Client Function()? createClient,
    RouteRequestGate? requestGate,
  }) : createClient = createClient ?? http.Client.new,
       requestGate = requestGate ?? _sharedGate;

  Future<RouteGuide> calculate(String bookingId, GeoPoint origin) async {
    requestGate.begin();
    try {
      final destination = BookingDestination.fromJson(object(
        await api.read('directions_context', {'id': bookingId}),
      ));
      final uri = MapSettings.routingUri(
        '${origin.routeCoordinate};${destination.point.routeCoordinate}',
      );
      final client = createClient();
      requestGate.sent();
      try {
        Future<RouteGuide> fetch() async {
        final request = http.Request('GET', uri)..followRedirects = false;
        if (!kIsWeb) request.headers['User-Agent'] = MapSettings.userAgent;
        final response = await client.send(request).timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          throw const FormatException('Directions are temporarily unavailable. Your booked address is still here.');
        }
        final bytes = <int>[];
        await for (final chunk in response.stream.timeout(const Duration(seconds: 20))) {
          bytes.addAll(chunk);
          if (bytes.length > 2 * 1024 * 1024) {
            throw const FormatException('The route response is too large. Try a nearer starting point.');
          }
        }
        return RouteGuide.fromOsrm(
          object(jsonDecode(utf8.decode(bytes))),
          destination: destination,
          origin: origin,
        );
        }
        return await fetch().timeout(const Duration(seconds: 20));
      } on TimeoutException {
        throw const FormatException('Directions took too long. Your booked address is still here; try again.');
      } finally {
        client.close();
      }
    } finally {
      requestGate.finish();
    }
  }

  /// Calculates a public driving route preview between an origin and
  /// destination for the pre-booking route map without sending auth headers.
  /// Tries Google Directions API first when a Google Maps key is configured,
  /// falling back smoothly to OSRM if Directions API is not enabled on the key.
  Future<RouteGuide> previewRoute(
    GeoPoint origin,
    GeoPoint destination, {
    String destinationLabel = 'Destination',
  }) async {
    requestGate.begin();
    try {
      final bookingDest = BookingDestination(
        point: destination,
        address: destinationLabel,
        accessInstructions: '',
      );
      final client = createClient();
      requestGate.sent();
      try {
        if (!kIsWeb && MapSettings.hasGoogleMapsKey) {
          try {
            final gUri = MapSettings.googleDirectionsUri(origin, destination);
            final gResp =
                await client.get(gUri).timeout(const Duration(seconds: 10));
            if (gResp.statusCode == 200) {
              return RouteGuide.fromGoogleDirections(
                object(jsonDecode(gResp.body)),
                destination: bookingDest,
                origin: origin,
              );
            }
          } catch (_) {
            // Fall through to OSRM road routing if Google Directions API is
            // disabled or restricted on this key.
          }
        }

        final uri = MapSettings.routingUri(
          '${origin.routeCoordinate};${destination.routeCoordinate}',
        );
        Future<RouteGuide> fetch() async {
          final request = http.Request('GET', uri)..followRedirects = false;
          if (!kIsWeb) request.headers['User-Agent'] = MapSettings.userAgent;
          final response =
              await client.send(request).timeout(const Duration(seconds: 15));
          if (response.statusCode != 200) {
            throw const FormatException('Road preview is temporarily unavailable.');
          }
          final bytes = <int>[];
          await for (final chunk
              in response.stream.timeout(const Duration(seconds: 15))) {
            bytes.addAll(chunk);
            if (bytes.length > 2 * 1024 * 1024) {
              throw const FormatException('The route response is too large.');
            }
          }
          return RouteGuide.fromOsrm(
            object(jsonDecode(utf8.decode(bytes))),
            destination: bookingDest,
            origin: origin,
          );
        }

        return await fetch().timeout(const Duration(seconds: 15));
      } on TimeoutException {
        throw const FormatException('Route preview timed out.');
      } finally {
        client.close();
      }
    } finally {
      requestGate.finish();
    }
  }
}

/// One foreground route at a time and at most one request per second.
final class RouteRequestGate {
  final DateTime Function() now;
  DateTime? _lastRequest;
  bool _busy = false;
  RouteRequestGate({DateTime Function()? now}) : now = now ?? DateTime.now;

  void begin() {
    if (_busy || (_lastRequest != null &&
        now().difference(_lastRequest!) < const Duration(seconds: 1))) {
      throw const FormatException('Wait a moment before calculating another route.');
    }
    _busy = true;
  }

  void sent() => _lastRequest = now();
  void finish() => _busy = false;
}
