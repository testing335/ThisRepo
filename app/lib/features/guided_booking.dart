import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/location.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../data/location_service.dart';
import '../data/places_service.dart';
import '../shared/consumer.dart';
import '../shared/map_view.dart';
import '../shared/widgets.dart';
import 'explore.dart';
import 'messages.dart';
import 'plan_route.dart';

/// Curated Lahore pilot hubs so manual location search works instantly even
/// offline or before geocoding completes.
final List<RoutePlace> lahorePlaces = <RoutePlace>[
  RoutePlace(
    label: 'Gulberg III · Main Boulevard',
    subtitle: 'Main Blvd, Gulberg III, Lahore',
    point: GeoPoint(31.5100, 74.3450),
  ),
  RoutePlace(
    label: 'DHA Phase 5 · Sector K',
    subtitle: 'Penta Square · Defence Housing Authority, Lahore',
    point: GeoPoint(31.4675, 74.4090),
  ),
  RoutePlace(
    label: 'LGU · DHA Phase 6',
    subtitle: 'University Road, Sector C, DHA Phase 6, Lahore',
    point: GeoPoint(31.4677, 74.4426),
  ),
  RoutePlace(
    label: 'Liberty Market · Gulberg',
    subtitle: 'Liberty Roundabout, Gulberg III, Lahore',
    point: GeoPoint(31.5112, 74.3424),
  ),
  RoutePlace(
    label: 'MM Alam Road · Gulberg',
    subtitle: 'MM Alam Rd, Gulberg III, Lahore',
    point: GeoPoint(31.5125, 74.3518),
  ),
  RoutePlace(
    label: 'Emporium Mall · Johar Town',
    subtitle: 'Abdul Haque Road, Johar Town, Lahore',
    point: GeoPoint(31.4671, 74.2662),
  ),
  RoutePlace(
    label: 'Packages Mall · Walton',
    subtitle: 'Walton Road, Lahore',
    point: GeoPoint(31.4714, 74.3547),
  ),
  RoutePlace(
    label: 'LUMS · DHA Phase 3',
    subtitle: 'Opposite Sector U, DHA Phase 3, Lahore',
    point: GeoPoint(31.4706, 74.4097),
  ),
  RoutePlace(
    label: 'Model Town · Central Park',
    subtitle: 'Model Town, Lahore',
    point: GeoPoint(31.4839, 74.3257),
  ),
  RoutePlace(
    label: 'Allama Iqbal Airport',
    subtitle: 'Airport Road, Lahore Cantt',
    point: GeoPoint(31.5216, 74.4036),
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

DateTime _defaultSlotStart() {
  final now = DateTime.now().toUtc();
  return DateTime.utc(now.year, now.month, now.day, now.hour + 1);
}

/// Guided Consumer Flow matching Consumer PDF Pages 2, 3, and 4:
/// - Step 1 (`BookingStep.service`): Service Selection (Page 2)
/// - Step 2 (`BookingStep.route`): Enter your location + MapLibre preview (Page 3)
/// - Step 3 (`BookingStep.map`): Available resources list & filters (Page 4)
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
            flow.destination ??= lahorePlaces.first;
            flow.destinationDraft = flow.destination!.subtitle.isNotEmpty
                ? flow.destination!.subtitle
                : flow.destination!.label;
            flow.slotStart ??= _defaultSlotStart();
          });
          _goTo(c, BookingStep.route, forward: true);
        },
      ),
      BookingStep.route => _LocationDiscoveryStep(
        key: const ValueKey('step-route'),
        onOpenMenu: widget.onOpenMenu,
        gpsLoader: widget.gpsLoader,
        onBack: () => _goTo(c, BookingStep.service, forward: false),
        onShowResources: () {
          c.updateBookingFlow(() => flow.selectedListingId = null);
          _goTo(c, BookingStep.map, forward: true);
        },
      ),
      BookingStep.map => _AvailableResourcesStep(
        key: const ValueKey('step-map'),
        onOpenMenu: widget.onOpenMenu,
        onEditLocation: () => _goTo(c, BookingStep.route, forward: false),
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
            : const Duration(milliseconds: 240),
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
              ? Offset(0.14 * sign, 0)
              : Offset(-0.08 * sign, 0);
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

/// Consumer PDF Page 2 — Service Selection Home:
/// - Top pill: 📍 Lahore (+ Consumer|Provider quick toggle if approved provider)
/// - Right: Notification bell with unread indicator + 3-horizontal-pill menu
/// - Greeting: Hi, <FirstName> / What do you need today?
/// - 3 rich illustrated cards: Parking, Charging, Parking + Charging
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
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final rawName =
        '${c.profile['first_name'] ?? c.profile['display_name'] ?? 'Driver'}'
            .trim();
    final firstName = rawName.split(RegExp(r'\s+')).first;
    final city = '${c.profile['city'] ?? 'Lahore'}';

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 16, 4),
            child: Row(
              children: [
                if (c.provider)
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFF101827) : accent.controlTrack,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: accent.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: PncPalette.emerald,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'Consumer',
                            style: TextStyle(
                              color: PncPalette.emeraldOnBright,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => c.setWorkspace('provider'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Text(
                              'Provider',
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: accent.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: PncPalette.chargingLime,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          city,
                          style: t.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Spacer(),
                Material(
                  color: colors.surface,
                  shape: CircleBorder(
                    side: BorderSide(color: accent.hairline),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () =>
                        openPage<void>(context, const NotificationsPage()),
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            size: 21,
                            color: colors.onSurface,
                          ),
                          Positioned(
                            top: 10,
                            right: 11,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: PncPalette.chargingLime,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PncPillMenuButton(onPressed: onOpenMenu),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
              children: [
                Text(
                  'Hi, $firstName',
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'What do you need today?',
                  style: t.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 27,
                  ),
                ),
                const SizedBox(height: 18),
                _IllustratedServiceCard(
                  key: const ValueKey('service-parking'),
                  serviceType: 'parking',
                  topLeftPill: 'Any vehicle',
                  title: 'Parking',
                  subtitle: 'Reserve a spot for any car',
                  gradient: const [
                    PncPalette.parkingBlueCardTop,
                    PncPalette.parkingBlueCardBottom,
                  ],
                  borderColor: PncPalette.parkingBlueLight.withValues(alpha: 0.35),
                  badge: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: PncPalette.parkingBlueLight,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'P',
                      style: TextStyle(
                        color: Color(0xFF0A1436),
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  arrowBg: PncPalette.parkingBlueLight,
                  arrowFg: const Color(0xFF0A1436),
                  onTap: () => onSelected('parking'),
                ),
                const SizedBox(height: 14),
                _IllustratedServiceCard(
                  key: const ValueKey('service-charging'),
                  serviceType: 'charging',
                  topLeftPill: 'EV drivers',
                  title: 'Charging',
                  subtitle: 'Book a scheduled charger slot',
                  gradient: const [
                    PncPalette.chargingCardTop,
                    PncPalette.chargingCardBottom,
                  ],
                  borderColor: PncPalette.emerald.withValues(alpha: 0.4),
                  badge: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: PncPalette.chargingLime,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.bolt_rounded,
                      color: Color(0xFF071A0E),
                      size: 24,
                    ),
                  ),
                  arrowBg: PncPalette.chargingLime,
                  arrowFg: const Color(0xFF071A0E),
                  onTap: () => onSelected('charging'),
                ),
                const SizedBox(height: 14),
                _IllustratedServiceCard(
                  key: const ValueKey('service-combined'),
                  serviceType: 'combined',
                  topRightPill: 'One booking, both reserved',
                  showTopLeftParkingBadge: true,
                  title: 'Parking + Charging',
                  subtitle: 'Reserve both in one booking',
                  gradient: const [
                    Color(0xFF1C2C66),
                    Color(0xFF0C3427),
                  ],
                  borderColor: PncPalette.parkingBlueLight.withValues(alpha: 0.42),
                  badge: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              color: PncPalette.parkingBlueLight,
                              alignment: Alignment.center,
                              child: const Text(
                                'P',
                                style: TextStyle(
                                  color: Color(0xFF0A1436),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              color: PncPalette.chargingLime,
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.bolt_rounded,
                                color: Color(0xFF071A0E),
                                size: 17,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  arrowBg: Colors.white,
                  arrowFg: const Color(0xFF0A1436),
                  onTap: () => onSelected('combined'),
                ),
                const SizedBox(height: 16),
                Text(
                  'Parking suits any vehicle. Charging matches your saved EV connector (CCS2 / Type 2).',
                  style: t.textTheme.bodySmall?.copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IllustratedServiceCard extends StatelessWidget {
  final String serviceType;
  final String? topLeftPill;
  final String? topRightPill;
  final bool showTopLeftParkingBadge;
  final String title;
  final String subtitle;
  final List<Color> gradient;
  final Color borderColor;
  final Widget badge;
  final Color arrowBg;
  final Color arrowFg;
  final VoidCallback onTap;

  const _IllustratedServiceCard({
    super.key,
    required this.serviceType,
    this.topLeftPill,
    this.topRightPill,
    this.showTopLeftParkingBadge = false,
    required this.title,
    required this.subtitle,
    required this.gradient,
    required this.borderColor,
    required this.badge,
    required this.arrowBg,
    required this.arrowFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: borderColor, width: 1.2),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (topLeftPill != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.34),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          topLeftPill!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (showTopLeftParkingBadge)
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: PncPalette.parkingBlueLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'P',
                          style: TextStyle(
                            color: Color(0xFF0A1436),
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (topRightPill != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.38),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          topRightPill!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: ServiceCardIllustration(serviceType: serviceType),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    badge,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: arrowBg,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: arrowFg,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Consumer PDF Page 3 — Enter your location:
/// - Search input with green border + clear × + live prefix autocomplete
/// - "Use current GPS location" soft emerald card with "Allow"
/// - Filter chips: Time slot, Radius (Within X km), Vehicle/Connector
/// - Live MapLibre vector map with radius ring + floating price-pill markers
/// - Popular Lahore Pilot Areas cards
/// - Sticky emerald CTA: "Show available resources (N)"
class _LocationDiscoveryStep extends StatefulWidget {
  final VoidCallback onOpenMenu;
  final Future<GeoPoint> Function()? gpsLoader;
  final VoidCallback onBack;
  final VoidCallback onShowResources;

  const _LocationDiscoveryStep({
    super.key,
    required this.onOpenMenu,
    this.gpsLoader,
    required this.onBack,
    required this.onShowResources,
  });

  @override
  State<_LocationDiscoveryStep> createState() => _LocationDiscoveryStepState();
}

class _LocationDiscoveryStepState extends State<_LocationDiscoveryStep> {
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  List<RoutePlace> _suggestions = [];
  bool _locating = false;
  bool _searchingPlaces = false;
  String? _gpsError;
  List<Json> _previewListings = [];
  List<Json> _vehicles = [];
  bool _loadingListings = false;
  String? _selectedPinId;
  int _searchSeq = 0;
  String? _searchError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final flow = AppScope.of(context).bookingFlow;
      _searchCtrl.text = flow.destinationDraft.isNotEmpty
          ? flow.destinationDraft
          : (flow.destination?.subtitle ?? lahorePlaces.first.subtitle);
      _loadNearbyAndVehicles();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadNearbyAndVehicles() async {
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final target = flow.destination?.point ?? lahorePlaces.first.point;
    final start = flow.slotStart ?? _defaultSlotStart();
    final end = start.add(Duration(minutes: flow.durationMinutes));
    final seq = ++_searchSeq;
    setState(() {
      _loadingListings = true;
      _searchError = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        c.api.read('search', {
          'service_type': flow.serviceType ?? 'all',
          'latitude': target.latitude,
          'longitude': target.longitude,
          'radius_km': flow.searchRadiusKm,
          'sort': flow.sortBy,
          'starts_at': start.toUtc().toIso8601String(),
          'ends_at': end.toUtc().toIso8601String(),
          if (flow.maxHourlyMinor != null)
            'max_hourly_minor': flow.maxHourlyMinor,
          if (flow.selectedVehicleId != null)
            'vehicle_id': flow.selectedVehicleId,
          'limit': 20,
          'offset': 0,
        }),
        c.api.read('vehicles', {'limit': 20, 'offset': 0}),
      ]);
      if (!mounted || seq != _searchSeq) return;
      final rows = records(results[0]);
      final vRows = records(results[1]);
      setState(() {
        _previewListings = rows;
        _vehicles = vRows;
        _selectedPinId = rows.isNotEmpty ? '${rows.first['id']}' : null;
        _searchError = null;
      });
    } catch (e) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _previewListings = [];
        _selectedPinId = null;
        _searchError = friendlyError(e);
      });
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _loadingListings = false);
    }
  }

  void _onSearchChanged(String raw) {
    final c = AppScope.of(context);
    c.bookingFlow.destinationDraft = raw;
    final query = raw.trim();
    _debounce?.cancel();
    if (query.isEmpty) {
      setState(() {
        _suggestions = [];
        _searchingPlaces = false;
      });
      return;
    }
    final local = lahorePlaces
        .where(
          (p) =>
              p.label.toLowerCase().contains(query.toLowerCase()) ||
              p.subtitle.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    setState(() {
      _suggestions = local;
      _searchingPlaces = query.length >= 2;
    });
    if (query.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final remote = await PlacesService().search(query);
        if (!mounted || _searchCtrl.text.trim() != query) return;
        final merged = <RoutePlace>[...local];
        for (final r in remote) {
          if (!merged.any(
            (m) => m.label.toLowerCase() == r.label.toLowerCase(),
          )) {
            merged.add(r);
          }
        }
        setState(() {
          _suggestions = merged.take(6).toList();
          _searchingPlaces = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searchingPlaces = false);
      }
    });
  }

  void _selectPlace(RoutePlace place) {
    final c = AppScope.of(context);
    _searchFocus.unfocus();
    setState(() {
      _suggestions = [];
      _searchCtrl.text =
          place.subtitle.isNotEmpty ? place.subtitle : place.label;
    });
    c.updateBookingFlow(() {
      c.bookingFlow.destination = place;
      c.bookingFlow.destinationDraft = _searchCtrl.text;
    });
    unawaited(_loadNearbyAndVehicles());
  }

  Future<void> _useCurrentGps() async {
    setState(() {
      _locating = true;
      _gpsError = null;
    });
    try {
      final point = widget.gpsLoader != null
          ? await widget.gpsLoader!()
          : await LocationService.current();
      if (!mounted) return;
      final labelText = await PlacesService().reverseGeocode(point);
      if (!mounted) return;
      final place = RoutePlace(
        label: labelText?.isNotEmpty == true ? labelText! : 'Current GPS location',
        subtitle:
            '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)} · Lahore',
        point: point,
        fromGps: true,
      );
      _selectPlace(place);
    } catch (e) {
      if (mounted) setState(() => _gpsError = friendlyError(e));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickTimeSlot(AppController c) async {
    final flow = c.bookingFlow;
    var tempStart = flow.slotStart ?? _defaultSlotStart();
    var tempDuration = flow.durationMinutes;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModal) {
          final t = Theme.of(context);
          final end = tempStart.add(Duration(minutes: tempDuration));
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Choose slot time (PKT)', style: t.textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(
                  '${bookingDate(tempStart.toIso8601String())} · ${bookingClock(tempStart.toIso8601String())} – ${bookingClock(end.toIso8601String())}',
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: PncPalette.emeraldDeep,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickMoment(context, initial: tempStart);
                    if (picked != null) setModal(() => tempStart = picked);
                  },
                  icon: const Icon(Icons.schedule_rounded),
                  label: const Text('Change start date & time'),
                ),
                const SizedBox(height: 14),
                Text(
                  'Duration: ${tempDuration >= 60 ? '${(tempDuration / 60).toStringAsFixed(tempDuration % 60 == 0 ? 0 : 1)} hr' : '$tempDuration min'}',
                  style: t.textTheme.titleSmall,
                ),
                Slider(
                  value: tempDuration.toDouble().clamp(30, 360),
                  min: 30,
                  max: 360,
                  divisions: 11,
                  label: '$tempDuration min',
                  onChanged: (v) =>
                      setModal(() => tempDuration = (v / 30).round() * 30),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () {
                    c.updateBookingFlow(() {
                      flow.slotStart = tempStart;
                      flow.durationMinutes = tempDuration;
                    });
                    Navigator.pop(context);
                    unawaited(_loadNearbyAndVehicles());
                  },
                  child: const Text('Apply time slot'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _cycleRadius(AppController c) {
    const radii = [5.0, 10.0, 15.0, 25.0];
    final current = c.bookingFlow.searchRadiusKm;
    final idx = radii.indexOf(current);
    final next = radii[(idx + 1) % radii.length];
    c.updateBookingFlow(() => c.bookingFlow.searchRadiusKm = next);
    unawaited(_loadNearbyAndVehicles());
  }

  Future<void> _pickVehicleFilter(AppController c) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Filter by vehicle & connector',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              ListTile(
                title: const Text('All compatible vehicles'),
                trailing: c.bookingFlow.selectedVehicleId == null
                    ? const Icon(Icons.check_rounded, color: PncPalette.emerald)
                    : null,
                onTap: () {
                  c.updateBookingFlow(
                    () => c.bookingFlow.selectedVehicleId = null,
                  );
                  Navigator.pop(context);
                  unawaited(_loadNearbyAndVehicles());
                },
              ),
              for (final v in _vehicles)
                ListTile(
                  title: Text('${v['label']}'),
                  subtitle: Text(
                    v['electric'] == true
                        ? '${label(v['category'])} · ${v['connector']}'
                        : '${label(v['category'])} · Parking only',
                  ),
                  trailing: c.bookingFlow.selectedVehicleId == '${v['id']}'
                      ? const Icon(
                          Icons.check_rounded,
                          color: PncPalette.emerald,
                        )
                      : null,
                  onTap: () {
                    c.updateBookingFlow(
                      () => c.bookingFlow.selectedVehicleId = '${v['id']}',
                    );
                    Navigator.pop(context);
                    unawaited(_loadNearbyAndVehicles());
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final dark = t.brightness == Brightness.dark;

    final start = flow.slotStart ?? _defaultSlotStart();
    final end = start.add(Duration(minutes: flow.durationMinutes));
    final slotLabel =
        '${karachiDayLabel(start)} · ${bookingClock(start.toIso8601String())}–${bookingClock(end.toIso8601String())}';
    final selectedVehicle = _vehicles.where(
      (v) => '${v['id']}' == flow.selectedVehicleId,
    );
    final connectorLabel = selectedVehicle.isNotEmpty
        ? '${selectedVehicle.first['connector'] ?? label(selectedVehicle.first['category'])}'
        : (_vehicles.any((v) => v['electric'] == true)
            ? '${_vehicles.firstWhere((v) => v['electric'] == true)['connector'] ?? 'CCS2'}'
            : 'Any EV');
    final center = flow.destination?.point ?? lahorePlaces.first.point;
    final serviceTitle = l10n.serviceName(flow.serviceType ?? 'combined');

    final pins = <MapPin>[
      MapPin(
        id: 'center-dot',
        point: center,
        label: flow.destination?.label ?? 'Search center',
        kind: MapPinKind.origin,
      ),
      for (final row in _previewListings)
        if (GeoPoint.tryFromJson(row) case final GeoPoint pt)
          MapPin(
            id: '${row['id']}',
            point: pt,
            label: '${row['title']} · ${compactRate(row)}',
            badgeText: compactRate(row),
            serviceType: '${row['service_type'] ?? 'parking'}',
            selected: '${row['id']}' == _selectedPinId,
            onTap: () {
              setState(() => _selectedPinId = '${row['id']}');
              openPage<void>(context, ListingPage(id: '${row['id']}'));
            },
          ),
    ];

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                PncBackButton(onPressed: widget.onBack),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enter your location',
                        style: t.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '$serviceTitle · Lahore',
                        style: t.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                PncPillMenuButton(onPressed: widget.onOpenMenu),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                // Green-outlined search box (Consumer PDF Page 3)
                TextField(
                  key: const ValueKey('location-search-input'),
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  onChanged: _onSearchChanged,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (raw) {
                    final parsed = tryParseCoordinateText(raw);
                    if (parsed != null) {
                      _selectPlace(
                        RoutePlace(
                          label: raw.trim(),
                          subtitle: 'Custom coordinates · Lahore',
                          point: parsed,
                        ),
                      );
                    } else if (_suggestions.isNotEmpty) {
                      _selectPlace(_suggestions.first);
                    }
                  },
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: colors.surface,
                    hintText: 'Search area, street, or hub in Lahore',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: PncPalette.emeraldDeep,
                    ),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.cancel_rounded, size: 19),
                            onPressed: () {
                              _searchCtrl.clear();
                              _onSearchChanged('');
                            },
                          ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: PncPalette.emerald,
                        width: 1.5,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: PncPalette.emerald,
                        width: 2,
                      ),
                    ),
                  ),
                ),
                if (_suggestions.isNotEmpty || _searchingPlaces) ...[
                  const SizedBox(height: 6),
                  Card(
                    child: Column(
                      children: [
                        if (_searchingPlaces)
                          const LinearProgressIndicator(minHeight: 2),
                        for (final s in _suggestions)
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.location_on_outlined,
                              size: 19,
                              color: PncPalette.emeraldDeep,
                            ),
                            title: Text(s.label, style: t.textTheme.titleSmall),
                            subtitle: s.subtitle.isEmpty
                                ? null
                                : Text(s.subtitle, maxLines: 1),
                            onTap: () => _selectPlace(s),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                // Soft emerald GPS banner card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: dark
                        ? PncPalette.emeraldSoftDark
                        : PncPalette.emeraldSoftLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: dark
                          ? PncPalette.emeraldBorderDark
                          : PncPalette.emeraldBorderLight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.gps_fixed_rounded,
                        size: 20,
                        color: dark
                            ? PncPalette.emeraldBright
                            : PncPalette.emeraldDeep,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Use current GPS location',
                              style: t.textTheme.titleSmall?.copyWith(
                                color: dark
                                    ? PncPalette.darkTealOnTint
                                    : PncPalette.tealOnTint,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Foreground only · Manual search always available',
                              style: t.textTheme.labelSmall?.copyWith(
                                color: dark
                                    ? PncPalette.darkMuted
                                    : PncPalette.tealOnTint
                                        .withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _locating
                          ? const CupertinoActivityIndicator()
                          : TextButton(
                              key: const ValueKey('gps-allow-button'),
                              onPressed: _useCurrentGps,
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              child: Text(
                                'Allow',
                                style: t.textTheme.labelLarge?.copyWith(
                                  color: dark
                                      ? PncPalette.emeraldBright
                                      : PncPalette.emeraldDeep,
                                ),
                              ),
                            ),
                    ],
                  ),
                ),
                if (_gpsError != null) ...[
                  const SizedBox(height: 8),
                  Info(_gpsError!, warning: true),
                ],
                const SizedBox(height: 10),
                // Blue "Plan a route?" card matching Consumer PDF Page 3 / 11
                Material(
                  key: const ValueKey('plan-route-card'),
                  color: dark
                      ? PncPalette.parkingSoftDark
                      : const Color(0xFFF2F7FF),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: PncPalette.parkingBlue.withValues(alpha: 0.7),
                      width: 1.3,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => openPage<void>(
                      context,
                      PlanRoutePage(gpsLoader: widget.gpsLoader),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: PncPalette.parkingBlue,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.alt_route_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Plan a route?',
                                  style: t.textTheme.titleSmall?.copyWith(
                                    color: dark
                                        ? PncPalette.parkingBlueLight
                                        : PncPalette.parkingInkLight,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  flow.serviceType == 'parking'
                                      ? 'Find parking between two locations'
                                      : 'Find chargers between two locations',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.textTheme.labelSmall?.copyWith(
                                    color: dark
                                        ? PncPalette.darkMuted
                                        : PncPalette.parkingInkLight
                                            .withValues(alpha: 0.8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            key: const ValueKey('plan-route-button'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: PncPalette.parkingBlue,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Text(
                              'Plan →',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Filter pills row
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterPill(
                        label: slotLabel,
                        active: true,
                        onTap: () => _pickTimeSlot(c),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Within ${flow.searchRadiusKm.toInt()} km',
                        onTap: () => _cycleRadius(c),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: connectorLabel,
                        onTap: () => _pickVehicleFilter(c),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: flow.maxHourlyMinor == null
                            ? 'Max PKR: Any'
                            : '≤ Rs ${flow.maxHourlyMinor! ~/ 100}/hr',
                        active: flow.maxHourlyMinor != null,
                        onTap: () {
                          const caps = <int?>[null, 30000, 50000, 100000];
                          final idx = caps.indexOf(flow.maxHourlyMinor);
                          c.updateBookingFlow(
                            () => flow.maxHourlyMinor =
                                caps[(idx + 1) % caps.length],
                          );
                          unawaited(_loadNearbyAndVehicles());
                        },
                      ),
                    ],
                  ),
                ),
                if (_searchError != null) ...[
                  const SizedBox(height: 10),
                  Info(_searchError!, warning: true),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _loadNearbyAndVehicles,
                      child: const Text('Retry search'),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // Live MapLibre map card with radius ring & price pills
                PncMap(
                  center: center,
                  pins: pins,
                  radiusKm: flow.searchRadiusKm,
                  height: 215,
                  zoom: 12.6,
                  showControls: true,
                  onTap: (pt) => _selectPlace(
                    RoutePlace(
                      label: 'Pinned area',
                      subtitle:
                          '${pt.latitude.toStringAsFixed(4)}, ${pt.longitude.toStringAsFixed(4)} · Lahore',
                      point: pt,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'POPULAR LAHORE PILOT AREAS',
                  style: t.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final area in lahorePlaces.take(4)) ...[
                  _PilotAreaCard(
                    place: area,
                    selected: flow.destination?.label == area.label,
                    onTap: () => _selectPlace(area),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
          ConsumerFooter(
            child: FilledButton(
              key: const ValueKey('show-available-resources'),
              onPressed: widget.onShowResources,
              child: Text(
                _loadingListings
                    ? 'Searching approved resources…'
                    : 'Show available resources (${_previewListings.length})',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _FilterPill({
    required this.label,
    this.active = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final bg = active
        ? (dark ? PncPalette.emerald : PncPalette.ink)
        : t.colorScheme.surface;
    final fg = active
        ? (dark ? PncPalette.emeraldOnBright : Colors.white)
        : t.colorScheme.onSurface;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(99),
        side: active
            ? BorderSide.none
            : BorderSide(color: PncAccentTheme.of(context).hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _PilotAreaCard extends StatelessWidget {
  final RoutePlace place;
  final bool selected;
  final VoidCallback onTap;
  const _PilotAreaCard({
    required this.place,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    return Material(
      color: selected
          ? (dark ? PncPalette.emeraldSoftDark : const Color(0xFFF3FDF7))
          : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? PncPalette.emerald : accent.hairline,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected ? PncPalette.emerald : accent.groupedSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.location_on_outlined,
                  size: 20,
                  color: selected
                      ? PncPalette.emeraldOnBright
                      : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.label,
                      style: t.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Text(
                  'Selected',
                  style: t.textTheme.labelMedium?.copyWith(
                    color: dark
                        ? PncPalette.emeraldBright
                        : PncPalette.emeraldDeep,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Consumer PDF Page 4 — Available Resources:
/// - Pill search header (<Location> + <Slot>) + Filter button
/// - Filter pills: Service type, Nearest, Lowest PKR, Map view toggle
/// - Info banner: "Showing N approved listings · Distances estimated (~km) · Scheduled availability"
/// - Crisp cards with Approved pill, Rs XXX/per hour, capability pills, rating + provider, Select →
class _AvailableResourcesStep extends StatefulWidget {
  final VoidCallback onOpenMenu;
  final VoidCallback onEditLocation;
  final VoidCallback onChangeService;

  const _AvailableResourcesStep({
    super.key,
    required this.onOpenMenu,
    required this.onEditLocation,
    required this.onChangeService,
  });

  @override
  State<_AvailableResourcesStep> createState() =>
      _AvailableResourcesStepState();
}

class _AvailableResourcesStepState extends State<_AvailableResourcesStep> {
  bool _showMap = false;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final flow = c.bookingFlow;
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final target = flow.destination?.point ?? lahorePlaces.first.point;
    final start = flow.slotStart ?? _defaultSlotStart();
    final end = start.add(Duration(minutes: flow.durationMinutes));

    final queryData = <String, dynamic>{
      'service_type': flow.serviceType ?? 'all',
      'latitude': target.latitude,
      'longitude': target.longitude,
      'radius_km': flow.searchRadiusKm,
      'sort': flow.sortBy,
      'starts_at': start.toUtc().toIso8601String(),
      'ends_at': end.toUtc().toIso8601String(),
      if (flow.maxHourlyMinor != null) 'max_hourly_minor': flow.maxHourlyMinor,
      if (flow.selectedVehicleId != null) 'vehicle_id': flow.selectedVehicleId,
      'limit': 20,
      'offset': _page * 20,
    };

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // Top pill bar matching Consumer PDF Page 4
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                PncBackButton(onPressed: widget.onEditLocation),
                const SizedBox(width: 10),
                Expanded(
                  child: Material(
                    color: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(color: accent.hairline),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: widget.onEditLocation,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              flow.destination?.label ?? 'Lahore',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${karachiDayLabel(start)} · ${bookingClock(start.toIso8601String())}–${bookingClock(end.toIso8601String())} PKT',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: _showMap ? 'Show list view' : 'Show map view',
                  child: Tooltip(
                    message: _showMap ? 'Show list view' : 'Show map view',
                    child: Material(
                      color: colors.surface,
                      shape: CircleBorder(
                        side: BorderSide(color: accent.hairline),
                      ),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _showMap = !_showMap),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            _showMap
                                ? Icons.view_list_rounded
                                : Icons.map_outlined,
                            size: 20,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PncPillMenuButton(onPressed: widget.onOpenMenu),
              ],
            ),
          ),
          // Filter chips row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Row(
              children: [
                _FilterPill(
                  label: l10n.serviceName(flow.serviceType ?? 'combined'),
                  active: true,
                  onTap: widget.onChangeService,
                ),
                const SizedBox(width: 8),
                _FilterPill(
                  label: 'Nearest',
                  active: flow.sortBy == 'distance',
                  onTap: () {
                    c.updateBookingFlow(() => flow.sortBy = 'distance');
                    setState(() => _page = 0);
                  },
                ),
                const SizedBox(width: 8),
                _FilterPill(
                  label: 'Lowest PKR',
                  active: flow.sortBy == 'price',
                  onTap: () {
                    c.updateBookingFlow(() => flow.sortBy = 'price');
                    setState(() => _page = 0);
                  },
                ),
                const SizedBox(width: 8),
                _FilterPill(
                  label: flow.maxHourlyMinor == null
                      ? 'Max PKR'
                      : '≤ Rs ${flow.maxHourlyMinor! ~/ 100}/hr',
                  active: flow.maxHourlyMinor != null,
                  onTap: () {
                    const caps = <int?>[null, 30000, 50000, 100000];
                    final idx = caps.indexOf(flow.maxHourlyMinor);
                    c.updateBookingFlow(
                      () => flow.maxHourlyMinor = caps[(idx + 1) % caps.length],
                    );
                    setState(() => _page = 0);
                  },
                ),
                const SizedBox(width: 8),
                _FilterPill(
                  label: _showMap ? 'Hide Map' : 'MapLibre',
                  active: _showMap,
                  onTap: () => setState(() => _showMap = !_showMap),
                ),
              ],
            ),
          ),
          Expanded(
            child: QueryView(
              action: 'search',
              data: queryData,
              builder: (context, value) {
                final rows = records(value);
                return RefreshIndicator(
                  onRefresh: () async => c.changed(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      // Info banner (FR-25)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: accent.groupedSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Showing ${rows.length} approved ${rows.length == 1 ? 'listing' : 'listings'} · Distances estimated (~km) · Scheduled availability',
                          style: t.textTheme.bodySmall?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_showMap) ...[
                        PncMap(
                          center: target,
                          height: 230,
                          radiusKm: flow.searchRadiusKm,
                          pins: [
                            MapPin(
                              id: 'origin',
                              point: target,
                              label: flow.destination?.label ?? 'Area',
                              kind: MapPinKind.origin,
                            ),
                            for (var i = 0; i < rows.length; i++)
                              if (GeoPoint.tryFromJson(rows[i])
                                  case final GeoPoint pt)
                                MapPin(
                                  id: '${rows[i]['id']}',
                                  point: pt,
                                  label:
                                      '${rows[i]['title']} · ${compactRate(rows[i])}',
                                  badgeText: compactRate(rows[i]),
                                  serviceType:
                                      '${rows[i]['service_type'] ?? 'parking'}',
                                  selected: i == 0,
                                  onTap: () => openPage<void>(
                                    context,
                                    ListingPage(
                                      id: '${rows[i]['id']}',
                                      initialVehicleId: flow.selectedVehicleId,
                                      initialStart: start,
                                      initialDurationMinutes:
                                          flow.durationMinutes,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (rows.isEmpty)
                        EmptyState(
                          title: 'No approved spaces in this radius',
                          message:
                              'Try expanding your radius or switching service type to discover nearby Lahore hubs.',
                          icon: Icons.travel_explore_rounded,
                          action: Wrap(
                            spacing: 10,
                            children: [
                              FilledButton(
                                onPressed: () {
                                  c.updateBookingFlow(
                                    () => flow.searchRadiusKm = 25,
                                  );
                                },
                                child: const Text('Expand to 25 km'),
                              ),
                              OutlinedButton(
                                onPressed: widget.onChangeService,
                                child: const Text('Change service'),
                              ),
                            ],
                          ),
                        ),
                      for (var i = 0; i < rows.length; i++) ...[
                        ListingSummaryCard(
                          key: ValueKey('listing-card-${rows[i]['id']}'),
                          listing: rows[i],
                          highlighted: i == 0,
                          onTap: () => openPage<void>(
                            context,
                            ListingPage(
                              id: '${rows[i]['id']}',
                              initialVehicleId: flow.selectedVehicleId,
                              initialStart: start,
                              initialDurationMinutes: flow.durationMinutes,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_page > 0 || rows.length == 20)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_page > 0)
                              OutlinedButton(
                                onPressed: () => setState(() => _page--),
                                child: const Text('Previous'),
                              ),
                            if (_page > 0 && rows.length == 20)
                              const SizedBox(width: 12),
                            if (rows.length == 20)
                              OutlinedButton(
                                onPressed: () => setState(() => _page++),
                                child: const Text('Next'),
                              ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
