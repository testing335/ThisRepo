import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/location.dart';
import '../data/location_service.dart';
import '../shared/map_view.dart';
import '../core/session.dart';
import '../shared/widgets.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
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
  bool map = false, filterTime = false;
  String? vehicle, searchError;
  DateTime? start, end;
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
      final maximum = price.text.trim().isEmpty
          ? null
          : minorFromInput(price.text);
      if (filterTime &&
          (start == null || end == null || !end!.isAfter(start!))) {
        throw const FormatException(
          'Choose a start and end time for your search.',
        );
      }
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
          if (filterTime) 'starts_at': start!.toIso8601String(),
          if (filterTime) 'ends_at': end!.toIso8601String(),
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
      filterTime = false;
      start = null;
      end = null;
    });
    search();
  }

  Future<void> editFilters() async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true,
      builder: (context) => StatefulBuilder(builder: (context, modalSetState) {
        void update(VoidCallback change) {setState(change); modalSetState(() {});}
        return FractionallySizedBox(heightFactor: 0.9, child: PageBody(padding: const EdgeInsets.all(24), children: [
          Text('Search filters', style: Theme.of(context).textTheme.headlineSmall),

              TextField(
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Maximum hourly price · PKR',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey('sort-$sort'),
                initialValue: sort,
                decoration: const InputDecoration(labelText: 'Sort results'),
                items: const [
                  DropdownMenuItem(
                    value: 'distance',
                    child: Text('Nearest first'),
                  ),
                  DropdownMenuItem(value: 'price', child: Text('Lowest price')),
                ],
                onChanged: (v) => update(() => sort = v!),
              ),
              const SizedBox(height: 16),
              QueryView(
                action: 'vehicles',
                builder: (context, v) => DropdownButtonFormField<String>(
                  key: ValueKey('vehicle-$vehicle'),
                  initialValue: records(v).any((r) => r['id'] == vehicle)
                      ? vehicle
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Vehicle compatibility',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('Any vehicle'),
                    ),
                    for (final r in records(v))
                      DropdownMenuItem(
                        value: '${r['id']}',
                        child: Text('${r['label']} · ${label(r['category'])}'),
                      ),
                  ],
                  onChanged: (v) => update(() => vehicle = v),
                ),
              ),
              const SizedBox(height: 16),
              Text('Search radius: ${radius.toInt()} km'),
              Slider(
                value: radius,
                min: 1,
                max: 100,
                divisions: 99,
                label: '${radius.toInt()} km',
                onChanged: (v) => update(() => radius = v),
              ),
              TaskButton(
                label: 'Use my current location',
                task: (_) async {
                  final p = await LocationService.current();
                  if (!mounted) return;
                  update(() {
                    lat = p.latitude;
                    lng = p.longitude;
                  });
                  search();
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final r = await openPage<Json>(
                    context,
                    LocationPicker(latitude: lat, longitude: lng),
                  );
                  if (r != null && mounted) {
                    update(() {
                      lat = number(r['latitude']);
                      lng = number(r['longitude']);
                    });
                    search();
                  }
                },
                icon: const Icon(Icons.place_outlined),
                label: const Text('Choose a search location'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Check a time interval'),
                value: filterTime,
                onChanged: (v) => update(() => filterTime = v),
              ),
              if (filterTime)
                IntervalPicker(
                  onChanged: (s, e) {
                    start = s;
                    end = e;
                  },
                ),
              TextButton(onPressed: reset, child: const Text('Reset filters')),
          FilledButton(onPressed: () {search(); Navigator.pop(context);}, child: const Text('Apply filters')),
        ]));
      }));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    return RefreshIndicator(onRefresh: () async {AppScope.of(context).changed();}, child: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(), children: [
        Padding(padding: const EdgeInsets.fromLTRB(24, 22, 16, 20), child: Row(children: [
          Expanded(child: InkWell(onTap: () async {
            final r = await openPage<Json>(context, LocationPicker(latitude: lat, longitude: lng));
            if (r != null && mounted) {setState(() {lat = number(r['latitude']); lng = number(r['longitude']);}); search();}
          }, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('SEARCH LOCATION', style: t.textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, letterSpacing: 1)),
            const SizedBox(height: 7), Row(children: [PncIcon('pin', size: 18, color: c.primary), const SizedBox(width: 7),
              Expanded(child: Text(area.text.isEmpty ? 'Lahore, Pakistan' : area.text, style: t.textTheme.titleMedium)), const PncIcon('next', size: 14)]),
          ]))),
          IconButton(tooltip: 'Notifications', onPressed: () => openPage<void>(context, const NotificationsPage()), icon: const PncIcon('bell')),
        ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: TextField(controller: area,
          textInputAction: TextInputAction.search, onSubmitted: (_) => search(), decoration: InputDecoration(
            hintText: 'Where are you heading?', prefixIcon: const Padding(padding: EdgeInsets.all(14), child: PncIcon('search')),
            suffixIcon: IconButton(tooltip: 'Search listings', onPressed: search, icon: const PncIcon('next'))))),
        const SizedBox(height: 14),
        Padding(padding: const EdgeInsets.only(left: 24, right: 12), child: Row(children: [
          Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final service in ['all', 'parking', 'charging', 'combined']) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
              label: Text(switch(service) {'all' => 'All spaces', 'parking' => 'Parking', 'charging' => 'EV charging', _ => 'Park + charge'}),
              labelStyle: TextStyle(fontSize: 12, color: type == service ? c.onPrimary : c.onSurface),
              selectedColor: c.primary, backgroundColor: c.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: c.outlineVariant)),
              selected: type == service, onSelected: (_) {setState(() => type = service); search();})),
          ]))), IconButton(tooltip: 'Search filters', onPressed: editFilters, icon: const PncIcon('filter')),
        ])),
        if (searchError != null) Padding(padding: const EdgeInsets.all(24), child: Info(searchError!, warning: true)),
        QueryView(action: 'search', data: {...filters, 'limit': 20, 'offset': page * 20}, builder: (context, value) {
          final rows = records(value);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (map) Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: PncMap(
              center: GeoPoint(lat, lng),
              pins: [for (final row in rows)
                if (GeoPoint.tryFromJson(row) case final GeoPoint point)
                  MapPin(id: '${row['id']}', point: point,
                    label: '${row['title']} · ${listingRate(row)}',
                    onTap: () => openPage<void>(context, ListingPage(id: '${row['id']}'))),
              ],
            )),
            Padding(padding: const EdgeInsets.fromLTRB(24, 16, 16, 12), child: Row(children: [
              Expanded(child: Text(map ? 'Near you' : 'Spaces near you', style: t.textTheme.titleLarge)),
              TextButton.icon(onPressed: () => setState(() => map = !map), icon: PncIcon(map ? 'grid' : 'pin', size: 18, color: c.primary), label: Text(map ? 'List' : 'Map')),
            ])),
            if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: EmptyState(title: 'No spaces found here',
              message: 'Try a wider radius or clear your filters. Only approved, available listings appear in search.', icon: Icons.travel_explore,
              action: OutlinedButton(onPressed: reset, child: const Text('Reset search')))),
            for (final row in rows) Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 14), child: ListingTile(key: ValueKey(row['id']), listing: row)),
            if (page > 0 || rows.length == 20) Padding(padding: const EdgeInsets.all(24), child: Wrap(spacing: 12, children: [
              if (page > 0) OutlinedButton(onPressed: () => setState(() => page--), child: const Text('Previous')),
              if (rows.length == 20) OutlinedButton(onPressed: () => setState(() => page++), child: const Text('Next')),
            ])),
            const Padding(padding: EdgeInsets.fromLTRB(24, 4, 24, 24), child: Text('Prices are shown for each listing’s billing interval.')),
          ]);
        }),
      ]));
  }
}

class ListingTile extends StatelessWidget {
  final Json listing;
  const ListingTile({super.key, required this.listing});
  @override
  Widget build(BuildContext context) => ListingSummaryCard(listing: listing,
    onTap: () => openPage<void>(context, ListingPage(id: '${listing['id']}')));
}
class SavedPage extends StatelessWidget {
  final bool embedded;
  const SavedPage({super.key, this.embedded = false});
  @override
  Widget build(BuildContext context) {
    final body = QueryView(action: 'favourites', builder: (context, value) => PageBody(padding: const EdgeInsets.all(24), children: [
      const PageHeading('Your saved spaces', subtitle: 'Keep the places you want to return to in one place.'),
      if (records(value).isEmpty) const EmptyState(title: 'Save a space for later', message: 'Tap the heart on a space’s details to find it here.', icon: Icons.favorite_outline),
      for (final r in records(value)) ListingTile(listing: r),
    ]));
    return embedded ? body : Scaffold(appBar: AppBar(title: const Text('Saved listings')), body: body);
  }
}

class ListingPage extends StatelessWidget {
  final String id;
  const ListingPage({super.key, required this.id});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Listing details')),
    body: QueryView(action: 'listing', data: {'id': id}, builder: (context, value) {
      final l = object(value), c = AppScope.of(context), t = Theme.of(context);
      final canBook = l['available'] == true && !c.restricted && '${l['owner_id']}' != c.userId;
      return Column(children: [Expanded(child: PageBody(padding: const EdgeInsets.all(24), children: [
        ListingPhoto(listing: l, height: 230),
        Row(children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: ServiceBadge('${l['service_type']}'))),
          IconButton(tooltip: l['saved'] == true ? 'Remove from saved' : 'Save listing', icon: PncIcon('heart', color: l['saved'] == true ? t.colorScheme.primary : null),
            onPressed: () => runCommand(context, 'favourite', {'id': id, 'saved': l['saved'] != true})),
        ]),
        Text('${l['title']}', style: t.textTheme.headlineMedium),
        Text(ratingText(l['rating'], l['review_count']), style: t.textTheme.bodySmall),
        if (l['distance_km'] != null) Text('${number(l['distance_km']).toStringAsFixed(1)} km · straight-line distance', style: t.textTheme.bodySmall),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [PncIcon('pin', size: 18, color: t.colorScheme.primary), const SizedBox(width: 8), Expanded(child: Text('${l['address'] ?? 'Address unavailable'}'))]),
        ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(child: Text('${l['provider_name'] ?? 'P'}'.substring(0,1))),
          title: Text('${l['provider_name'] ?? 'Provider'}'), subtitle: l['available'] == true ? const Text('Verified provider') : null,
          trailing: const PncIcon('next', size: 18), onTap: () => openPage<void>(context, PublicProviderPage(id: '${l['owner_id']}'))),
        for (final resource in records(l['resources'])) Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PncIcon(resource['kind'] == 'charging' ? 'bolt' : 'park', color: t.colorScheme.primary), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(resource['kind'] == 'charging' ? '${resource['connector']} · ${resource['power_kw'] ?? '—'} kW' : '${resource['label'] ?? 'Parking space'}', style: t.textTheme.titleSmall),
            const SizedBox(height: 5), Text('Capacity: ${resource['capacity']} · ${(l['vehicle_types'] as List? ?? []).map(label).join(', ')}', style: t.textTheme.bodySmall),
            for (final opening in records(resource['opening'])) Padding(padding: const EdgeInsets.only(top: 5), child: Text('${weekdays[whole(opening['weekday'])]} · ${minuteText(opening['start_minute'])}–${minuteText(opening['end_minute'])}', style: t.textTheme.bodySmall)),
          ])),
        ]))),
        Text(listingRate(l), style: t.textTheme.titleLarge?.copyWith(color: t.colorScheme.primary, fontWeight: FontWeight.w700)),
        if ('${l['description'] ?? ''}'.isNotEmpty) Text('${l['description']}'),
        if ('${l['access_summary'] ?? ''}'.isNotEmpty) Text('${l['access_summary']}'),
        if (records(l['photos']).isNotEmpty) Wrap(spacing: 12, runSpacing: 12, children: [
          for (final file in records(l['photos'])) OutlinedButton.icon(onPressed: () => openPage<void>(context, FilePage(file: file)), icon: const PncIcon('camera', size: 20), label: const Text('Open photo')),
        ]),
        if ('${l['owner_id']}' != c.userId) TaskButton(label: 'Message provider', outlined: true, task: (_) async {
          final thread = object(await c.api.command('conversation', {'listing_id': id}));
          if (context.mounted) await openPage<void>(context, ChatPage(id: '${thread['id']}'));
        }),
        if (l['available'] != true) const Info('This listing is currently unavailable for new bookings.', warning: true),
        if (c.restricted) const Info('Resolve your booking restriction in Profile before requesting a booking.', warning: true),
        if (records(l['reviews']).isNotEmpty) Text('Provider reviews', style: t.textTheme.titleLarge),
        for (final review in records(l['reviews'])) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('★ ${review['rating']} · ${review['consumer_name'] ?? 'Consumer'}', style: t.textTheme.titleSmall), const SizedBox(height: 8), Text('${review['body']}'), reportButton(context, 'review', '${review['id']}'),
        ]))),
        reportButton(context, 'listing', id),
      ])), ConsumerFooter(child: TaskButton(label: 'Choose date & time', enabled: canBook, task: (_) async {await openPage<void>(context, QuotePage(listing: l));})),
      ]);
    }));
}

class PublicProviderPage extends StatelessWidget {
  final String id;
  const PublicProviderPage({super.key, required this.id});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verified provider')),
    body: QueryView(
      action: 'provider_public',
      data: {'id': id},
      builder: (context, v) {
        final p = object(v);
        return PageBody(
          children: [
            Text(
              '${p['display_name']}',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              '${p['city']} · ${ratingText(p['rating'], p['review_count'])}',
            ),
            for (final l in records(p['listings'])) ListingTile(listing: l),
          ],
        );
      },
    ),
  );
}
