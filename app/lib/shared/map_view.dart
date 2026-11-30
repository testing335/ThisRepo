import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:url_launcher/url_launcher.dart';

import '../core/l10n.dart';
import '../core/location.dart';
import '../core/map_settings.dart';
import '../core/theme.dart';

/// Allows widget tests or custom surfaces to supply an interactive preview
/// surface or simulate unavailable Google Maps cleanly without native platform
/// channels.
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
  final MapPinKind kind;
  final VoidCallback? onTap;

  const MapPin({
    required this.id,
    required this.point,
    required this.label,
    this.badgeText = '',
    this.serviceType = 'parking',
    this.selected = false,
    this.kind = MapPinKind.spot,
    this.onTap,
  });
}

class PncMap extends StatefulWidget {
  final GeoPoint center;
  final List<MapPin> pins;
  final List<GeoPoint> route;
  final ValueChanged<GeoPoint>? onTap;
  final double? height;
  final double zoom;
  final String label;
  final EdgeInsets mapPadding;
  final bool rounded;
  final bool forceUnavailable;

  const PncMap({
    super.key,
    required this.center,
    this.pins = const [],
    this.route = const [],
    this.onTap,
    this.height = 300,
    this.zoom = 13.5,
    this.label = 'Map of parking and charging spaces',
    this.mapPadding = EdgeInsets.zero,
    this.rounded = true,
    this.forceUnavailable = false,
  });

  @override
  State<PncMap> createState() => _PncMapState();
}

class _PncMapState extends State<PncMap> {
  gmaps.GoogleMapController? _controller;
  final Map<String, gmaps.BitmapDescriptor> _iconCache = {};
  bool _failed = false;
  int _generation = 0;
  double _currentZoom = 13.5;

  @override
  void initState() {
    super.initState();
    _currentZoom = widget.zoom;
  }

  gmaps.LatLng _latLng(GeoPoint p) => gmaps.LatLng(
    p.latitude.clamp(-85.05112878, 85.05112878).toDouble(),
    p.longitude,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_prepareMarkerBitmaps());
  }

  @override
  void didUpdateWidget(PncMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pins != oldWidget.pins) {
      unawaited(_prepareMarkerBitmaps());
    }
    if (_controller != null &&
        (widget.center != oldWidget.center ||
            widget.route != oldWidget.route)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_fitCamera());
      });
    }
  }

  String _iconKey(MapPin pin, Brightness brightness) =>
      '${pin.kind.name}|${pin.serviceType}|${pin.badgeText}|${pin.selected}|${brightness.name}';

  Future<void> _prepareMarkerBitmaps() async {
    if (!mounted) return;
    final scope = MapSurfaceScope.maybeOf(context);
    if (scope?.useInteractivePreview == true ||
        scope?.forceUnavailable == true ||
        widget.forceUnavailable ||
        !MapSettings.hasGoogleMapsKey) {
      return;
    }
    final theme = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    var updated = false;
    for (final pin in widget.pins) {
      final key = _iconKey(pin, theme.brightness);
      if (_iconCache.containsKey(key)) continue;
      final bytes = await _paintPointerMarkerBytes(
        pin: pin,
        colors: theme.colorScheme,
        accent: accent,
      );
      if (!mounted) return;
      _iconCache[key] = gmaps.BitmapDescriptor.bytes(bytes, imagePixelRatio: 2);
      updated = true;
    }
    if (updated && mounted) setState(() {});
  }

  Future<void> _fitCamera() async {
    final controller = _controller;
    if (controller == null) return;
    final reduceMotion =
        mounted && MediaQuery.disableAnimationsOf(context);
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
          final update = gmaps.CameraUpdate.newLatLngZoom(
            _latLng(points.first),
            widget.zoom,
          );
          if (reduceMotion) {
            await controller.moveCamera(update);
          } else {
            await controller.animateCamera(update);
          }
          return;
        }
        final bounds = gmaps.LatLngBounds(
          southwest: gmaps.LatLng(minLat, minLng),
          northeast: gmaps.LatLng(maxLat, maxLng),
        );
        final update = gmaps.CameraUpdate.newLatLngBounds(bounds, 64);
        if (reduceMotion) {
          await controller.moveCamera(update);
        } else {
          await controller.animateCamera(update);
        }
      } else {
        final update = gmaps.CameraUpdate.newLatLngZoom(
          _latLng(widget.center),
          widget.zoom,
        );
        if (reduceMotion) {
          await controller.moveCamera(update);
        } else {
          await controller.animateCamera(update);
        }
      }
    } catch (_) {
      /* Preserve map interaction if bounds animation cannot complete immediately. */
    }
  }

  void _retryMap() {
    setState(() {
      _failed = false;
      _generation++;
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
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
        _failed ||
        (!(scope?.useInteractivePreview ?? false) &&
            !MapSettings.hasGoogleMapsKey);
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
        onTap: widget.onTap,
        padding: widget.mapPadding,
      );
    } else {
      final style = theme.brightness == Brightness.dark
          ? MapSettings.googleMapStyleDark
          : MapSettings.googleMapStyleLight;
      final markers = <gmaps.Marker>{
        for (final pin in widget.pins)
          gmaps.Marker(
            markerId: gmaps.MarkerId(pin.id),
            position: _latLng(pin.point),
            anchor: const Offset(0.5, 1.0),
            zIndexInt: pin.selected ? 10 : (pin.kind == MapPinKind.spot ? 4 : 2),
            icon:
                _iconCache[_iconKey(pin, theme.brightness)] ??
                gmaps.BitmapDescriptor.defaultMarkerWithHue(
                  pin.selected
                      ? gmaps.BitmapDescriptor.hueAzure
                      : gmaps.BitmapDescriptor.hueBlue,
                ),
            infoWindow: gmaps.InfoWindow(title: pin.label),
            onTap: pin.onTap,
          ),
      };
      final routePts = widget.route.map(_latLng).toList();
      final polylines = <gmaps.Polyline>{
        if (routePts.length > 1) ...[
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('pnc-route-glow'),
            points: routePts,
            color: colors.primary.withValues(alpha: 0.28),
            width: 13,
            zIndex: 1,
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
            jointType: gmaps.JointType.round,
          ),
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('pnc-route'),
            points: routePts,
            color: colors.primary,
            width: 5,
            zIndex: 2,
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
            jointType: gmaps.JointType.round,
          ),
        ],
      };

      surface = Stack(
        children: [
          gmaps.GoogleMap(
            key: ValueKey('gmap-$_generation-${theme.brightness.name}'),
            initialCameraPosition: gmaps.CameraPosition(
              target: _latLng(widget.center),
              zoom: widget.zoom,
            ),
            style: style,
            markers: markers,
            polylines: polylines,
            padding: widget.mapPadding,
            gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
              Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
            },
            compassEnabled: false,
            mapToolbarEnabled: false,
            zoomControlsEnabled: false,
            myLocationButtonEnabled: false,
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
            onCameraMove: (pos) => _currentZoom = pos.zoom,
            onMapCreated: (controller) {
              _controller = controller;
              unawaited(_fitCamera());
            },
            onTap: widget.onTap == null
                ? null
                : (pos) => widget.onTap!(GeoPoint(pos.latitude, pos.longitude)),
          ),
          Positioned(
            bottom: math.max(16.0, widget.mapPadding.bottom + 14),
            right: 14,
            child: Column(
              children: [
                _MapControl(
                  label: 'Zoom in',
                  icon: Icons.add_rounded,
                  action: () {
                    final next = (_currentZoom + 1).clamp(3.0, 20.0);
                    _controller?.animateCamera(
                      gmaps.CameraUpdate.zoomTo(next),
                    );
                  },
                ),
                const SizedBox(height: 6),
                _MapControl(
                  label: 'Zoom out',
                  icon: Icons.remove_rounded,
                  action: () {
                    final next = (_currentZoom - 1).clamp(3.0, 20.0);
                    _controller?.animateCamera(
                      gmaps.CameraUpdate.zoomTo(next),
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

    final clipped = Semantics(
      label: widget.label,
      child: widget.rounded
          ? ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: accent.hairline),
                ),
                child: surface,
              ),
            )
          : surface,
    );

    if (widget.height == null) return clipped;
    return SizedBox(height: widget.height, child: clipped);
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
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: accent.hairline),
                ),
                child: Icon(
                  Icons.map_outlined,
                  color: colors.primary,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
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
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n.retryMap),
                  ),
                ],
              ),
              if (spots.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final pin in spots)
                      _PointerMarkerWidget(pin: pin),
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

/// Deterministic interactive Google-styled preview canvas used in widget tests
/// to verify marker selection, route rendering, Google attribution visibility,
/// and tap-to-pick coordinates without native platform views.
class _InteractivePreviewMap extends StatelessWidget {
  final GeoPoint center;
  final List<MapPin> pins;
  final List<GeoPoint> route;
  final ValueChanged<GeoPoint>? onTap;
  final EdgeInsets padding;

  const _InteractivePreviewMap({
    super.key,
    required this.center,
    required this.pins,
    required this.route,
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
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 320.0;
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
        final topInset = math.max(32.0, padding.top);
        final usableH = math.max(100.0, h - topInset - padding.bottom - 52);

        Offset project(GeoPoint p) {
          final nx = ((p.longitude - minLng) / lngSpan).clamp(0.16, 0.84);
          final ny = (1 - (p.latitude - minLat) / latSpan).clamp(0.16, 0.84);
          return Offset(nx * w, topInset + ny * usableH);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onTap == null
              ? null
              : (details) {
                  final dx = (details.localPosition.dx / w - 0.5) * lngSpan;
                  final dy = (0.5 - details.localPosition.dy / h) * latSpan;
                  onTap!(GeoPoint(
                    (center.latitude + dy).clamp(-85.0, 85.0),
                    (center.longitude + dx).clamp(-180.0, 180.0),
                  ));
                },
          child: Container(
            color: dark ? const Color(0xFF0A1111) : const Color(0xFFEFF3EE),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _StyledMapCanvasPainter(
                      dark: dark,
                      routeColor: colors.primary,
                      routeOffsets: route.map(project).toList(),
                    ),
                  ),
                ),
                for (final pin in routeEndpoints)
                  Positioned(
                    left: (project(pin.point).dx - 11).clamp(8.0, w - 32),
                    top: (project(pin.point).dy - 11).clamp(8.0, h - 32),
                    child: Semantics(
                      label: pin.label,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: pin.kind == MapPinKind.origin
                              ? PncPalette.mapBlueDot
                              : PncPalette.lime,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 5,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                for (var i = 0; i < spots.length; i++)
                  Positioned(
                    left: (project(spots[i].point).dx - 54)
                        .clamp(10.0, math.max(10.0, w - 124)),
                    top: (project(spots[i].point).dy - 46)
                        .clamp(topInset, math.max(topInset, topInset + usableH - 16)),
                    child: _PointerMarkerWidget(pin: spots[i]),
                  ),
                Positioned(
                  left: 12,
                  bottom: math.max(10.0, padding.bottom + 8),
                  child: Semantics(
                    label: MapSettings.mapAttribution,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Google · ${MapSettings.mapAttribution}',
                        style: theme.textTheme.labelSmall?.copyWith(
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

  _StyledMapCanvasPainter({
    required this.dark,
    required this.routeColor,
    required this.routeOffsets,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final roadPaint = Paint()
      ..color = dark ? const Color(0xFF282C31) : const Color(0xFFFFFFFF)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final minorRoad = Paint()
      ..color = dark ? const Color(0xFF202328) : const Color(0xFFE1E6EC)
      ..strokeWidth = 2.5;
    final parkPaint = Paint()
      ..color = dark ? const Color(0xFF182920) : const Color(0xFFD7F0E0);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.08, size.height * 0.14, size.width * 0.28, size.height * 0.22),
        const Radius.circular(12),
      ),
      parkPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.65, size.height * 0.54, size.width * 0.26, size.height * 0.2),
        const Radius.circular(12),
      ),
      parkPaint,
    );

    for (var i = 1; i <= 4; i++) {
      final y = size.height * i / 5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 12), minorRoad);
    }
    canvas.drawLine(
      Offset(0, size.height * 0.35),
      Offset(size.width, size.height * 0.62),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.32, 0),
      Offset(size.width * 0.55, size.height),
      roadPaint,
    );

    if (routeOffsets.length > 1) {
      final path = Path()..moveTo(routeOffsets.first.dx, routeOffsets.first.dy);
      for (final o in routeOffsets.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = routeColor.withValues(alpha: 0.24)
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
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StyledMapCanvasPainter old) =>
      old.dark != dark ||
      old.routeColor != routeColor ||
      !listEquals(old.routeOffsets, routeOffsets);
}

/// Compact, rounded marker with downward pointer and distinct selected state.
class _PointerMarkerWidget extends StatelessWidget {
  final MapPin pin;
  const _PointerMarkerWidget({required this.pin});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = PncAccentTheme.of(context);
    final selected = pin.selected;
    final dark = theme.brightness == Brightness.dark;
    final bg = dark ? PncPalette.darkDeepTeal : colors.primary;
    final fg = dark ? PncPalette.darkInk : colors.onPrimary;
    final border = selected ? accent.lime : (dark ? colors.primary : Colors.white);
    final icon = switch (pin.serviceType) {
      'charging' => Icons.bolt_rounded,
      'combined' => Icons.ev_station_rounded,
      _ => Icons.local_parking_rounded,
    };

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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.symmetric(
                    horizontal: selected ? 12 : 10,
                    vertical: selected ? 7 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: border,
                      width: selected ? 2.2 : 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: selected ? 0.24 : 0.16),
                        blurRadius: selected ? 12 : 6,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 15,
                        color: selected ? accent.lime : Colors.white,
                      ),
                      if (pin.badgeText.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Text(
                          pin.badgeText,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                CustomPaint(
                  size: const Size(12, 6),
                  painter: _PointerTrianglePainter(
                    fill: bg,
                    stroke: border,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PointerTrianglePainter extends CustomPainter {
  final Color fill;
  final Color stroke;
  const _PointerTrianglePainter({required this.fill, required this.stroke});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _PointerTrianglePainter old) =>
      old.fill != fill || old.stroke != stroke;
}

/// Paints a compact rounded marker with pointer into PNG bytes for native
/// Google Maps rendering.
Future<Uint8List> _paintPointerMarkerBytes({
  required MapPin pin,
  required ColorScheme colors,
  required PncAccentTheme accent,
}) async {
  const scale = 2.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(scale);

  if (pin.kind != MapPinKind.spot) {
    const size = 34.0;
    final isOrigin = pin.kind == MapPinKind.origin;
    final fill = isOrigin ? PncPalette.mapBlueDot : accent.lime;
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      15,
      Paint()..color = fill.withValues(alpha: 0.24),
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      9.5,
      Paint()..color = fill,
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      9.5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage((size * scale).ceil(), (size * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  final selected = pin.selected;
  final dark = colors.brightness == Brightness.dark;
  final bg = dark ? PncPalette.darkDeepTeal : PncPalette.forestTeal;
  final fg = Colors.white;
  final border = selected ? accent.lime : (dark ? colors.primary : Colors.white);
  final prefix = switch (pin.serviceType) {
    'charging' => 'EV',
    'combined' => 'P+EV',
    _ => 'P',
  };
  final displayText =
      pin.badgeText.isEmpty ? prefix : '$prefix · ${pin.badgeText}';

  final painter = TextPainter(
    text: TextSpan(
      text: displayText,
      style: TextStyle(
        color: fg,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        fontFamily: 'Inter',
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  final pillW = math.max(58.0, painter.width + 24.0);
  const pillH = 32.0;
  const pointerH = 7.0;
  const pad = 4.0;
  final totalW = pillW + pad * 2;
  final totalH = pillH + pointerH + pad * 2;

  final rrect = RRect.fromRectAndRadius(
    Rect.fromLTWH(pad, pad, pillW, pillH),
    const Radius.circular(10),
  );
  canvas.drawRRect(
    rrect.shift(const Offset(0, 2)),
    Paint()
      ..color = Colors.black.withValues(alpha: selected ? 0.24 : 0.14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );
  canvas.drawRRect(rrect, Paint()..color = bg);
  canvas.drawRRect(
    rrect,
    Paint()
      ..color = border
      ..style = PaintingStyle.stroke
      ..strokeWidth = selected ? 2.4 : 1.4,
  );

  final pointer = Path()
    ..moveTo(totalW / 2 - 7, pad + pillH - 1)
    ..lineTo(totalW / 2, pad + pillH + pointerH)
    ..lineTo(totalW / 2 + 7, pad + pillH - 1)
    ..close();
  canvas.drawPath(pointer, Paint()..color = bg);

  painter.paint(
    canvas,
    Offset(
      pad + (pillW - painter.width) / 2,
      pad + (pillH - painter.height) / 2,
    ),
  );

  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (totalW * scale).ceil(),
    (totalH * scale).ceil(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

class _MapControl extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? action;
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
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent.hairline),
      ),
      elevation: 1,
      child: IconButton(
        tooltip: label,
        onPressed: action,
        icon: Icon(icon, color: colors.onSurface),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      ),
    );
  }
}

Future<void> openMapInformation(BuildContext context, String url) async {
  try {
    if (await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    )) {
      return;
    }
  } catch (_) {
    // Preserve the attribution URL even if there is no external browser.
  }
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Map information'),
        content: SelectableText(url),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
