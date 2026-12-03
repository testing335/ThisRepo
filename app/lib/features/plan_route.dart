import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/domain.dart';
import '../core/location.dart';
import '../core/map_settings.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../data/location_service.dart';
import '../data/places_service.dart';
import '../shared/consumer.dart';
import '../shared/map_view.dart';
import '../shared/widgets.dart';
import 'explore.dart';
import 'guided_booking.dart';

/// Consumer PDF Page 4 / 11 — Plan a route:
/// Current location → Service → Destination
/// Shows a 3-stop route card, interactive MapLibre blue route passing through
/// the selected charging/parking stop, live detour calculation, corridor hubs
/// list ("CHARGERS ALONG YOUR ROUTE"), and "Select <Hub> & continue" CTA.
class PlanRoutePage extends StatefulWidget {
  final Future<GeoPoint> Function()? gpsLoader;
  final Future<List<GeoPoint>> Function(List<GeoPoint> waypoints)? routeLoader;

  const PlanRoutePage({super.key, this.gpsLoader, this.routeLoader});

  @override
  State<PlanRoutePage> createState() => _PlanRoutePageState();
}

class _PlanRoutePageState extends State<PlanRoutePage> {
  late RoutePlace _origin;
  late RoutePlace _destination;
  bool _initialized = false;
  bool _loadingHubs = false;
  bool _loadingRoute = false;
  List<Json> _corridorHubs = [];
  String? _selectedHubId;
  List<GeoPoint> _routePoints = [];
  double _routeDistanceKm = 0;
  int _routeDurationMin = 0;
  bool _usingFallbackRoute = true;
  String? _routeError;
  String? _hubError;
  int _hubSearchSeq = 0;
  int _routeSeq = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final flow = AppScope.of(context).bookingFlow;
      _origin = flow.origin ??
          lahorePlaces.firstWhere(
            (p) => p.label.contains('Model Town'),
            orElse: () => lahorePlaces.first,
          );
      _destination = flow.destination != null &&
              flow.destination!.point != _origin.point
          ? flow.destination!
          : lahorePlaces.firstWhere(
              (p) => p.label.contains('DHA Phase 5'),
              orElse: () => lahorePlaces[1],
            );
      unawaited(_loadCorridorHubs());
    }
  }

  Json? get _selectedHub {
    if (_corridorHubs.isEmpty) return null;
    if (_selectedHubId != null) {
      for (final h in _corridorHubs) {
        if ('${h['id']}' == _selectedHubId) return h;
      }
    }
    return _corridorHubs.first;
  }

  double _haversineKm(GeoPoint a, GeoPoint b) {
    const r = 6371.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
    final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
    final lat1 = a.latitude * math.pi / 180.0;
    final lat2 = b.latitude * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
  }

  int _detourMinutesFor(Json hub) {
    final pt = GeoPoint.tryFromJson(hub);
    if (pt == null) return 3;
    final directKm = _haversineKm(_origin.point, _destination.point);
    final viaKm =
        _haversineKm(_origin.point, pt) + _haversineKm(pt, _destination.point);
    final extraKm = math.max(0.4, (viaKm - directKm) * 1.25);
    return math.max(2, (extraKm / 0.45).round()).clamp(2, 25);
  }

  Future<void> _loadCorridorHubs() async {
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final seq = ++_hubSearchSeq;
    final midLat = (_origin.point.latitude + _destination.point.latitude) / 2;
    final midLng = (_origin.point.longitude + _destination.point.longitude) / 2;
    final spanKm = _haversineKm(_origin.point, _destination.point);
    final searchRadius = math.max(12.0, spanKm * 0.85 + 6.0).clamp(10.0, 50.0);
    final now = DateTime.now().toUtc();
    final start = (flow.slotStart != null && flow.slotStart!.isAfter(now))
        ? flow.slotStart!.toUtc()
        : DateTime.utc(now.year, now.month, now.day, now.hour + 1);
    final end = start.add(Duration(minutes: flow.durationMinutes));

    setState(() {
      _loadingHubs = true;
      _hubError = null;
    });
    try {
      final raw = await c.api.read('search', {
        'service_type': flow.serviceType ?? 'all',
        'latitude': midLat,
        'longitude': midLng,
        'radius_km': searchRadius,
        'sort': 'distance',
        'starts_at': start.toUtc().toIso8601String(),
        'ends_at': end.toUtc().toIso8601String(),
        if (flow.selectedVehicleId != null) 'vehicle_id': flow.selectedVehicleId,
        if (flow.maxHourlyMinor != null) 'max_hourly_minor': flow.maxHourlyMinor,
        'limit': 20,
        'offset': 0,
      });
      if (!mounted || seq != _hubSearchSeq) return;
      final rows = records(raw)
        ..sort(
          (a, b) => _detourMinutesFor(a).compareTo(_detourMinutesFor(b)),
        );
      setState(() {
        _corridorHubs = rows;
        _hubError = null;
        if (rows.isEmpty) {
          _selectedHubId = null;
        } else if (_selectedHubId == null ||
            !rows.any((r) => '${r['id']}' == _selectedHubId)) {
          _selectedHubId = '${rows.first['id']}';
        }
      });
      await _recalculateBlueRoute();
    } catch (error) {
      if (!mounted || seq != _hubSearchSeq) return;
      setState(() {
        _corridorHubs = [];
        _selectedHubId = null;
        _hubError = friendlyError(error);
      });
      await _recalculateBlueRoute();
    } finally {
      if (mounted && seq == _hubSearchSeq) setState(() => _loadingHubs = false);
    }
  }

  Future<void> _recalculateBlueRoute() async {
    final seq = ++_routeSeq;
    final stop = _selectedHub == null ? null : GeoPoint.tryFromJson(_selectedHub!);
    final waypoints = <GeoPoint>[
      _origin.point,
      if (stop != null) stop,
      _destination.point,
    ];

    // Straight-line / road-factor fallback computed immediately so UI is instant
    double fallbackKm = 0;
    for (var i = 0; i < waypoints.length - 1; i++) {
      fallbackKm += _haversineKm(waypoints[i], waypoints[i + 1]) * 1.28;
    }
    final fallbackMin = math.max(6, (fallbackKm * 2.3).round());

    setState(() {
      _loadingRoute = true;
      _usingFallbackRoute = true;
      _routeError = null;
      _routePoints = _interpolateCurve(waypoints);
      _routeDistanceKm = fallbackKm;
      _routeDurationMin = fallbackMin;
    });

    try {
      if (widget.routeLoader != null) {
        final loaded = await widget.routeLoader!(waypoints);
        if (!mounted || seq != _routeSeq) return;
        if (loaded.length > 1) {
          setState(() {
            _routePoints = loaded;
            _usingFallbackRoute = false;
            _routeError = null;
          });
        }
        return;
      }

      final coordString =
          waypoints.map((p) => '${p.longitude},${p.latitude}').join(';');
      final uri = MapSettings.routingUri(coordString);
      final resp = await http
          .get(uri, headers: {'User-Agent': MapSettings.userAgent})
          .timeout(const Duration(seconds: 6));
      if (!mounted || seq != _routeSeq) return;
      if (resp.statusCode != 200) {
        setState(
          () => _routeError =
              'Road routing unavailable (HTTP ${resp.statusCode}). Showing straight-line estimate.',
        );
        return;
      }
      final body = object(jsonDecode(resp.body));
      final routes = records(body['routes']);
      if (routes.isEmpty) {
        setState(
          () => _routeError =
              'No road itinerary returned. Showing straight-line estimate.',
        );
        return;
      }
      final route = routes.first;
      final coords = object(route['geometry'])['coordinates'];
      final pts = <GeoPoint>[];
      if (coords is List) {
        for (final item in coords) {
          if (item is List && item.length >= 2) {
            final lon = (item[0] as num?)?.toDouble();
            final lat = (item[1] as num?)?.toDouble();
            if (lat != null && lon != null) pts.add(GeoPoint(lat, lon));
          }
        }
      }
      final distMeters = number(route['distance']);
      final durSecs = number(route['duration']);
      if (pts.length > 1 && mounted && seq == _routeSeq) {
        setState(() {
          _routePoints = pts;
          _usingFallbackRoute = false;
          _routeError = null;
          if (distMeters > 0) _routeDistanceKm = distMeters / 1000.0;
          if (durSecs > 0) _routeDurationMin = math.max(1, (durSecs / 60).round());
        });
      }
    } catch (_) {
      if (mounted && seq == _routeSeq) {
        setState(
          () => _routeError =
              'Could not reach road routing service. Showing straight-line fallback estimate.',
        );
      }
    } finally {
      if (mounted && seq == _routeSeq) setState(() => _loadingRoute = false);
    }
  }

  List<GeoPoint> _interpolateCurve(List<GeoPoint> pts) {
    if (pts.length < 2) return pts;
    final out = <GeoPoint>[];
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      out.add(a);
      out.add(
        GeoPoint(
          (a.latitude + b.latitude) / 2,
          (a.longitude + b.longitude) / 2,
        ),
      );
    }
    out.add(pts.last);
    return out;
  }

  Future<void> _pickEndpoint({required bool isOrigin}) async {
    final searchCtrl = TextEditingController(
      text: isOrigin ? _origin.label : _destination.label,
    );
    List<RoutePlace> results = lahorePlaces;
    bool busyGps = false;

    final picked = await showModalBottomSheet<RoutePlace>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModal) {
          final t = Theme.of(context);
          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              16,
              18,
              18 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isOrigin ? 'Choose starting location' : 'Choose destination',
                  style: t.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: searchCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Search Lahore area or road…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        searchCtrl.clear();
                        setModal(() => results = lahorePlaces);
                      },
                    ),
                  ),
                  onChanged: (raw) async {
                    final q = raw.trim().toLowerCase();
                    if (q.isEmpty) {
                      setModal(() => results = lahorePlaces);
                      return;
                    }
                    final local = lahorePlaces
                        .where(
                          (p) =>
                              p.label.toLowerCase().contains(q) ||
                              p.subtitle.toLowerCase().contains(q),
                        )
                        .toList();
                    setModal(() => results = local);
                    if (q.length >= 2) {
                      final remote = await PlacesService().search(q);
                      if (context.mounted) {
                        setModal(() => results = [...local, ...remote].take(6).toList());
                      }
                    }
                  },
                ),
                if (isOrigin) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: busyGps
                        ? null
                        : () async {
                            setModal(() => busyGps = true);
                            try {
                              final pt = widget.gpsLoader != null
                                  ? await widget.gpsLoader!()
                                  : await LocationService.current();
                              final addr =
                                  await PlacesService().reverseGeocode(pt);
                              if (context.mounted) {
                                Navigator.pop(
                                  context,
                                  RoutePlace(
                                    label: addr?.isNotEmpty == true
                                        ? addr!
                                        : 'Current location',
                                    subtitle: 'GPS · Lahore',
                                    point: pt,
                                    fromGps: true,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                AppScope.of(context).tell(friendlyError(e));
                                setModal(() => busyGps = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.gps_fixed_rounded, size: 18),
                    label: Text(
                      busyGps ? 'Locating…' : 'Use current GPS location',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: results.length,
                    itemBuilder: (context, idx) {
                      final place = results[idx];
                      return ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.location_on_outlined,
                          color: PncPalette.parkingBlue,
                        ),
                        title: Text(place.label, style: t.textTheme.titleSmall),
                        subtitle: place.subtitle.isEmpty
                            ? null
                            : Text(place.subtitle, maxLines: 1),
                        onTap: () => Navigator.pop(context, place),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();
    if (picked == null || !mounted) return;
    final c = AppScope.of(context);
    setState(() {
      if (isOrigin) {
        _origin = picked;
      } else {
        _destination = picked;
      }
    });
    c.updateBookingFlow(() {
      c.bookingFlow.origin = _origin;
      c.bookingFlow.destination = _destination;
    });
    await _loadCorridorHubs();
  }

  String _hubSummaryTag(Json hub) {
    final res = records(hub['resources']);
    final charger = res.where((r) => r['kind'] == 'charging').toList();
    final hasParking =
        res.any((r) => r['kind'] == 'parking') || hub['service_type'] != 'charging';
    if (charger.isNotEmpty && hasParking) {
      return '${charger.first['connector'] ?? 'EV'} + P';
    }
    if (charger.isNotEmpty) return '${charger.first['connector'] ?? 'EV'}';
    return 'Parking';
  }

  String _hubDetailLine(Json hub) {
    final res = records(hub['resources']);
    final charger = res.where((r) => r['kind'] == 'charging').toList();
    final parking = res.where((r) => r['kind'] == 'parking').toList();
    final parts = <String>[
      '+${_detourMinutesFor(hub)} min detour',
      if (charger.isNotEmpty)
        '${charger.first['connector'] ?? 'EV'} ${charger.first['power_kw'] ?? 22} kW',
      if (parking.isNotEmpty)
        '${parking.first['label'] ?? 'Covered Parking'}'
      else if (hub['service_type'] != 'charging')
        'Covered Parking',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final blueInk = dark ? PncPalette.parkingBlueLight : PncPalette.parkingBlue;
    final selected = _selectedHub;
    final serviceType = c.bookingFlow.serviceType ?? 'combined';
    final sectionHeading = serviceType == 'parking'
        ? 'PARKING ALONG YOUR ROUTE'
        : 'CHARGERS ALONG YOUR ROUTE';

    final pins = <MapPin>[
      MapPin(
        id: 'route-origin',
        point: _origin.point,
        label: '${_origin.label} (You)',
        kind: MapPinKind.origin,
      ),
      MapPin(
        id: 'route-destination',
        point: _destination.point,
        label: _destination.label,
        kind: MapPinKind.destination,
      ),
      for (final hub in _corridorHubs)
        if (GeoPoint.tryFromJson(hub) case final GeoPoint pt)
          MapPin(
            id: '${hub['id']}',
            point: pt,
            label: '${hub['title']} · ${compactRate(hub)}',
            badgeText: selected != null && '${hub['id']}' == '${selected['id']}'
                ? '${hub['title']} · ${compactRate(hub)}'
                : compactRate(hub),
            serviceType: '${hub['service_type'] ?? 'combined'}',
            selected: selected != null && '${hub['id']}' == '${selected['id']}',
            selectedColor: PncPalette.parkingBlue,
            onTap: () {
              setState(() => _selectedHubId = '${hub['id']}');
              unawaited(_recalculateBlueRoute());
            },
          ),
    ];

    final mapCenter = GeoPoint(
      (_origin.point.latitude + _destination.point.latitude) / 2,
      (_origin.point.longitude + _destination.point.longitude) / 2,
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Header (Consumer PDF Page 4 / 11)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  const PncBackButton(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Plan a route',
                          style: t.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Current location → Service → Destination',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: blueInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                children: [
                  // 3-Stop Route Card (Current -> Stop -> Destination)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Column(
                        children: [
                          // Row 1: Origin
                          InkWell(
                            key: const ValueKey('plan-route-origin'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _pickEndpoint(isOrigin: true),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  _StepDot(
                                    color: PncPalette.parkingBlue,
                                    halo: PncPalette.parkingBlue
                                        .withValues(alpha: 0.2),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _origin.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const PncBadgePill(
                                    'Current',
                                    tone: PncTone.blue,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _StepConnector(color: PncPalette.parkingBlue),
                          // Row 2: Selected Stop
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: PncPalette.emerald,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    selected != null
                                        ? 'Stop: ${selected['title']} (${_hubSummaryTag(selected)})'
                                        : _loadingHubs
                                            ? 'Finding approved hubs on route…'
                                            : 'No approved stop on this route',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.textTheme.titleSmall?.copyWith(
                                      color: blueInk,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (selected != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '+${_detourMinutesFor(selected)} min',
                                    style: t.textTheme.labelMedium?.copyWith(
                                      color: dark
                                          ? PncPalette.emeraldBright
                                          : PncPalette.emeraldDeep,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          _StepConnector(color: accent.hairline),
                          // Row 3: Destination
                          InkWell(
                            key: const ValueKey('plan-route-destination'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _pickEndpoint(isOrigin: false),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  _StepDot(
                                    color: dark
                                        ? Colors.white
                                        : const Color(0xFF0D1713),
                                    halo: colors.onSurfaceVariant
                                        .withValues(alpha: 0.2),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _destination.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Dest.',
                                    style: t.textTheme.labelMedium?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Interactive MapLibre Blue Route Card (Page 4 / 11)
                  PncMap(
                    center: mapCenter,
                    pins: pins,
                    route: _routePoints,
                    routeColor: PncPalette.parkingBlue,
                    borderColor:
                        PncPalette.parkingBlue.withValues(alpha: 0.35),
                    height: 235,
                    zoom: 12.2,
                    mapPadding: const EdgeInsets.only(bottom: 46),
                    showControls: false,
                    bottomOverlay: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A1410).withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text.rich(
                            TextSpan(
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                              ),
                              children: [
                                TextSpan(
                                  text: _usingFallbackRoute
                                      ? 'Straight-line estimate: '
                                      : 'Full blue route: ',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                TextSpan(
                                  text: _loadingRoute && _routeDistanceKm == 0
                                      ? 'Calculating…'
                                      : '$_routeDurationMin min · ~${_routeDistanceKm.toStringAsFixed(1)} km${_usingFallbackRoute ? ' (fallback)' : ''}',
                                  style: const TextStyle(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                          if (selected != null)
                            const Text(
                              'Stop added ✓',
                              style: TextStyle(
                                color: PncPalette.emeraldBright,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_routeError != null) ...[
                    const SizedBox(height: 10),
                    Info(_routeError!, warning: true),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _recalculateBlueRoute,
                        child: const Text('Retry route'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // CHARGERS ALONG YOUR ROUTE header
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        sectionHeading,
                        style: t.textTheme.labelSmall?.copyWith(
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Tap to update route',
                        style: t.textTheme.labelMedium?.copyWith(
                          color: blueInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (_loadingHubs && _corridorHubs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_hubError != null)
                    EmptyState(
                      title: 'Could not load corridor hubs',
                      message: _hubError!,
                      icon: Icons.cloud_off_rounded,
                      action: OutlinedButton(
                        key: const ValueKey('plan-route-retry-hubs'),
                        onPressed: _loadCorridorHubs,
                        child: const Text('Retry search'),
                      ),
                    )
                  else if (_corridorHubs.isEmpty)
                    EmptyState(
                      title: 'No approved hubs along this route',
                      message:
                          'Try choosing another destination in Lahore to discover approved parking and EV hubs along the way.',
                      icon: Icons.alt_route_rounded,
                      action: OutlinedButton(
                        onPressed: () => _pickEndpoint(isOrigin: false),
                        child: const Text('Change destination'),
                      ),
                    )
                  else
                    for (final hub in _corridorHubs) ...[
                      _CorridorHubCard(
                        key: ValueKey('corridor-hub-${hub['id']}'),
                        hub: hub,
                        selected: selected != null &&
                            '${hub['id']}' == '${selected['id']}',
                        detailLine: _hubDetailLine(hub),
                        onTap: () {
                          setState(() => _selectedHubId = '${hub['id']}');
                          unawaited(_recalculateBlueRoute());
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),

            // Sticky Emerald CTA: "Select <Hub> & continue"
            ConsumerFooter(
              child: FilledButton(
                key: const ValueKey('plan-route-continue'),
                onPressed: selected == null
                    ? null
                    : () {
                        final flow = AppScope.of(context).bookingFlow;
                        openPage<void>(
                          context,
                          ListingPage(
                            id: '${selected['id']}',
                            initialVehicleId: flow.selectedVehicleId,
                            initialStart: flow.slotStart,
                            initialDurationMinutes: flow.durationMinutes,
                          ),
                        );
                      },
                child: Text(
                  selected == null
                      ? 'Select a stop to continue'
                      : 'Select ${selected['title']} & continue',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  final Color color;
  final Color halo;
  const _StepDot({required this.color, required this.halo});

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 16,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: halo, shape: BoxShape.circle),
    child: Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}

class _StepConnector extends StatelessWidget {
  final Color color;
  const _StepConnector({required this.color});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 7),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Container(width: 2, height: 14, color: color),
    ),
  );
}

class _CorridorHubCard extends StatelessWidget {
  final Json hub;
  final bool selected;
  final String detailLine;
  final VoidCallback onTap;

  const _CorridorHubCard({
    super.key,
    required this.hub,
    required this.selected,
    required this.detailLine,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final blueInk = dark ? PncPalette.parkingBlueLight : PncPalette.parkingBlue;
    final unitMin = whole(hub['unit_minutes'] ?? 60);
    final unitLabel = unitMin == 60 ? 'per hour' : 'per $unitMin min';

    return Material(
      color: selected
          ? (dark ? PncPalette.parkingSoftDark : const Color(0xFFF2F7FF))
          : t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? PncPalette.parkingBlue : accent.hairline,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${hub['title'] ?? 'Approved Hub'}',
                          style: t.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (selected)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: PncPalette.parkingBlue,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Text(
                              'On route',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detailLine,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall?.copyWith(
                        color: selected
                            ? blueInk
                            : t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    pkrShort(hub['rate_minor']),
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: selected ? blueInk : t.colorScheme.onSurface,
                    ),
                  ),
                  Text(unitLabel, style: t.textTheme.labelSmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
