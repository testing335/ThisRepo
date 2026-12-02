import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart' as ml;
import 'package:url_launcher/url_launcher.dart';

import '../core/l10n.dart';
import '../core/location.dart';
import '../core/map_settings.dart';
import '../core/theme.dart';

/// Allows widget tests or custom surfaces to supply an interactive preview
/// surface or simulate unavailable MapLibre maps cleanly without native
/// platform views.
class MapSurfaceScope extends InheritedWidget {
  final bool useInteractivePreview;
  final bool forceUnavailable;

  const MapSurfaceScope({
    super.key,
    this.useInteractivePreview = false,
    this.forceUnavailable = false,
    required super.child,
  });

  static MapSurfaceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MapSurfaceScope>();

  @override
  bool updateShouldNotify(MapSurfaceScope oldWidget) =>
      useInteractivePreview != oldWidget.useInteractivePreview ||
      forceUnavailable != oldWidget.forceUnavailable;
}

enum MapPinKind { spot, origin, destination }

final class MapPin {
  final String id;
  final GeoPoint point;
  final String label;
  final String badgeText;
  final String serviceType;
  final bool selected;
  final Color? selectedColor;
  final MapPinKind kind;
  final VoidCallback? onTap;

  const MapPin({
    required this.id,
    required this.point,
    required this.label,
    this.badgeText = '',
    this.serviceType = 'parking',
    this.selected = false,
    this.selectedColor,
    this.kind = MapPinKind.spot,
    this.onTap,
  });
}

/// Interactive MapLibre GL map component using zero-key OpenFreeMap vector
/// tiles (light Positron / dark style) with floating price-pill markers,
/// optional radius ring, route polyline, zoom controls, and test fallback.
class PncMap extends StatefulWidget {
  final GeoPoint center;
  final List<MapPin> pins;
  final List<GeoPoint> route;
  final Color? routeColor;
  final Color? borderColor;
  final Widget? bottomOverlay;
  final ValueChanged<GeoPoint>? onTap;
  final double? height;
  final double zoom;
  final double? radiusKm;
  final String label;
  final EdgeInsets mapPadding;
  final bool rounded;
  final bool forceUnavailable;
  final bool showControls;

  const PncMap({
    super.key,
    required this.center,
    this.pins = const [],
    this.route = const [],
    this.routeColor,
    this.borderColor,
    this.bottomOverlay,
    this.onTap,
    this.height = 240,
    this.zoom = 13.2,
    this.radiusKm,
    this.label = 'Map of parking and charging spaces',
    this.mapPadding = EdgeInsets.zero,
    this.rounded = true,
    this.forceUnavailable = false,
    this.showControls = true,
  });

  @override
  State<PncMap> createState() => _PncMapState();
}

class _PncMapState extends State<PncMap> {
  ml.MapController? _controller;
  bool _mapReady = false;
  bool _failed = false;
  int _generation = 0;
  double _currentZoom = 13.2;

  @override
  void initState() {
    super.initState();
    _currentZoom = widget.zoom;
  }

  ml.Geographic _geo(GeoPoint p) => ml.Geographic(
    lon: p.longitude,
    lat: p.latitude.clamp(-85.05112878, 85.05112878).toDouble(),
  );

  @override
  void didUpdateWidget(PncMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_mapReady &&
        (widget.center != oldWidget.center ||
            widget.route != oldWidget.route ||
            widget.radiusKm != oldWidget.radiusKm)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_fitCamera());
      });
    }
  }

  Future<void> _fitCamera() async {
    final controller = _controller;
    if (!_mapReady || controller == null) return;
    try {
      final points = <GeoPoint>[
        ...widget.route,
        for (final p in widget.pins) p.point,
      ];
      if (points.length > 1) {
        var minLat = points.first.latitude, maxLat = points.first.latitude;
        var minLng = points.first.longitude, maxLng = points.first.longitude;
        for (final p in points) {
          minLat = math.min(minLat, p.latitude);
          maxLat = math.max(maxLat, p.latitude);
          minLng = math.min(minLng, p.longitude);
          maxLng = math.max(maxLng, p.longitude);
        }
        if ((maxLat - minLat).abs() < 0.0005 &&
            (maxLng - minLng).abs() < 0.0005) {
          await controller.moveCamera(
            ml.CameraUpdate.position(
              center: _geo(points.first),
              zoom: widget.zoom,
            ),
          );
          _currentZoom = widget.zoom;
          return;
        }
        final pad = EdgeInsets.fromLTRB(
          42 + widget.mapPadding.left,
          42 + widget.mapPadding.top,
          42 + widget.mapPadding.right,
          42 + widget.mapPadding.bottom,
        );
        await controller.animateCamera(
          ml.CameraUpdate.points(
            points.map(_geo).toList(growable: false),
            padding: pad,
            maxZoom: 16.0,
          ),
        );
      } else {
        await controller.animateCamera(
          ml.CameraUpdate.position(
            center: _geo(widget.center),
            zoom: widget.zoom,
          ),
        );
        _currentZoom = widget.zoom;
      }
    } catch (_) {
      /* Preserve map interaction if camera animation cannot complete. */
    }
  }

  List<ml.Geographic> _radiusCirclePoints(GeoPoint center, double radiusKm) {
    const segments = 48;
    const earthRadiusKm = 6371.0;
    final latRad = center.latitude * math.pi / 180.0;
    final lonRad = center.longitude * math.pi / 180.0;
    final angular = radiusKm / earthRadiusKm;
    final pts = <ml.Geographic>[];
    for (var i = 0; i <= segments; i++) {
      final bearing = 2 * math.pi * i / segments;
      final sinLat =
          math.sin(latRad) * math.cos(angular) +
          math.cos(latRad) * math.sin(angular) * math.cos(bearing);
      final nextLat = math.asin(sinLat.clamp(-1.0, 1.0));
      final nextLon =
          lonRad +
          math.atan2(
            math.sin(bearing) * math.sin(angular) * math.cos(latRad),
            math.cos(angular) - math.sin(latRad) * math.sin(nextLat),
          );
      pts.add(
        ml.Geographic(
          lon: nextLon * 180.0 / math.pi,
          lat: nextLat * 180.0 / math.pi,
        ),
      );
    }
    return pts;
  }

  void _retryMap() {
    setState(() {
      _failed = false;
      _mapReady = false;
      _controller = null;
      _generation++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = PncAccentTheme.of(context);
    final l10n = PncStrings.of(context);
    final scope = MapSurfaceScope.maybeOf(context);
    final isUnavailable =
        widget.forceUnavailable ||
        (scope?.forceUnavailable ?? false) ||
        _failed;
    final usePreview =
        !isUnavailable && (scope?.useInteractivePreview ?? false);

    Widget surface;
    if (isUnavailable) {
      surface = _UnavailableMapSurface(
        colors: colors,
        accent: accent,
        l10n: l10n,
        pins: widget.pins,
        onRetry: _retryMap,
        onTapLocation: widget.onTap,
        center: widget.center,
      );
    } else if (usePreview) {
      surface = _InteractivePreviewMap(
        key: ValueKey('preview-$_generation'),
        center: widget.center,
        pins: widget.pins,
        route: widget.route,
        routeColor: widget.routeColor ?? PncPalette.emerald,
        radiusKm: widget.radiusKm,
        onTap: widget.onTap,
        padding: widget.mapPadding,
      );
    } else {
      final dark = theme.brightness == Brightness.dark;
      final activeRouteColor = widget.routeColor ?? PncPalette.emerald;
      final routePts = widget.route.map(_geo).toList(growable: false);
      final layers = <ml.Layer<ml.Feature<ml.Geometry>>>[];

      if (widget.radiusKm != null && widget.radiusKm! > 0) {
        final ring = _radiusCirclePoints(widget.center, widget.radiusKm!);
        layers.add(
          ml.PolygonLayer(
            id: 'pnc-radius-fill',
            polygons: [
              ml.Feature(
                geometry: ml.Polygon.from([ring]),
              ),
            ],
            color: ml.Expression.literal(
              PncPalette.emerald.withValues(alpha: dark ? 0.14 : 0.12),
            ),
            outlineColor: ml.Expression.literal(
              PncPalette.emerald.withValues(alpha: 0.45),
            ),
          ),
        );
        layers.add(
          ml.PolylineLayer(
            id: 'pnc-radius-stroke',
            polylines: [
              ml.Feature(geometry: ml.LineString.from(ring)),
            ],
            color: const ml.Expression.literal(PncPalette.emerald),
            opacity: const ml.Expression.literal(0.55),
            width: const ml.Expression.literal(2.0),
            dashArray: const ml.Expression.literal([4, 4]),
          ),
        );
      }

      if (routePts.length > 1) {
        layers.add(
          ml.PolylineLayer(
            id: 'pnc-route-glow',
            polylines: [
              ml.Feature(geometry: ml.LineString.from(routePts)),
            ],
            color: ml.Expression.literal(
              activeRouteColor.withValues(alpha: 0.28),
            ),
            width: const ml.Expression.literal(12.0),
          ),
        );
        layers.add(
          ml.PolylineLayer(
            id: 'pnc-route-line',
            polylines: [
              ml.Feature(geometry: ml.LineString.from(routePts)),
            ],
            color: ml.Expression.literal(activeRouteColor),
            width: const ml.Expression.literal(5.5),
          ),
        );
        layers.add(
          ml.PolylineLayer(
            id: 'pnc-route-dash',
            polylines: [
              ml.Feature(geometry: ml.LineString.from(routePts)),
            ],
            color: ml.Expression.literal(Colors.white.withValues(alpha: 0.65)),
            width: const ml.Expression.literal(1.6),
            dashArray: const ml.Expression.literal([2.5, 2.5]),
          ),
        );
      }

      final widgetMarkers = <ml.Marker>[
        for (final pin in widget.pins)
          if (pin.kind == MapPinKind.spot)
            ml.Marker(
              point: _geo(pin.point),
              size: const Size(220, 44),
              alignment: Alignment.bottomCenter,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _PointerMarkerWidget(pin: pin),
                ),
              ),
            )
          else
            ml.Marker(
              point: _geo(pin.point),
              size: const Size(34, 34),
              alignment: Alignment.center,
              child: _RouteDotMarker(
                isOrigin: pin.kind == MapPinKind.origin,
                accent: accent,
                colors: colors,
              ),
            ),
      ];

      surface = Stack(
        children: [
          ColoredBox(
            color: dark ? PncPalette.darkCanvas : const Color(0xFFEAF2EE),
            child: ml.MapLibreMap(
              key: ValueKey('maplibre-$_generation-${theme.brightness.name}'),
              options: ml.MapOptions(
                style: ml.MapStyle.url(MapSettings.styleUrlForBrightness(dark)),
                initCamera: ml.CameraUpdate.position(
                  center: _geo(widget.center),
                  zoom: widget.zoom,
                ),
                minZoom: 3,
                maxZoom: 19,
                maxPitch: 0,
              ),
              onMapCreated: (controller) {
                _controller = controller;
              },
              onStyleLoaded: (_) {
                if (!mounted) return;
                _mapReady = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) unawaited(_fitCamera());
                });
              },
              onCameraMoveEnd: (event) {
                _currentZoom = event.camera.zoom;
              },
              onClick: widget.onTap == null
                  ? null
                  : (event) => widget.onTap!(
                      GeoPoint(event.point.lat, event.point.lon),
                    ),
              layers: layers,
              children: [
                if (widgetMarkers.isNotEmpty)
                  ml.WidgetLayer(
                    allowInteraction: true,
                    markers: widgetMarkers,
                  ),
              ],
            ),
          ),
          // Attribution chip (bottom-left)
          Positioned(
            bottom: math.max(8.0, widget.mapPadding.bottom + 8),
            left: 10,
            child: GestureDetector(
              onTap: () => openMapInformation(
                context,
                'https://openfreemap.org/',
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent.hairline),
                ),
                child: Text(
                  MapSettings.mapAttribution,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 9.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          if (widget.showControls)
            Positioned(
              bottom: math.max(10.0, widget.mapPadding.bottom + 10),
              right: 10,
              child: Column(
                children: [
                  _MapControl(
                    label: 'Zoom in',
                    icon: Icons.add_rounded,
                    action: () {
                      final controller = _controller;
                      if (!_mapReady || controller == null) return;
                      final next = (_currentZoom + 1).clamp(3.0, 19.0);
                      _currentZoom = next;
                      unawaited(
                        controller.animateCamera(
                          ml.CameraUpdate.position(zoom: next),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  _MapControl(
                    label: 'Zoom out',
                    icon: Icons.remove_rounded,
                    action: () {
                      final controller = _controller;
                      if (!_mapReady || controller == null) return;
                      final next = (_currentZoom - 1).clamp(3.0, 19.0);
                      _currentZoom = next;
                      unawaited(
                        controller.animateCamera(
                          ml.CameraUpdate.position(zoom: next),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  _MapControl(
                    label: 'Fit route',
                    icon: Icons.my_location_rounded,
                    action: () => unawaited(_fitCamera()),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    final framed = widget.bottomOverlay == null
        ? surface
        : Stack(
            children: [
              Positioned.fill(child: surface),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: widget.bottomOverlay!,
              ),
            ],
          );

    final clipped = Semantics(
      label: widget.label,
      child: widget.rounded
          ? ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: widget.borderColor ?? accent.hairline,
                  ),
                ),
                child: framed,
              ),
            )
          : framed,
    );

    if (widget.height == null) return clipped;
    return SizedBox(height: widget.height, child: clipped);
  }
}

class _RouteDotMarker extends StatelessWidget {
  final bool isOrigin;
  final PncAccentTheme accent;
  final ColorScheme colors;
  const _RouteDotMarker({
    required this.isOrigin,
    required this.accent,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final fill = isOrigin ? PncPalette.mapBlueDot : const Color(0xFF0D1713);
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill.withValues(alpha: 0.22),
        shape: BoxShape.circle,
      ),
      child: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.24),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnavailableMapSurface extends StatelessWidget {
  final ColorScheme colors;
  final PncAccentTheme accent;
  final PncStrings l10n;
  final List<MapPin> pins;
  final VoidCallback onRetry;
  final ValueChanged<GeoPoint>? onTapLocation;
  final GeoPoint center;

  const _UnavailableMapSurface({
    required this.colors,
    required this.accent,
    required this.l10n,
    required this.pins,
    required this.onRetry,
    required this.onTapLocation,
    required this.center,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final spots = pins.where((p) => p.kind == MapPinKind.spot).toList();
    return Container(
      color: accent.groupedSurface,
      padding: const EdgeInsets.all(20),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accent.hairline),
                ),
                child: Icon(
                  Icons.map_outlined,
                  color: colors.primary,
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.mapUnavailableTitle,
                textAlign: TextAlign.center,
                style: t.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                l10n.mapUnavailableBody,
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l10n.retryMap),
              ),
              if (spots.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final pin in spots) _PointerMarkerWidget(pin: pin),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Deterministic MapLibre-styled preview canvas used in widget tests to verify
/// price-pill markers, radius ring, route rendering, attribution visibility,
/// and tap-to-pick coordinates without native platform views.
class _InteractivePreviewMap extends StatelessWidget {
  final GeoPoint center;
  final List<MapPin> pins;
  final List<GeoPoint> route;
  final Color routeColor;
  final double? radiusKm;
  final ValueChanged<GeoPoint>? onTap;
  final EdgeInsets padding;

  const _InteractivePreviewMap({
    super.key,
    required this.center,
    required this.pins,
    required this.route,
    required this.routeColor,
    required this.radiusKm,
    required this.onTap,
    required this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final spots = pins.where((p) => p.kind == MapPinKind.spot).toList();
    final routeEndpoints =
        pins.where((p) => p.kind != MapPinKind.spot).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 360.0;
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 240.0;
        final all = <GeoPoint>[
          center,
          ...route,
          for (final p in pins) p.point,
        ];
        var minLat = all.first.latitude, maxLat = all.first.latitude;
        var minLng = all.first.longitude, maxLng = all.first.longitude;
        for (final p in all) {
          minLat = math.min(minLat, p.latitude);
          maxLat = math.max(maxLat, p.latitude);
          minLng = math.min(minLng, p.longitude);
          maxLng = math.max(maxLng, p.longitude);
        }
        final latSpan = math.max(maxLat - minLat, 0.02);
        final lngSpan = math.max(maxLng - minLng, 0.02);
        final topInset = math.max(24.0, padding.top);
        final usableH = math.max(80.0, h - topInset - padding.bottom - 36);

        Offset project(GeoPoint p) {
          final nx = ((p.longitude - minLng) / lngSpan).clamp(0.14, 0.86);
          final ny = (1 - (p.latitude - minLat) / latSpan).clamp(0.14, 0.86);
          return Offset(nx * w, topInset + ny * usableH);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onTap == null
              ? null
              : (details) {
                  final dx = (details.localPosition.dx / w - 0.5) * lngSpan;
                  final dy = (0.5 - details.localPosition.dy / h) * latSpan;
                  onTap!(
                    GeoPoint(
                      (center.latitude + dy).clamp(-85.0, 85.0),
                      (center.longitude + dx).clamp(-180.0, 180.0),
                    ),
                  );
                },
          child: Container(
            color: dark ? const Color(0xFF0A1410) : const Color(0xFFEAF2EE),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _StyledMapCanvasPainter(
                      dark: dark,
                      routeColor: routeColor,
                      routeOffsets: route.map(project).toList(),
                      showRadiusRing: radiusKm != null && radiusKm! > 0,
                      centerOffset: project(center),
                    ),
                  ),
                ),
                for (final pin in routeEndpoints)
                  Positioned(
                    left: (project(pin.point).dx - 11).clamp(8.0, w - 32),
                    top: (project(pin.point).dy - 11).clamp(8.0, h - 32),
                    child: Semantics(
                      label: pin.label,
                      child: _RouteDotMarker(
                        isOrigin: pin.kind == MapPinKind.origin,
                        accent: PncAccentTheme.of(context),
                        colors: colors,
                      ),
                    ),
                  ),
                for (var i = 0; i < spots.length; i++)
                  Positioned(
                    left: (project(spots[i].point).dx - 62).clamp(
                      8.0,
                      math.max(8.0, w - 136),
                    ),
                    top: (project(spots[i].point).dy - 36).clamp(
                      topInset,
                      math.max(topInset, topInset + usableH - 16),
                    ),
                    child: _PointerMarkerWidget(pin: spots[i]),
                  ),
                Positioned(
                  left: 10,
                  bottom: math.max(8.0, padding.bottom + 8),
                  child: Semantics(
                    label: MapSettings.mapAttribution,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        MapSettings.mapAttribution,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StyledMapCanvasPainter extends CustomPainter {
  final bool dark;
  final Color routeColor;
  final List<Offset> routeOffsets;
  final bool showRadiusRing;
  final Offset centerOffset;

  _StyledMapCanvasPainter({
    required this.dark,
    required this.routeColor,
    required this.routeOffsets,
    required this.showRadiusRing,
    required this.centerOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final roadPaint = Paint()
      ..color = dark ? const Color(0xFF1D2C24) : const Color(0xFFFFFFFF)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    final minorRoad = Paint()
      ..color = dark ? const Color(0xFF16221C) : const Color(0xFFDDE7E1)
      ..strokeWidth = 2.5;
    final parkPaint = Paint()
      ..color = dark ? const Color(0xFF12281D) : const Color(0xFFD3EAD9);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.06,
          size.height * 0.12,
          size.width * 0.28,
          size.height * 0.24,
        ),
        const Radius.circular(14),
      ),
      parkPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.64,
          size.height * 0.56,
          size.width * 0.28,
          size.height * 0.26,
        ),
        const Radius.circular(14),
      ),
      parkPaint,
    );

    for (var i = 1; i <= 4; i++) {
      final y = size.height * i / 5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 10), minorRoad);
    }
    canvas.drawLine(
      Offset(0, size.height * 0.44),
      Offset(size.width, size.height * 0.40),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.46, 0),
      Offset(size.width * 0.50, size.height),
      roadPaint,
    );

    if (showRadiusRing) {
      final r = math.min(size.width, size.height) * 0.28;
      canvas.drawCircle(
        centerOffset,
        r,
        Paint()..color = PncPalette.emerald.withValues(alpha: 0.12),
      );
      canvas.drawCircle(
        centerOffset,
        r,
        Paint()
          ..color = PncPalette.emerald.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    if (routeOffsets.length > 1) {
      final path = Path()..moveTo(routeOffsets.first.dx, routeOffsets.first.dy);
      for (final o in routeOffsets.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = routeColor.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = routeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StyledMapCanvasPainter old) =>
      old.dark != dark ||
      old.routeColor != routeColor ||
      old.showRadiusRing != showRadiusRing ||
      old.centerOffset != centerOffset ||
      !listEquals(old.routeOffsets, routeOffsets);
}

/// Price-pill map marker matching Consumer PDF Page 3:
/// - Selected: Vibrant emerald pill (#1AD766) with dark ink (⚡P Rs 550/hr)
/// - Default: Deep charcoal/obsidian pill (#0D1713) with white text & bright
///   emerald/lime service badge (⚡P Rs 420/hr)
class _PointerMarkerWidget extends StatelessWidget {
  final MapPin pin;
  const _PointerMarkerWidget({required this.pin});

  @override
  Widget build(BuildContext context) {
    final selected = pin.selected;
    final customSelected = selected && pin.selectedColor != null;
    final bg = customSelected
        ? pin.selectedColor!
        : (selected ? PncPalette.emerald : const Color(0xFF0D1713));
    final fg = customSelected
        ? Colors.white
        : (selected ? PncPalette.emeraldOnBright : Colors.white);
    final iconColor = customSelected
        ? PncPalette.chargingLime
        : selected
            ? PncPalette.emeraldOnBright
            : (pin.serviceType == 'parking'
                ? PncPalette.parkingBlueLight
                : PncPalette.chargingLime);

    final prefix = switch (pin.serviceType) {
      'charging' => '⚡',
      'combined' => '⚡P',
      _ => 'P',
    };
    final text = pin.badgeText.isNotEmpty
        ? '$prefix ${pin.badgeText}'
        : prefix;

    return Semantics(
      label: pin.label,
      selected: selected,
      button: pin.onTap != null,
      child: Tooltip(
        message: pin.label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('map-pin-${pin.id}'),
            borderRadius: BorderRadius.circular(20),
            onTap: pin.onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.9)
                      : Colors.white.withValues(alpha: 0.16),
                  width: selected ? 1.8 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: selected ? 0.24 : 0.18),
                    blurRadius: selected ? 10 : 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (pin.serviceType != 'parking')
                    Icon(Icons.bolt_rounded, size: 13, color: iconColor),
                  Text(
                    pin.serviceType == 'combined'
                        ? 'P ${pin.badgeText}'.trim()
                        : pin.serviceType == 'charging'
                            ? pin.badgeText.isNotEmpty
                                ? pin.badgeText
                                : 'EV'
                            : text,
                    style: TextStyle(
                      color: fg,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MapControl extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback action;
  const _MapControl({
    required this.label,
    required this.icon,
    required this.action,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = PncAccentTheme.of(context);
    return Material(
      color: colors.surface.withValues(alpha: 0.94),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: accent.hairline),
      ),
      elevation: 1.5,
      shadowColor: Colors.black.withValues(alpha: 0.14),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: action,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Tooltip(
            message: label,
            child: Icon(icon, size: 18, color: colors.onSurface),
          ),
        ),
      ),
    );
  }
}

Future<void> openMapInformation(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return;
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    /* Ignore launch errors on headless environments. */
  }
}
