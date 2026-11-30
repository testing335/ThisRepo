import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/location.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../data/directions_repository.dart';
import '../data/location_service.dart';
import '../data/places_service.dart';
import '../shared/consumer.dart';
import '../shared/map_view.dart';
import '../shared/widgets.dart';
import 'account.dart';
import 'bookings.dart';
import 'location_picker.dart';

/// Curated Lahore hubs and neighborhoods so route search works smoothly even
/// when offline or before server search completes.
final List<RoutePlace> lahorePlaces = <RoutePlace>[
  RoutePlace(
    label: 'LGU · DHA Phase 6',
    subtitle: 'University Road, Sector C, DHA Phase 6, Lahore',
    point: GeoPoint(31.4677, 74.4426),
  ),
  RoutePlace(
    label: 'Gulberg III',
    subtitle: 'Main Boulevard, Lahore',
    point: GeoPoint(31.5100, 74.3450),
  ),
  RoutePlace(
    label: 'DHA Phase 5',
    subtitle: 'Penta Square · Defence Housing Authority, Lahore',
    point: GeoPoint(31.4675, 74.4090),
  ),
  RoutePlace(
    label: 'Emporium Mall',
    subtitle: 'Abdul Haque Road, Johar Town, Lahore',
    point: GeoPoint(31.4671, 74.2662),
  ),
  RoutePlace(
    label: 'Packages Mall',
    subtitle: 'Walton Road, Lahore',
    point: GeoPoint(31.4714, 74.3547),
  ),
  RoutePlace(
    label: 'Liberty Market',
    subtitle: 'Gulberg III, Lahore',
    point: GeoPoint(31.5112, 74.3424),
  ),
  RoutePlace(
    label: 'MM Alam Road',
    subtitle: 'Gulberg III, Lahore',
    point: GeoPoint(31.5125, 74.3518),
  ),
  RoutePlace(
    label: 'LUMS',
    subtitle: 'Opposite Sector U, DHA Phase 3, Lahore',
    point: GeoPoint(31.4706, 74.4097),
  ),
  RoutePlace(
    label: 'Johar Town',
    subtitle: 'Block G & H, Lahore',
    point: GeoPoint(31.4697, 74.2728),
  ),
  RoutePlace(
    label: 'Model Town',
    subtitle: 'Central Park, Lahore',
    point: GeoPoint(31.4839, 74.3257),
  ),
  RoutePlace(
    label: 'Bahria Town',
    subtitle: 'Canal Bank Road, Lahore',
    point: GeoPoint(31.3676, 74.1806),
  ),
  RoutePlace(
    label: 'Allama Iqbal Airport',
    subtitle: 'Airport Road, Lahore Cantt',
    point: GeoPoint(31.5216, 74.4036),
  ),
  RoutePlace(
    label: 'Fortress Stadium',
    subtitle: 'Lahore Cantt',
    point: GeoPoint(31.5318, 74.3666),
  ),
  RoutePlace(
    label: 'Gaddafi Stadium',
    subtitle: 'Ferozepur Road, Gulberg III, Lahore',
    point: GeoPoint(31.5137, 74.3333),
  ),
  RoutePlace(
    label: 'FAST NUCES',
    subtitle: 'Faisal Town, Lahore',
    point: GeoPoint(31.4815, 74.3030),
  ),
  RoutePlace(
    label: 'UET Lahore',
    subtitle: 'GT Road, Baghbanpura, Lahore',
    point: GeoPoint(31.5799, 74.3563),
  ),
  RoutePlace(
    label: 'Mall Road',
    subtitle: 'Charing Cross, Lahore',
    point: GeoPoint(31.5580, 74.3250),
  ),
  RoutePlace(
    label: 'Lahore Cantt',
    subtitle: 'Sarwar Road, Lahore',
    point: GeoPoint(31.5204, 74.3587),
  ),
  RoutePlace(
    label: 'Wapda Town',
    subtitle: 'Main Boulevard, Lahore',
    point: GeoPoint(31.4337, 74.2654),
  ),
  RoutePlace(
    label: 'Lake City',
    subtitle: 'Raiwind Road, Lahore',
    point: GeoPoint(31.3567, 74.2414),
  ),
];

/// Parses manual coordinate strings such as "31.5100, 74.3450".
GeoPoint? tryParseCoordinateText(String raw) {
  final parts = raw
      .split(RegExp(r'[,;\s]+'))
      .where((p) => p.trim().isNotEmpty)
      .toList();
  if (parts.length != 2) return null;
  try {
    return GeoPoint(parts[0], parts[1]);
  } on FormatException {
    return null;
  }
}

/// Computes the valid snapping duration range (in units of `unitMinutes`) for a
/// listing's billing increment.
({int minUnits, int maxUnits}) bookingUnitBounds(int unitMinutes) {
  final unit = unitMinutes <= 0 ? 60 : unitMinutes;
  final maxBySevenDays = (7 * 24 * 60) ~/ unit;
  final preferredMax = switch (unit) {
    15 => 16,
    30 => 16,
    60 => 12,
    120 => 6,
    1440 => 7,
    _ => math.min(12, math.max(1, maxBySevenDays)),
  };
  return (
    minUnits: 1,
    maxUnits: math.min(preferredMax, math.max(1, maxBySevenDays)),
  );
}

/// Main guided consumer booking flow:
/// 1. Choose a service (auto-advances with slide transition)
/// 2. Set the route (current location via GPS/manual + destination search)
/// 3. Find and book a spot on Google Maps with iOS spring bottom sheet
class GuidedBookingFlow extends StatefulWidget {
  final VoidCallback onOpenMenu;
  final Future<GeoPoint> Function()? gpsLoader;
  final Future<List<GeoPoint>> Function(GeoPoint origin, GeoPoint destination)?
      routePreviewLoader;

  const GuidedBookingFlow({
    super.key,
    required this.onOpenMenu,
    this.gpsLoader,
    this.routePreviewLoader,
  });

  @override
  State<GuidedBookingFlow> createState() => _GuidedBookingFlowState();
}

class _GuidedBookingFlowState extends State<GuidedBookingFlow> {
  bool _forward = true;

  void _goTo(AppController c, BookingStep next, {bool forward = true}) {
    setState(() => _forward = forward);
    c.updateBookingFlow(() => c.bookingFlow.step = next);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final stepWidget = switch (flow.step) {
      BookingStep.service => _ServiceSelectionStep(
        key: const ValueKey('step-service'),
        onOpenMenu: widget.onOpenMenu,
        selectedService: flow.serviceType,
        onSelected: (service) {
          c.updateBookingFlow(() {
            flow.serviceType = service;
            flow.selectedListingId = null;
          });
          _goTo(c, BookingStep.route, forward: true);
        },
      ),
      BookingStep.route => _RouteSetupStep(
        key: const ValueKey('step-route'),
        onOpenMenu: widget.onOpenMenu,
        gpsLoader: widget.gpsLoader,
        onBackToService: () => _goTo(c, BookingStep.service, forward: false),
        onShowRoute: () {
          c.updateBookingFlow(() => flow.selectedListingId = null);
          _goTo(c, BookingStep.map, forward: true);
        },
      ),
      BookingStep.map => _RouteMapStep(
        key: const ValueKey('step-map'),
        onOpenMenu: widget.onOpenMenu,
        routePreviewLoader: widget.routePreviewLoader,
        onEditRoute: () => _goTo(c, BookingStep.route, forward: false),
        onChangeService: () => _goTo(c, BookingStep.service, forward: false),
      ),
    };

    return PopScope(
      canPop: flow.step == BookingStep.service,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (flow.step == BookingStep.map) {
          _goTo(c, BookingStep.route, forward: false);
        } else if (flow.step == BookingStep.route) {
          _goTo(c, BookingStep.service, forward: false);
        }
      },
      child: AnimatedSwitcher(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          fit: StackFit.expand,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        transitionBuilder: (child, animation) {
          if (reduceMotion) return child;
          final isIncoming = child.key == stepWidget.key;
          final sign = (_forward ? 1.0 : -1.0) * (isRtl ? -1.0 : 1.0);
          final begin = isIncoming
              ? Offset(0.18 * sign, 0)
              : Offset(-0.12 * sign, 0);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: begin,
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: stepWidget,
      ),
    );
  }
}

/// Step 2: Choose a service.
/// Shows "What're you looking for?" in large type near the upper center with
/// exactly three primary choices and automatic slide advance on selection.
class _ServiceSelectionStep extends StatelessWidget {
  final VoidCallback onOpenMenu;
  final String? selectedService;
  final ValueChanged<String> onSelected;

  const _ServiceSelectionStep({
    super.key,
    required this.onOpenMenu,
    required this.selectedService,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);

    final choices = [
      (
        id: 'parking',
        title: l10n.serviceParking,
        subtitle: l10n.serviceParkingDetail,
        icon: Icons.directions_car_filled_rounded,
        secondaryIcon: null as IconData?,
      ),
      (
        id: 'charging',
        title: l10n.serviceCharging,
        subtitle: l10n.serviceChargingDetail,
        icon: Icons.bolt_rounded,
        secondaryIcon: null as IconData?,
      ),
      (
        id: 'combined',
        title: l10n.serviceCombined,
        subtitle: l10n.serviceCombinedDetail,
        icon: Icons.directions_car_filled_rounded,
        secondaryIcon: Icons.bolt_rounded,
      ),
    ];

    return Stack(
      children: [
        // Signature layered lime & deep-teal organic wave at bottom (Screen 3)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 118,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _ServiceBottomWavePainter(
                teal: colors.primary,
                lime: accent.lime,
                limeSoft: accent.limeContainer,
              ),
            ),
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              GuidedTopBar(onOpenMenu: onOpenMenu),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 110),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 10),
                            Text(
                              l10n.whatLookingFor,
                              textAlign: TextAlign.start,
                              style: t.textTheme.displaySmall,
                            ),
                            const SizedBox(height: 26),
                            for (var i = 0; i < choices.length; i++) ...[
                              if (i > 0) const SizedBox(height: 14),
                              _ServiceChoiceCard(
                                key: ValueKey(
                                  'service-choice-${choices[i].id}',
                                ),
                                title: choices[i].title,
                                subtitle: choices[i].subtitle,
                                icon: choices[i].icon,
                                secondaryIcon: choices[i].secondaryIcon,
                                highlighted:
                                    selectedService == choices[i].id ||
                                    (selectedService == null && i == 0),
                                colors: colors,
                                accent: accent,
                                onTap: () => onSelected(choices[i].id),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ServiceBottomWavePainter extends CustomPainter {
  final Color teal;
  final Color lime;
  final Color limeSoft;
  const _ServiceBottomWavePainter({
    required this.teal,
    required this.lime,
    required this.limeSoft,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Back soft pastel-lime organic curve sweeping left to center
    final backWave = Path()
      ..moveTo(0, h * 0.42)
      ..cubicTo(w * 0.18, h * 0.12, w * 0.42, h * 0.65, w * 0.68, h * 0.72)
      ..lineTo(w, h * 0.85)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      backWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [limeSoft, lime.withValues(alpha: 0.45)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Front rich deep forest-teal organic wave rising on the right
    final frontWave = Path()
      ..moveTo(w * 0.22, h)
      ..cubicTo(w * 0.46, h * 0.88, w * 0.66, h * 0.12, w, h * 0.24)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      frontWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomRight,
          colors: [teal.withValues(alpha: 0.88), teal],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
  }

  @override
  bool shouldRepaint(covariant _ServiceBottomWavePainter old) =>
      old.teal != teal || old.lime != lime || old.limeSoft != limeSoft;
}

class _ServiceChoiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final IconData? secondaryIcon;
  final bool highlighted;
  final ColorScheme colors;
  final PncAccentTheme accent;
  final VoidCallback onTap;

  const _ServiceChoiceCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.secondaryIcon,
    required this.highlighted,
    required this.colors,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final bg = highlighted ? accent.limeContainer : colors.surface;
    final inkColor = highlighted
        ? colors.onSecondaryContainer
        : colors.onSurface;
    return Semantics(
      button: true,
      selected: highlighted,
      label: title,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: dark
              ? Border.all(
                  color: highlighted
                      ? accent.lime.withValues(alpha: 0.45)
                      : accent.hairline,
                  width: 1,
                )
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.3 : 0.045),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Row(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 22, color: inkColor),
                      if (secondaryIcon != null) ...[
                        const SizedBox(width: 2),
                        Icon(secondaryIcon, size: 20, color: inkColor),
                      ],
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: t.textTheme.titleMedium?.copyWith(
                        color: inkColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: inkColor.withValues(alpha: 0.65),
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

/// Step 3: Set the route.
/// Asks "Where are you headed?" with Current location (GPS or manual) and
/// Destination (search & select), enabling Show route once both are valid.
class _RouteSetupStep extends StatefulWidget {
  final VoidCallback onOpenMenu;
  final VoidCallback onBackToService;
  final VoidCallback onShowRoute;
  final Future<GeoPoint> Function()? gpsLoader;

  const _RouteSetupStep({
    super.key,
    required this.onOpenMenu,
    required this.onBackToService,
    required this.onShowRoute,
    this.gpsLoader,
  });

  @override
  State<_RouteSetupStep> createState() => _RouteSetupStepState();
}

class _RouteSetupStepState extends State<_RouteSetupStep> {
  late final TextEditingController _originController;
  late final TextEditingController _destinationController;
  final FocusNode _originFocus = FocusNode();
  final FocusNode _destinationFocus = FocusNode();

  String _activeField = 'destination';
  bool _locating = false;
  bool _searchingRemote = false;
  String? _locationError;
  List<RoutePlace> _remoteMatches = const [];
  Timer? _debounce;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _originController = TextEditingController();
    _destinationController = TextEditingController();
    _originFocus.addListener(() {
      if (_originFocus.hasFocus && mounted) {
        setState(() => _activeField = 'origin');
      }
    });
    _destinationFocus.addListener(() {
      if (_destinationFocus.hasFocus && mounted) {
        setState(() => _activeField = 'destination');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final flow = AppScope.of(context).bookingFlow;
      _originController.text = flow.origin?.label ?? flow.originDraft;
      _destinationController.text =
          flow.destination?.label ?? flow.destinationDraft;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _originController.dispose();
    _destinationController.dispose();
    _originFocus.dispose();
    _destinationFocus.dispose();
    super.dispose();
  }

  List<RoutePlace> _suggestionsFor(String query) {
    final q = query.trim().toLowerCase();
    final results = <RoutePlace>[];
    final coord = tryParseCoordinateText(query);
    if (coord != null) {
      results.add(
        RoutePlace(
          label:
              '${coord.latitude.toStringAsFixed(4)}, ${coord.longitude.toStringAsFixed(4)}',
          subtitle: 'Custom coordinates',
          point: coord,
        ),
      );
    }
    for (final p in _remoteMatches) {
      if (!results.any((r) => r.label == p.label && r.point == p.point)) {
        results.add(p);
      }
    }
    for (final place in lahorePlaces) {
      if (q.isEmpty ||
          place.label.toLowerCase().contains(q) ||
          place.subtitle.toLowerCase().contains(q)) {
        if (!results.any((r) => r.label == place.label)) {
          results.add(place);
        }
      }
    }
    return results.take(6).toList();
  }

  void _onQueryChanged(AppController c, bool isOrigin, String value) {
    final parsed = tryParseCoordinateText(value);
    c.updateBookingFlow(() {
      if (isOrigin) {
        c.bookingFlow.originDraft = value;
        c.bookingFlow.origin = parsed == null
            ? null
            : RoutePlace(
                label: value.trim(),
                subtitle: 'Manual coordinates',
                point: parsed,
              );
      } else {
        c.bookingFlow.destinationDraft = value;
        c.bookingFlow.destination = parsed == null
            ? null
            : RoutePlace(
                label: value.trim(),
                subtitle: 'Manual coordinates',
                point: parsed,
              );
      }
    });
    setState(() => _activeField = isOrigin ? 'origin' : 'destination');

    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2 || parsed != null) {
      setState(() {
        _remoteMatches = const [];
        _searchingRemote = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () {
      unawaited(_searchRemote(c, trimmed));
    });
  }

  Future<void> _searchRemote(AppController c, String query) async {
    if (!mounted) return;
    setState(() => _searchingRemote = true);
    try {
      final found = <RoutePlace>[];
      // 1. Search real-world addresses/landmarks via Google Geocoding / Nominatim
      final geocoded = await PlacesService().search(query);
      found.addAll(geocoded);
      // 2. Also include matching Park N Charge spaces from Supabase
      try {
        final raw = await c.api.read('search', {
          'area': query,
          'service_type': c.bookingFlow.serviceType ?? 'all',
          'latitude': GeoPoint.lahore.latitude,
          'longitude': GeoPoint.lahore.longitude,
          'radius_km': 50,
          'sort': 'distance',
          'limit': 5,
          'offset': 0,
        });
        for (final row in records(raw)) {
          final pt = GeoPoint.tryFromJson(row);
          if (pt == null) continue;
          final place = RoutePlace(
            label: '${row['title'] ?? row['address'] ?? 'Space'}',
            subtitle: '${row['address'] ?? ''}',
            point: pt,
          );
          if (!found.any((r) => r.label == place.label)) {
            found.add(place);
          }
        }
      } catch (_) {
        // Keep geocoded matches if listing search fails.
      }
      if (!mounted) return;
      setState(() {
        _remoteMatches = found;
        _searchingRemote = false;
      });
    } catch (_) {
      if (mounted) setState(() => _searchingRemote = false);
    }
  }

  void _selectPlace(AppController c, RoutePlace place, {required bool isOrigin}) {
    FocusScope.of(context).unfocus();
    c.updateBookingFlow(() {
      if (isOrigin) {
        c.bookingFlow.origin = place;
        c.bookingFlow.originDraft = place.label;
      } else {
        c.bookingFlow.destination = place;
        c.bookingFlow.destinationDraft = place.label;
      }
    });
    if (isOrigin) {
      _originController.text = place.label;
      setState(() {
        _locationError = null;
        _activeField = 'destination';
      });
    } else {
      _destinationController.text = place.label;
      setState(() {});
    }
  }

  Future<void> _useCurrentGps(AppController c) async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final point = await (widget.gpsLoader?.call() ?? LocationService.current());
      if (!mounted) return;
      final l10n = PncStrings.of(context);
      _selectPlace(
        c,
        RoutePlace(
          label: l10n.pick('Current GPS location', 'موجودہ جی پی ایس مقام'),
          subtitle:
              '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}',
          point: point,
          fromGps: true,
        ),
        isOrigin: true,
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _locationError = friendlyError(error);
          _activeField = 'origin';
        });
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickOnMap(AppController c, {required bool isOrigin}) async {
    final current = isOrigin
        ? (c.bookingFlow.origin?.point ?? GeoPoint.lahore)
        : (c.bookingFlow.destination?.point ?? GeoPoint.lahore);
    final result = await openPage<Json>(
      context,
      LocationPicker(latitude: current.latitude, longitude: current.longitude),
    );
    if (result == null || !mounted) return;
    final point = GeoPoint.fromJson(result);
    final resolvedLabel = '${result['label'] ?? ''}'.trim();
    _selectPlace(
      c,
      RoutePlace(
        label: resolvedLabel.isNotEmpty
            ? resolvedLabel
            : '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}',
        subtitle: resolvedLabel.isNotEmpty
            ? PncStrings.of(context).pick('Picked on map', 'نقشے سے منتخب')
            : '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}',
        point: point,
      ),
      isOrigin: isOrigin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final editingOrigin = _activeField == 'origin';
    final query = editingOrigin
        ? _originController.text
        : _destinationController.text;
    final suggestions = _suggestionsFor(query);

    Widget softPillButton({
      required Key key,
      required IconData icon,
      required String labelText,
      required VoidCallback? onTap,
      bool busy = false,
    }) => Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, size: 15, color: colors.onPrimaryContainer),
              const SizedBox(width: 6),
              Text(
                labelText,
                style: t.textTheme.labelMedium?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SafeArea(
      child: Column(
        children: [
          GuidedTopBar(onOpenMenu: widget.onOpenMenu),
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          key: const ValueKey('route-back-to-service'),
                          onPressed: widget.onBackToService,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 6,
                            ),
                          ),
                          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
                          label: Text(
                            l10n.serviceName(flow.serviceType ?? 'parking'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          l10n.whereHeaded,
                          style: t.textTheme.displaySmall,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          l10n.routeSubtitle,
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Clean, unified Google-Maps-style route search card
                      Container(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: accent.hairline),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Row 1: Current location (Origin)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 6, 8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TextField(
                                      key: const ValueKey('route-origin-field'),
                                      controller: _originController,
                                      focusNode: _originFocus,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (v) =>
                                          _onQueryChanged(c, true, v),
                                      style: t.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w500,
                                      ),
                                      decoration: InputDecoration(
                                        filled: false,
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        hintText: l10n.currentLocationHint,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  if (_originController.text.isNotEmpty)
                                    IconButton(
                                      tooltip: 'Clear origin',
                                      icon: Icon(
                                        Icons.cancel_rounded,
                                        size: 18,
                                        color: colors.onSurfaceVariant,
                                      ),
                                      onPressed: () {
                                        _originController.clear();
                                        _onQueryChanged(c, true, '');
                                      },
                                    ),
                                  IconButton(
                                    key: const ValueKey('route-use-gps'),
                                    tooltip: l10n.useGps,
                                    onPressed: _locating
                                        ? null
                                        : () => _useCurrentGps(c),
                                    icon: _locating
                                        ? const CupertinoActivityIndicator(
                                            radius: 9,
                                          )
                                        : Icon(
                                            Icons.my_location_rounded,
                                            size: 20,
                                            color: colors.primary,
                                          ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 36),
                              child: Divider(
                                height: 1,
                                thickness: 0.8,
                                color: accent.hairline,
                              ),
                            ),
                            // Row 2: Destination with live auto-suggest
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 8, 6, 10),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.location_on_rounded,
                                    size: 18,
                                    color: accent.lime,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      key: const ValueKey(
                                        'route-destination-field',
                                      ),
                                      controller: _destinationController,
                                      focusNode: _destinationFocus,
                                      textInputAction: TextInputAction.search,
                                      onChanged: (v) =>
                                          _onQueryChanged(c, false, v),
                                      style: t.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w500,
                                      ),
                                      decoration: InputDecoration(
                                        filled: false,
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        hintText: l10n.destinationHint,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  if (_destinationController.text.isNotEmpty)
                                    IconButton(
                                      tooltip: 'Clear destination',
                                      icon: Icon(
                                        Icons.cancel_rounded,
                                        size: 18,
                                        color: colors.onSurfaceVariant,
                                      ),
                                      onPressed: () {
                                        _destinationController.clear();
                                        _onQueryChanged(c, false, '');
                                      },
                                    )
                                  else
                                    Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Icon(
                                        Icons.search_rounded,
                                        size: 20,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_locationError != null) ...[
                        const SizedBox(height: 10),
                        Info(_locationError!, warning: true),
                      ],
                      const SizedBox(height: 12),
                      // Immediate live auto-suggest / popular locations header + Pick on map
                      Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Text(
                                (query.trim().isNotEmpty
                                        ? l10n.pick(
                                            'Suggestions',
                                            'تجاویز',
                                          )
                                        : l10n.suggestedPlaces)
                                    .toUpperCase(),
                                style: t.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  letterSpacing: 0.4,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          softPillButton(
                            key: const ValueKey('route-origin-map'),
                            icon: Icons.map_outlined,
                            labelText: l10n.pickOnMap,
                            onTap: () => _pickOnMap(
                              c,
                              isOrigin: editingOrigin,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_searchingRemote)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      if (suggestions.isEmpty && !_searchingRemote)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(PncRadius.row),
                            border: Border.all(color: accent.hairline),
                          ),
                          child: Text(
                            l10n.pick(
                              'No matching places found. Try another area or tap Pick on map.',
                              'کوئی مماثل مقام نہیں ملا۔ دوسرا علاقہ آزمائیں یا نقشے پر چنیں۔',
                            ),
                            style: t.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        Material(
                          color: colors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(PncRadius.row),
                            side: BorderSide(color: accent.hairline),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0; i < suggestions.length; i++) ...[
                                if (i > 0)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      start: 60,
                                    ),
                                    child: Container(
                                      height: 0.5,
                                      color: accent.hairline,
                                    ),
                                  ),
                                IosRow(
                                  key: ValueKey(
                                    'place-${editingOrigin ? 'o' : 'd'}-${suggestions[i].label}',
                                  ),
                                  leading: IosIconTile(
                                    query.trim().isNotEmpty
                                        ? Icons.place_rounded
                                        : Icons.star_rounded,
                                    color: colors.primary,
                                  ),
                                  title: suggestions[i].label,
                                  subtitle: suggestions[i].subtitle,
                                  onTap: () => _selectPlace(
                                    c,
                                    suggestions[i],
                                    isOrigin: editingOrigin,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          l10n.manualEntryReady,
                          style: t.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ConsumerFooter(
            child: FilledButton(
              key: const ValueKey('show-route-button'),
              onPressed: flow.hasValidRoute ? widget.onShowRoute : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(l10n.showRoute),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 4: Find and book a spot on Google Maps with iOS spring bottom sheet.
class _RouteMapStep extends StatefulWidget {
  final VoidCallback onOpenMenu;
  final VoidCallback onEditRoute;
  final VoidCallback onChangeService;
  final Future<List<GeoPoint>> Function(GeoPoint origin, GeoPoint destination)?
      routePreviewLoader;

  const _RouteMapStep({
    super.key,
    required this.onOpenMenu,
    required this.onEditRoute,
    required this.onChangeService,
    this.routePreviewLoader,
  });

  @override
  State<_RouteMapStep> createState() => _RouteMapStepState();
}

class _RouteMapStepState extends State<_RouteMapStep> {
  List<Json> _spots = const [];
  List<GeoPoint> _routePoints = const [];
  bool _loadingSpots = true;
  String? _spotsError;
  int _loadedRevision = -1;
  String? _loadedSignature;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final signature =
        '${flow.serviceType}|${flow.origin?.point}|${flow.destination?.point}|${flow.searchRadiusKm}';
    if (_loadedRevision != c.revision || _loadedSignature != signature) {
      _loadedRevision = c.revision;
      _loadedSignature = signature;
      unawaited(_loadMapData(c));
    }
  }

  Future<void> _loadMapData(AppController c) async {
    final flow = c.bookingFlow;
    final origin = flow.origin?.point ?? GeoPoint.lahore;
    final destination = flow.destination?.point ?? GeoPoint.lahore;
    setState(() {
      _loadingSpots = true;
      _spotsError = null;
      _routePoints = [origin, destination];
    });

    unawaited(
      _loadRoutePolyline(
        c,
        origin,
        destination,
        flow.destination?.label ?? 'Destination',
      ),
    );

    try {
      final rawDest = await c.api.read('search', {
        'service_type': flow.serviceType ?? 'all',
        'latitude': destination.latitude,
        'longitude': destination.longitude,
        'radius_km': flow.searchRadiusKm,
        'sort': 'distance',
        'limit': 20,
        'offset': 0,
      });
      final merged = <String, Json>{};
      for (final row in records(rawDest)) {
        merged['${row['id']}'] = row;
      }
      if (!mounted) return;
      setState(() {
        _spots = merged.values.toList();
        _loadingSpots = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _spotsError = friendlyError(error);
          _loadingSpots = false;
        });
      }
    }
  }

  Future<void> _loadRoutePolyline(
    AppController c,
    GeoPoint origin,
    GeoPoint destination,
    String destinationLabel,
  ) async {
    try {
      final points = widget.routePreviewLoader != null
          ? await widget.routePreviewLoader!(origin, destination)
          : (await DirectionsRepository(c.api).previewRoute(
              origin,
              destination,
              destinationLabel: destinationLabel,
            ))
              .points;
      if (mounted && points.length > 1) {
        setState(() => _routePoints = points);
      }
    } catch (_) {
      // Straight origin -> destination preview remains visible cleanly.
    }
  }

  void _selectSpot(AppController c, Json spot) {
    c.updateBookingFlow(() {
      c.bookingFlow.selectedListingId = '${spot['id']}';
    });
  }

  void _dismissSheet(AppController c) {
    c.updateBookingFlow(() {
      c.bookingFlow.selectedListingId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final origin = flow.origin?.point ?? GeoPoint.lahore;
    final destination = flow.destination?.point ?? GeoPoint.lahore;

    final selectedSpot = _spots
        .where((s) => '${s['id']}' == flow.selectedListingId)
        .firstOrNull;
    final sheetOpen = selectedSpot != null;

    final pins = <MapPin>[
      MapPin(
        id: 'origin',
        point: origin,
        label: '${l10n.currentLocationLabel}: ${flow.origin?.label ?? ''}',
        kind: MapPinKind.origin,
      ),
      MapPin(
        id: 'destination',
        point: destination,
        label: '${l10n.destinationLabel}: ${flow.destination?.label ?? ''}',
        kind: MapPinKind.destination,
      ),
      for (final spot in _spots)
        if (GeoPoint.tryFromJson(spot) case final GeoPoint point)
          MapPin(
            id: '${spot['id']}',
            point: point,
            label: '${spot['title']} · ${listingRate(spot)}',
            badgeText: compactRate(spot),
            serviceType:
                '${spot['service_type'] ?? flow.serviceType ?? 'parking'}',
            selected: '${spot['id']}' == flow.selectedListingId,
            kind: MapPinKind.spot,
            onTap: () => _selectSpot(c, spot),
          ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final sheetMaxHeight = math.min(constraints.maxHeight * 0.62, 510.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            PncMap(
              center: destination,
              height: null,
              rounded: false,
              zoom: 13.5,
              route: _routePoints,
              pins: pins,
              mapPadding: EdgeInsets.only(
                top: 136,
                bottom: sheetOpen ? sheetMaxHeight * 0.45 : 96,
              ),
              label: l10n.spotsNearRoute,
            ),
            // Floating frosted iOS top chrome + borderless route summary pill
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GuidedTopBar(onOpenMenu: widget.onOpenMenu, floating: true),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(PncRadius.row),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 12,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(PncRadius.row),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                            child: Material(
                              color: colors.surface.withValues(alpha: 0.88),
                              child: InkWell(
                                key: const ValueKey('route-summary-pill'),
                                onTap: widget.onEditRoute,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.route_rounded,
                                        size: 17,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          '${flow.origin?.label ?? ''} → ${flow.destination?.label ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: t.textTheme.labelLarge,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ServiceBadge(
                                        flow.serviceType ?? 'parking',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Loading indicator
            if (_loadingSpots)
              Positioned(
                bottom: 28,
                left: 24,
                right: 24,
                child: SafeArea(
                  top: false,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          const CupertinoActivityIndicator(),
                          const SizedBox(width: 14),
                          Expanded(child: Text(l10n.spotsNearRoute)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Error state
            if (!_loadingSpots && _spotsError != null)
              Positioned(
                bottom: 20,
                left: 20,
                right: 20,
                child: SafeArea(
                  top: false,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Info(_spotsError!, warning: true),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: () => _loadMapData(c),
                            child: Text(l10n.retry),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Empty results recovery card
            if (!_loadingSpots && _spotsError == null && _spots.isEmpty)
              Positioned(
                bottom: 20,
                left: 20,
                right: 20,
                child: SafeArea(
                  top: false,
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(PncRadius.sheet),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l10n.noSpotsTitle, style: t.textTheme.titleLarge),
                        const SizedBox(height: 6),
                        Text(
                          l10n.noSpotsBody,
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (flow.searchRadiusKm < 50)
                              FilledButton(
                                key: const ValueKey('widen-search-button'),
                                onPressed: () {
                                  c.updateBookingFlow(
                                    () => flow.searchRadiusKm = 50,
                                  );
                                  unawaited(_loadMapData(c));
                                },
                                child: Text(l10n.widenSearch),
                              ),
                            OutlinedButton(
                              onPressed: widget.onEditRoute,
                              child: Text(l10n.editRoute),
                            ),
                            TextButton(
                              onPressed: widget.onChangeService,
                              child: Text(l10n.changeService),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Nearby Options white rounded drawer when sheet is closed (Screen 5)
            if (!_loadingSpots &&
                _spotsError == null &&
                _spots.isNotEmpty &&
                !sheetOpen)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    border: t.brightness == Brightness.dark
                        ? Border(
                            top: BorderSide(
                              color: PncAccentTheme.of(context).hairline,
                            ),
                          )
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 18,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nearby Options (${_spots.length})',
                            style: t.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          for (final spot in _spots.take(2))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Material(
                                color: PncAccentTheme.of(context).groupedSurface,
                                borderRadius: BorderRadius.circular(14),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  key: ValueKey('spot-chip-${spot['id']}'),
                                  onTap: () => _selectSpot(c, spot),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: colors.primary,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            spot['service_type'] == 'charging'
                                                ? Icons.bolt_rounded
                                                : Icons.directions_car_rounded,
                                            size: 18,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${spot['title']}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: t.textTheme.titleSmall,
                                              ),
                                              Text(
                                                '${listingRate(spot)} · On your route',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: t.textTheme.bodySmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 20,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Apple Maps-style spring bottom sheet keeping the map visible behind it
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedSlide(
                offset: sheetOpen ? Offset.zero : const Offset(0, 1.05),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 340),
                curve: Curves.easeOutBack,
                child: sheetOpen
                    ? ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: sheetMaxHeight),
                        child: _SpotBookingSheet(
                          key: ValueKey('spot-sheet-${selectedSpot['id']}'),
                          spot: selectedSpot,
                          onClose: () => _dismissSheet(c),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Apple Maps-style spot booking sheet:
/// Borderless iOS surface, CupertinoSlider snapping to valid unit increments,
/// iOS vehicle selector sheet, CupertinoSwitch consent, and server quote review.
class _SpotBookingSheet extends StatefulWidget {
  final Json spot;
  final VoidCallback onClose;

  const _SpotBookingSheet({
    super.key,
    required this.spot,
    required this.onClose,
  });

  @override
  State<_SpotBookingSheet> createState() => _SpotBookingSheetState();
}

class _SpotBookingSheetState extends State<_SpotBookingSheet> {
  late DateTime _startUtc;
  static const int _stepMinutes = 30;
  static const int _minSteps = 1; // 30 min
  static const int _maxSteps = 12; // 6 hrs
  int _steps = 2; // Default 1 hr (2 x 30 min)
  String? _vehicleId;
  List<Json> _vehicles = const [];
  bool _loadingVehicles = true;
  Json? _quote;
  bool _quoting = false;
  bool _accepted = false;
  String? _quoteError;
  Timer? _expiryWatcher;

  int get _unitMinutes {
    final value = whole(widget.spot['unit_minutes'] ?? 60);
    return value <= 0 ? 60 : value;
  }

  Duration get _selectedDuration => Duration(minutes: _steps * _stepMinutes);

  DateTime get _endUtc => _startUtc.add(_selectedDuration);

  int get _estimatedMinor {
    final billedUnits = (_selectedDuration.inMinutes / _unitMinutes).ceil();
    return math.max(1, billedUnits) * whole(widget.spot['rate_minor']);
  }

  bool get _quoteExpired {
    if (_quote == null) return false;
    final expires = DateTime.tryParse('${_quote!['expires_at']}');
    return expires == null || !expires.isAfter(DateTime.now().toUtc());
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    final nextQuarter = ((now.minute ~/ 15) + 2) * 15;
    _startUtc = DateTime.utc(now.year, now.month, now.day, now.hour)
        .add(Duration(minutes: nextQuarter));
    _expiryWatcher = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _quote != null) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadingVehicles) {
      unawaited(_loadVehicles());
    }
  }

  @override
  void dispose() {
    _expiryWatcher?.cancel();
    super.dispose();
  }

  Future<void> _loadVehicles() async {
    final c = AppScope.of(context);
    try {
      final rows = records(await c.api.read('vehicles'));
      if (!mounted) return;
      final serviceType = '${widget.spot['service_type'] ?? 'parking'}';
      final preferred = rows.where((v) {
        if (serviceType != 'parking' && v['electric'] != true) return false;
        return true;
      }).firstOrNull;
      setState(() {
        _vehicles = rows;
        _vehicleId = _vehicleId != null && rows.any((v) => v['id'] == _vehicleId)
            ? _vehicleId
            : (preferred?['id'] ?? rows.firstOrNull?['id'])?.toString();
        _loadingVehicles = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingVehicles = false);
    }
  }

  void _invalidateQuote() {
    if (_quote != null || _quoteError != null || _accepted) {
      _quote = null;
      _quoteError = null;
      _accepted = false;
    }
  }

  Future<void> _fetchServerQuote(AppController c) async {
    if (_vehicleId == null || _quoting) return;
    setState(() {
      _quoting = true;
      _quoteError = null;
      _accepted = false;
    });
    try {
      final result = object(
        await c.api.command('quote', {
          'listing_id': widget.spot['id'],
          'vehicle_id': _vehicleId,
          'starts_at': _startUtc.toIso8601String(),
          'ends_at': _endUtc.toIso8601String(),
        }),
      );
      if (mounted) {
        setState(() {
          _quote = result;
          _quoting = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _quote = null;
          _quoteError = friendlyError(error);
          _quoting = false;
        });
      }
    }
  }

  Future<void> _pickVehicleSheet(PncStrings l10n) async {
    if (_vehicles.isEmpty) return;
    final picked = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(l10n.vehicleLabel),
        actions: [
          for (final v in _vehicles)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(context, '${v['id']}'),
              child: Text(
                '${v['label']} · ${label(v['category'])}${v['electric'] == true && v['connector'] != null ? ' · ${v['connector']}' : ''}',
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
      ),
    );
    if (picked != null && mounted && picked != _vehicleId) {
      setState(() {
        _vehicleId = picked;
        _invalidateQuote();
      });
    }
  }

  List<String> _connectorLabels() {
    final chargers = records(widget.spot['resources'])
        .where((r) => r['kind'] == 'charging')
        .toList();
    return [
      for (final ch in chargers)
        '${ch['connector'] ?? 'EV'}${ch['power_kw'] != null ? ' · ${ch['power_kw']} kW' : ''}',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final available = widget.spot['available'] != false;
    final isOwnListing = '${widget.spot['owner_id']}' == c.userId;
    final connectors = _connectorLabels();
    final expired = _quoteExpired;
    final fareDisplay = _quote != null
        ? money(_quote!['amount_minor'])
        : money(_estimatedMinor);
    final selectedVehicle = _vehicles
        .where((v) => '${v['id']}' == _vehicleId)
        .firstOrNull;
    final vehicleText = selectedVehicle == null
        ? 'Select vehicle'
        : '${selectedVehicle['label']} · ${label(selectedVehicle['category'])}${selectedVehicle['electric'] == true && selectedVehicle['connector'] != null ? ' · ${selectedVehicle['connector']}' : ''}';

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(PncRadius.sheet),
        ),
        border: t.brightness == Brightness.dark
            ? Border(top: BorderSide(color: accent.hairline))
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: accent.hairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${widget.spot['title'] ?? 'Parking space'}',
                                style: t.textTheme.titleLarge,
                              ),
                              if ('${widget.spot['address'] ?? ''}'
                                  .isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  '${widget.spot['address']}',
                                  style: t.textTheme.bodySmall,
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('close-spot-sheet'),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          tooltip: l10n.cancel,
                          onPressed: widget.onClose,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Availability dot + Billing rate row (Screen 6)
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: available ? accent.lime : colors.error,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          available ? l10n.availableNow : l10n.unavailableNow,
                          style: t.textTheme.labelMedium?.copyWith(
                            color: available
                                ? (t.brightness == Brightness.dark
                                    ? accent.lime
                                    : PncPalette.limeBadgeInk)
                                : colors.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          listingRate(widget.spot),
                          style: t.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    if (connectors.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        l10n.connectorDetailsLabel,
                        style: t.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final conn in connectors)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: accent.groupedSurface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: accent.hairline),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.electrical_services_rounded,
                                    size: 15,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    conn,
                                    style: t.textTheme.labelMedium,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    // Duration slider in 30-minute intervals (30 min .. 6 hrs)
                    Row(
                      children: [
                        Text(
                          l10n.durationLabel,
                          style: t.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          l10n.durationText(_steps * _stepMinutes),
                          key: const ValueKey('sheet-duration-label'),
                          style: t.textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    CupertinoSlider(
                      key: const ValueKey('duration-slider'),
                      value: _steps.toDouble(),
                      min: _minSteps.toDouble(),
                      max: _maxSteps.toDouble(),
                      divisions: _maxSteps - _minSteps,
                      activeColor: colors.primary,
                      thumbColor: accent.lime,
                      onChanged: (v) => setState(() {
                        _steps = v.round().clamp(_minSteps, _maxSteps);
                        _invalidateQuote();
                      }),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final mins in const [30, 120, 240, 360])
                            Text(
                              l10n.durationText(mins),
                              style: t.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Ends at + Total / Server Quote card (Screen 6)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: accent.groupedSurface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.endTimeLabel,
                                  style: t.textTheme.labelSmall,
                                ),
                                Text(
                                  '${bookingDate(_endUtc.toIso8601String())} · ${bookingClock(_endUtc.toIso8601String())}',
                                  key: const ValueKey('sheet-end-time'),
                                  style: t.textTheme.titleSmall,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _quote != null
                                    ? l10n.serverQuoteBadge
                                    : l10n.totalFareLabel,
                                style: t.textTheme.labelSmall,
                              ),
                              Text(
                                fareDisplay,
                                key: const ValueKey('sheet-total-fare'),
                                style: t.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Vehicle picker row
                    if (_loadingVehicles)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(8),
                          child: CupertinoActivityIndicator(),
                        ),
                      )
                    else if (_vehicles.isEmpty)
                      OutlinedButton.icon(
                        onPressed: () async {
                          await openPage<void>(context, const VehiclesPage());
                          if (mounted) {
                            setState(() => _loadingVehicles = true);
                            await _loadVehicles();
                          }
                        },
                        icon: const Icon(Icons.directions_car_outlined, size: 18),
                        label: Text(l10n.addVehiclePrompt),
                      )
                    else
                      Material(
                        color: accent.groupedSurface,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const ValueKey('sheet-vehicle-picker'),
                          onTap: () => _pickVehicleSheet(l10n),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.directions_car_outlined,
                                  size: 18,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  l10n.vehicleLabel,
                                  style: t.textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    vehicleText,
                                    textAlign: TextAlign.end,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.unfold_more_rounded,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (_quoteError != null) ...[
                      const SizedBox(height: 10),
                      Info(_quoteError!, warning: true),
                    ],
                    if (_quote != null && expired) ...[
                      const SizedBox(height: 10),
                      Info(l10n.quoteExpiredNotice, warning: true),
                    ],
                    if (_quote != null && !expired) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: accent.groupedSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.acceptQuoteTerms,
                                style: t.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            CupertinoSwitch(
                              key: const ValueKey('sheet-accept-quote'),
                              value: _accepted,
                              activeTrackColor: colors.primary,
                              onChanged: (v) => setState(() => _accepted = v),
                            ),
                          ],
                        ),
                      ),
                    ] else if (_quote == null) ...[
                      const SizedBox(height: 6),
                      Text(l10n.estimatedFareNote, style: t.textTheme.bodySmall),
                    ],
                    if (c.restricted) ...[
                      const SizedBox(height: 10),
                      const Info(
                        'Resolve your booking restriction in Profile before requesting a booking.',
                        warning: true,
                      ),
                    ],
                    const SizedBox(height: 14),
                    // Signature bright lime full-pill Book Now / Quote CTA (Screen 6)
                    if (_quote == null || expired)
                      FilledButton(
                        key: const ValueKey('sheet-get-quote'),
                        style: FilledButton.styleFrom(
                          backgroundColor: accent.lime,
                          foregroundColor: accent.onLime,
                        ),
                        onPressed:
                            !available ||
                                    isOwnListing ||
                                    c.restricted ||
                                    _vehicleId == null ||
                                    _quoting
                                ? null
                                : () => _fetchServerQuote(c),
                        child: _quoting
                            ? CupertinoActivityIndicator(color: accent.onLime)
                            : Text(
                                expired
                                    ? l10n.refreshQuoteAction
                                    : l10n.getQuoteAction,
                              ),
                      )
                    else
                      Theme(
                        data: t.copyWith(
                          filledButtonTheme: FilledButtonThemeData(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 52),
                              backgroundColor: accent.lime,
                              foregroundColor: accent.onLime,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                              textStyle: t.textTheme.labelLarge?.copyWith(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        child: TaskButton(
                          key: const ValueKey('sheet-submit-booking'),
                          label: l10n.sendBookingRequest,
                          enabled:
                              _accepted && !expired && !c.restricted && available,
                          task: (requestId) async {
                            if (_quoteExpired) {
                              setState(() {});
                              throw const FormatException(
                                'QUOTE_EXPIRED: Refresh the quote before booking.',
                              );
                            }
                            final navigator = Navigator.of(context);
                            final booking = object(
                              await c.api.command(
                                'request_booking',
                                {'quote_id': _quote!['id']},
                                requestId: requestId,
                              ),
                            );
                            final bookingId = '${booking['id'] ?? ''}';
                            if (bookingId.isNotEmpty) {
                              widget.onClose();
                              await navigator.push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => BookingPage(id: bookingId),
                                ),
                              );
                            }
                            c.changed();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
