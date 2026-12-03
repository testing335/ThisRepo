import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/location.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../data/location_service.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/map_view.dart';
import '../shared/widgets.dart';
import 'booking_request.dart';
import 'location_picker.dart';
import 'messages.dart';

class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key});
  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  final area = TextEditingController(), price = TextEditingController();
  String type = 'all', sort = 'distance';
  double radius = 25, lat = 31.5204, lng = 74.3587;
  bool map = false;
  String? vehicle, searchError;
  Json filters = {
    'latitude': 31.5204,
    'longitude': 74.3587,
    'radius_km': 25,
    'sort': 'distance',
  };
  int page = 0;

  @override
  void dispose() {
    area.dispose();
    price.dispose();
    super.dispose();
  }

  void search() {
    try {
      final maximum =
          price.text.trim().isEmpty ? null : minorFromInput(price.text);
      FocusScope.of(context).unfocus();
      setState(() {
        searchError = null;
        page = 0;
        filters = {
          'area': area.text.trim(),
          'service_type': type,
          'sort': sort,
          'radius_km': radius,
          'latitude': lat,
          'longitude': lng,
          if (maximum != null) 'max_hourly_minor': maximum,
          if (vehicle != null) 'vehicle_id': vehicle,
        };
      });
    } catch (e) {
      setState(() => searchError = friendlyError(e));
    }
  }

  void reset() {
    setState(() {
      area.clear();
      price.clear();
      type = 'all';
      sort = 'distance';
      radius = 25;
      vehicle = null;
    });
    search();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    return RefreshIndicator(
      onRefresh: () async => AppScope.of(context).changed(),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: area,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => search(),
                  decoration: InputDecoration(
                    hintText: 'Search Lahore hubs…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'Use GPS',
                      onPressed: () async {
                        final p = await LocationService.current();
                        if (!mounted) return;
                        setState(() {
                          lat = p.latitude;
                          lng = p.longitude;
                        });
                        search();
                      },
                      icon: const Icon(Icons.gps_fixed_rounded),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Pin on map',
                onPressed: () async {
                  final r = await openPage<Json>(
                    context,
                    LocationPicker(latitude: lat, longitude: lng),
                  );
                  if (r != null && mounted) {
                    setState(() {
                      lat = number(r['latitude']);
                      lng = number(r['longitude']);
                    });
                    search();
                  }
                },
                icon: const Icon(Icons.place_outlined),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final service in ['all', 'parking', 'charging', 'combined'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        switch (service) {
                          'all' => 'All spaces',
                          'parking' => 'Parking',
                          'charging' => 'Charging',
                          _ => 'Parking + Charging',
                        },
                      ),
                      selected: type == service,
                      onSelected: (_) {
                        setState(() => type = service);
                        search();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (searchError != null) ...[
            const SizedBox(height: 10),
            Info(searchError!, warning: true),
          ],
          const SizedBox(height: 12),
          QueryView(
            action: 'search',
            data: {...filters, 'limit': 20, 'offset': page * 20},
            builder: (context, value) {
              final rows = records(value);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${rows.length} approved spaces',
                          style: t.textTheme.titleMedium,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => map = !map),
                        icon: Icon(
                          map ? Icons.view_list_rounded : Icons.map_outlined,
                          size: 18,
                          color: c.primary,
                        ),
                        label: Text(map ? 'List' : 'MapLibre'),
                      ),
                    ],
                  ),
                  if (map) ...[
                    PncMap(
                      center: GeoPoint(lat, lng),
                      pins: [
                        for (final row in rows)
                          if (GeoPoint.tryFromJson(row) case final GeoPoint pt)
                            MapPin(
                              id: '${row['id']}',
                              point: pt,
                              label: '${row['title']} · ${compactRate(row)}',
                              badgeText: compactRate(row),
                              serviceType:
                                  '${row['service_type'] ?? 'parking'}',
                              onTap: () => openPage<void>(
                                context,
                                ListingPage(id: '${row['id']}'),
                              ),
                            ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (rows.isEmpty)
                    EmptyState(
                      title: 'No spaces found here',
                      message:
                          'Try a wider radius or reset filters to see approved Lahore hubs.',
                      icon: Icons.travel_explore,
                      action: OutlinedButton(
                        onPressed: reset,
                        child: const Text('Reset search'),
                      ),
                    ),
                  for (var i = 0; i < rows.length; i++) ...[
                    ListingSummaryCard(
                      key: ValueKey(rows[i]['id']),
                      listing: rows[i],
                      highlighted: i == 0,
                      onTap: () => openPage<void>(
                        context,
                        ListingPage(id: '${rows[i]['id']}'),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class ListingTile extends StatelessWidget {
  final Json listing;
  const ListingTile({super.key, required this.listing});
  @override
  Widget build(BuildContext context) => ListingSummaryCard(
    listing: listing,
    onTap: () => openPage<void>(context, ListingPage(id: '${listing['id']}')),
  );
}

class SavedPage extends StatelessWidget {
  final bool embedded;
  const SavedPage({super.key, this.embedded = false});
  @override
  Widget build(BuildContext context) {
    final body = QueryView(
      action: 'favourites',
      builder: (context, value) => PageBody(
        padding: const EdgeInsets.all(20),
        children: [
          const PageHeading(
            'Saved listings',
            subtitle: 'Quickly return to your favourite Lahore parking and EV hubs.',
          ),
          if (records(value).isEmpty)
            const EmptyState(
              title: 'No saved hubs yet',
              message:
                  'Tap the heart icon on any approved listing to save it here.',
              icon: Icons.favorite_outline_rounded,
            ),
          for (final r in records(value)) ListingTile(listing: r),
        ],
      ),
    );
    return embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('Saved listings')),
            body: body,
          );
  }
}

/// Consumer PDF Page 5 — Resource Selection (Listing Detail):
/// - Dark emerald hero banner with back button, favourite button, &
///   "Verified Provider · <Name> ★ 4.8 (N)" tappable pill
/// - Rounded white/surface content sheet:
///   - Title + "Open 24 hrs" green badge + Address · ~km
///   - "Choose a charger (Time-based PKR)" selectable cards
///   - "Parking" selectable card
///   - "Access:" instructions pill
/// - Sticky bottom bar: "Selected · Rs XXX/hr" + bold selection + green "Continue"
class ListingPage extends StatefulWidget {
  final String id;
  final String? initialVehicleId;
  final DateTime? initialStart;
  final int initialDurationMinutes;
  const ListingPage({
    super.key,
    required this.id,
    this.initialVehicleId,
    this.initialStart,
    this.initialDurationMinutes = 60,
  });

  @override
  State<ListingPage> createState() => _ListingPageState();
}

class _ListingPageState extends State<ListingPage> {
  String? _selectedChargerId;

  @override
  Widget build(BuildContext context) {
    final flow = AppScope.of(context).bookingFlow;
    final evalStart = widget.initialStart ?? flow.slotStart;
    final evalDuration = widget.initialStart != null
        ? widget.initialDurationMinutes
        : flow.durationMinutes;
    final evalEnd = evalStart?.add(Duration(minutes: evalDuration));
    return Scaffold(
      body: QueryView(
        action: 'listing',
        data: {
          'id': widget.id,
          if (evalStart != null && evalEnd != null) ...{
            'starts_at': evalStart.toUtc().toIso8601String(),
            'ends_at': evalEnd.toUtc().toIso8601String(),
          },
        },
        builder: (context, value) {
          final l = object(value);
          final c = AppScope.of(context);
          final t = Theme.of(context);
          final colors = t.colorScheme;
          final accent = PncAccentTheme.of(context);
          final dark = t.brightness == Brightness.dark;
          final canBook = l['available'] == true &&
              !c.restricted &&
              '${l['owner_id']}' != c.userId;

          final resList = records(l['resources']);
          final chargers =
              resList.where((r) => r['kind'] == 'charging').toList();
          final parkings =
              resList.where((r) => r['kind'] == 'parking').toList();
          if (_selectedChargerId == null && chargers.isNotEmpty) {
            _selectedChargerId = '${chargers.first['id']}';
          }
          final selectedCharger = chargers.isEmpty
              ? null
              : chargers.firstWhere(
                  (r) => '${r['id']}' == _selectedChargerId,
                  orElse: () => chargers.first,
                );

          final rateMinor = whole(l['rate_minor']);
          final unitMin = whole(l['unit_minutes'] ?? 60);
          final unitSuffix = unitMin == 60 ? 'per hour' : 'per $unitMin min';
          final hasBoth = chargers.isNotEmpty && parkings.isNotEmpty;
          // Never invent a 22%/78% split: combined listings use one accepted bundle rate (#21).
          final bundleRateText = pkrShort(rateMinor);

          final selectionSummary = hasBoth
              ? '${selectedCharger?['connector'] ?? 'EV'} + Parking'
              : chargers.isNotEmpty
                  ? '${selectedCharger?['connector'] ?? 'EV Charger'}'
                  : 'Covered Parking';

          return Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF0A2417), Color(0xFF06160E)],
                          ),
                        ),
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const PncBackButton(darkOverlay: true),
                                    const Spacer(),
                                    Material(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      shape: const CircleBorder(),
                                      child: IconButton(
                                        tooltip: l['saved'] == true
                                            ? 'Remove from saved'
                                            : 'Save listing',
                                        icon: Icon(
                                          l['saved'] == true
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          color: l['saved'] == true
                                              ? PncPalette.emeraldBright
                                              : Colors.white,
                                          size: 20,
                                        ),
                                        onPressed: () => runCommand(
                                          context,
                                          'favourite',
                                          {
                                            'id': widget.id,
                                            'saved': l['saved'] != true,
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                // Provider verification pill (tappable -> Public Profile)
                                InkWell(
                                  borderRadius: BorderRadius.circular(99),
                                  onTap: () => openPage<void>(
                                    context,
                                    PublicProviderPage(id: '${l['owner_id']}'),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PncPalette.emeraldSoftDark
                                          .withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: PncPalette.emeraldBorderDark,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.verified_rounded,
                                          size: 15,
                                          color: PncPalette.emeraldBright,
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'Verified Provider · ${shortDisplayName('${l['provider_name'] ?? 'Provider'}')} · ${ratingText(l['rating'], l['review_count'])}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: PncPalette.darkTealOnTint,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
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
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Container(
                        decoration: BoxDecoration(
                          color: t.scaffoldBackgroundColor,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                        ),
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${l['title'] ?? 'Approved Hub'}',
                                    style: t.textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const PncBadgePill('Open 24 hrs'),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                '${l['address'] ?? 'Lahore'}',
                                if (l['distance_km'] != null)
                                  '~${number(l['distance_km']).toStringAsFixed(1)} km',
                              ].join(' · '),
                              style: t.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 18),
                            if (chargers.isNotEmpty) ...[
                              Wrap(
                                spacing: 6,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'Choose a charger',
                                    style: t.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '(Time-based PKR)',
                                    style: t.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              for (final ch in chargers) ...[
                                _SelectableResourceRow(
                                  selected: '${ch['id']}' == _selectedChargerId,
                                  isParking: false,
                                  title:
                                      '${ch['connector'] ?? 'EV'} · ${ch['power_kw'] ?? 22} kW',
                                  subtitle: ch['open_for_interval'] == false
                                      ? 'Closed or blocked for chosen window'
                                      : ch['remaining_capacity'] != null
                                          ? '${whole(ch['remaining_capacity'])} of ${whole(ch['capacity'])} slots remaining for chosen window'
                                          : 'Capacity: ${whole(ch['capacity'])} pooled ${whole(ch['capacity']) == 1 ? 'charger' : 'chargers'}',
                                  price: hasBoth ? 'Included' : bundleRateText,
                                  unit: hasBoth ? 'in bundle' : unitSuffix,
                                  onTap: () => setState(
                                    () => _selectedChargerId = '${ch['id']}',
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                            if (parkings.isNotEmpty ||
                                l['service_type'] != 'charging') ...[
                              const SizedBox(height: 6),
                              Text(
                                'Parking',
                                style: t.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 10),
                              for (final pk in parkings) ...[
                                _SelectableResourceRow(
                                  selected: true,
                                  isParking: true,
                                  title: '${pk['label'] ?? 'Covered parking'}',
                                  subtitle: pk['open_for_interval'] == false
                                      ? 'Closed or blocked for chosen window'
                                      : pk['remaining_capacity'] != null
                                          ? '${whole(pk['remaining_capacity'])} of ${whole(pk['capacity'])} bays remaining for chosen window'
                                          : 'Capacity: ${whole(pk['capacity'])} pooled ${whole(pk['capacity']) == 1 ? 'bay' : 'bays'}',
                                  price: hasBoth ? 'Included' : bundleRateText,
                                  unit: hasBoth ? 'in bundle' : unitSuffix,
                                  onTap: () {},
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                            if ([...chargers, ...parkings]
                                .any((r) => r['open_for_interval'] == false)) ...[
                              const Info(
                                'This listing is closed or blacked out during the chosen time window. Pick an open time slot on the next screen.',
                                warning: true,
                              ),
                              const SizedBox(height: 10),
                            ],
                            if ('${l['access_summary'] ?? l['description'] ?? ''}'
                                .isNotEmpty)
                              Container(
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: accent.groupedSurface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: RichText(
                                  text: TextSpan(
                                    style: t.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                    children: [
                                      const TextSpan(
                                        text: 'Access: ',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      TextSpan(
                                        text:
                                            '${l['access_summary'] ?? l['description']}',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (records(l['photos']).isNotEmpty) ...[
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  for (final file in records(l['photos']))
                                    OutlinedButton.icon(
                                      onPressed: () => openPage<void>(
                                        context,
                                        FilePage(file: file),
                                      ),
                                      icon: const Icon(
                                        Icons.photo_camera_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('Site photo'),
                                    ),
                                ],
                              ),
                            ],
                            if (l['available'] != true) ...[
                              const SizedBox(height: 12),
                              const Info(
                                'This listing is currently unavailable for new bookings.',
                                warning: true,
                              ),
                            ],
                            if (c.restricted) ...[
                              const SizedBox(height: 12),
                              const Info(
                                'Resolve your cancellation restriction in Profile before requesting a booking.',
                                warning: true,
                              ),
                            ],
                            if (records(l['reviews']).isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Text(
                                'Recent reviews',
                                style: t.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              for (final review in records(l['reviews']))
                                Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${review['consumer_name'] ?? 'Consumer'}',
                                                style: t.textTheme.titleSmall,
                                              ),
                                            ),
                                            Text(
                                              '★ ${review['rating']}',
                                              style: t.textTheme.labelMedium
                                                  ?.copyWith(
                                                color: const Color(0xFFEAB308),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${review['body']}',
                                          style: t.textTheme.bodySmall
                                              ?.copyWith(
                                            color: colors.onSurface,
                                          ),
                                        ),
                                        if (review['id'] != null) ...[
                                          const SizedBox(height: 6),
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: reportButton(
                                              context,
                                              'review',
                                              '${review['id']}',
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if ('${l['owner_id']}' != c.userId)
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      final thread = object(
                                        await c.api.command('conversation', {
                                          'listing_id': widget.id,
                                        }),
                                      );
                                      if (context.mounted) {
                                        await openPage<void>(
                                          context,
                                          ChatPage(
                                            id: '${thread['id']}',
                                            peerName:
                                                '${l['provider_name'] ?? 'Provider'}',
                                          ),
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Ask provider'),
                                  ),
                                reportButton(context, 'listing', widget.id),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Sticky Bottom Selection Summary Bar (Consumer PDF Page 5)
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(
                    top: BorderSide(color: accent.hairline, width: 0.9),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Selected · ${listingRate(l)}',
                                style: t.textTheme.bodySmall,
                              ),
                              Text(
                                selectionSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: dark
                                      ? PncPalette.darkInk
                                      : colors.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        SizedBox(
                          width: 152,
                          child: FilledButton(
                            key: const ValueKey('listing-continue-btn'),
                            onPressed: canBook
                                ? () => openPage<void>(
                                      context,
                                      QuotePage(
                                        listing: l,
                                        selectionLabel: selectionSummary,
                                        initialVehicleId:
                                            widget.initialVehicleId ??
                                                flow.selectedVehicleId,
                                        initialStart: evalStart,
                                        initialDurationMinutes: evalDuration,
                                      ),
                                    )
                                : null,
                            child: const Text('Continue'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SelectableResourceRow extends StatelessWidget {
  final bool selected;
  final bool isParking;
  final String title;
  final String subtitle;
  final String price;
  final String unit;
  final VoidCallback onTap;

  const _SelectableResourceRow({
    required this.selected,
    required this.isParking,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.unit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final borderColor = selected
        ? (isParking ? PncPalette.parkingBlue : PncPalette.emerald)
        : accent.hairline;
    final bgColor = selected
        ? (isParking
            ? (dark ? PncPalette.parkingSoftDark : const Color(0xFFF3F7FF))
            : (dark ? PncPalette.emeraldSoftDark : const Color(0xFFF2FCF6)))
        : colors.surface;
    final iconBg = selected
        ? (isParking ? PncPalette.parkingBlue : PncPalette.emerald)
        : accent.groupedSurface;
    final iconFg = selected
        ? (isParking ? Colors.white : PncPalette.emeraldOnBright)
        : colors.onSurfaceVariant;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: isParking
                    ? Text(
                        'P',
                        style: TextStyle(
                          color: iconFg,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      )
                    : Icon(Icons.bolt_rounded, color: iconFg, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: t.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: t.textTheme.bodySmall?.copyWith(
                        color: selected
                            ? (isParking
                                ? (dark
                                    ? PncPalette.parkingBlueLight
                                    : PncPalette.parkingInkLight)
                                : (dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep))
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    price,
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(unit, style: t.textTheme.labelSmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Provider PDF Page 10 — Public Provider Profile (Visible to consumers FR-04):
/// - Verified pill, initials card, star rating & count
/// - Green privacy notice: Phone, email, CNIC & NOC documents hidden
/// - Recent reviews with Admin moderation & Report button (FR-47)
class PublicProviderPage extends StatelessWidget {
  final String id;
  final bool embedded;
  const PublicProviderPage({
    super.key,
    required this.id,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final dark = t.brightness == Brightness.dark;
    final body = QueryView(
      action: 'provider_public',
      data: {'id': id},
      builder: (context, v) {
        final p = object(v);
        final displayName = '${p['display_name'] ?? 'Verified Provider'}';
        final city = '${p['city'] ?? 'Lahore'}';
        final listings = records(p['listings']);
        final reviews = records(p['reviews']);

        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: [
            Row(
              children: [
                if (!embedded) ...[
                  const PncBackButton(),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Public profile',
                        style: t.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Visible to consumers (FR-04)',
                        style: t.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const PncBadgePill('Verified'),
              ],
            ),
            const SizedBox(height: 16),
            // Identity card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A2417),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        userInitials(displayName),
                        style: const TextStyle(
                          color: PncPalette.emeraldBright,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shortDisplayName(displayName),
                            style: t.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$city · Member since 2026',
                            style: t.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 17,
                                color: Color(0xFFEAB308),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                ratingText(p['rating'], p['review_count']),
                                style: t.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Privacy banner (FR-04)
            Container(
              padding: const EdgeInsets.all(14),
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
              child: Text(
                'Phone number, email, CNIC & NOC documents are hidden from public view.',
                style: t.textTheme.bodySmall?.copyWith(
                  color: dark
                      ? PncPalette.darkTealOnTint
                      : PncPalette.tealOnTint,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Text(
                  'Recent reviews',
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text('Moderated by Admin', style: t.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 10),
            if (reviews.isEmpty)
              const EmptyState(
                title: 'No published reviews yet',
                message:
                    'Completed-booking reviews from verified consumers appear here.',
                icon: Icons.star_outline_rounded,
              )
            else
              for (final rev in reviews) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                shortDisplayName(
                                  '${rev['consumer_name'] ?? 'Consumer'}',
                                ),
                                style: t.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(
                                5,
                                (idx) => Icon(
                                  idx < whole(rev['rating'])
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  size: 16,
                                  color: const Color(0xFFEAB308),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '"${rev['body'] ?? ''}"',
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Booking ${bookingCode(rev['booking_id'])} · ${bookingDate(rev['created_at'])}',
                                style: t.textTheme.labelSmall,
                              ),
                            ),
                            TextButton(
                              onPressed: () => openPage<void>(
                                context,
                                CommandForm(
                                  title: 'Report review',
                                  action: 'report',
                                  extra: {
                                    'entity_type': 'review',
                                    'entity_id': '${rev['id']}',
                                  },
                                  fields: const [
                                    FieldSpec('category', 'Issue category'),
                                    FieldSpec(
                                      'explanation',
                                      'Why should an administrator moderate this review?',
                                      lines: 4,
                                    ),
                                  ],
                                  button: 'Submit report',
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 32),
                              ),
                              child: Text(
                                'Report',
                                style: t.textTheme.labelMedium?.copyWith(
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 4),
            Text(
              'Providers cannot delete reviews directly. Flagged reviews are moderated by an administrator (FR-47).',
              textAlign: TextAlign.center,
              style: t.textTheme.bodySmall,
            ),
            if (listings.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Approved hubs',
                style: t.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              for (final l in listings) ...[
                ListingTile(listing: l),
                const SizedBox(height: 10),
              ],
            ],
          ],
        );
      },
    );

    if (embedded) return SafeArea(bottom: false, child: body);
    return Scaffold(body: SafeArea(child: body));
  }
}
