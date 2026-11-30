import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'bookings.dart';
import 'location_picker.dart';

/// Provider Workspace matching Screen 11 of the reference design:
/// Segmented Requests / Active / History tabs + booking cards with bright-lime
/// Approve and soft-grey Decline pills, backed by real provider_bookings RPCs.
class ProviderDashboard extends StatefulWidget {
  const ProviderDashboard({super.key});
  @override
  State<ProviderDashboard> createState() => _ProviderDashboardState();
}

class _ProviderDashboardState extends State<ProviderDashboard> {
  String _tab = 'pending';

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);

    Widget tabButton(String labelText, String value) {
      final active = _tab == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tab = value),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              color: active ? colors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            alignment: Alignment.center,
            child: Text(
              labelText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.labelMedium?.copyWith(
                color: active ? colors.onPrimary : colors.onSurfaceVariant,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    return QueryView(
      action: 'provider_bookings',
      data: {'status': _tab, 'limit': 20, 'offset': 0},
      builder: (context, value) {
        final items = records(value);
        return PageBody(
          children: [
            Text('Provider Workspace', style: t.textTheme.headlineMedium),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: accent.controlTrack,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                children: [
                  tabButton('Requests', 'pending'),
                  tabButton('Active', 'confirmed'),
                  tabButton('History', 'completed'),
                ],
              ),
            ),
            if (items.isEmpty)
              EmptyState(
                title: _tab == 'pending'
                    ? 'No pending requests'
                    : _tab == 'confirmed'
                        ? 'No active bookings'
                        : 'No completed history yet',
                message:
                    'Incoming reservations for your published spaces will appear here.',
                icon: Icons.calendar_today_outlined,
              )
            else
              for (final b in items)
                _ProviderRequestCard(
                  booking: b,
                  onApprove: _tab == 'pending'
                      ? (reqId) async {
                          await c.api.command(
                            'approve_booking',
                            {'id': b['id']},
                            requestId: reqId,
                          );
                          await c.refresh();
                        }
                      : null,
                  onDecline: _tab == 'pending'
                      ? (reqId) async {
                          final reason = await reasonDialog(
                            context,
                            'Decline request',
                            explanation: 'Explain the reason for the guest.',
                          );
                          if (reason == null) return;
                          await c.api.command(
                            'decline_booking',
                            {'id': b['id'], 'reason': reason},
                            requestId: reqId,
                          );
                          await c.refresh();
                        }
                      : null,
                ),
            OutlinedButton.icon(
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('Manage physical resources and availability'),
              onPressed: () => openPage<void>(context, const ResourcesPage()),
            ),
          ],
        );
      },
    );
  }
}

class _ProviderRequestCard extends StatelessWidget {
  final Json booking;
  final Future<void> Function(String requestId)? onApprove;
  final Future<void> Function(String requestId)? onDecline;

  const _ProviderRequestCard({
    required this.booking,
    this.onApprove,
    this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final snap = object(booking['snapshot']);
    final listing = object(snap['listing']);
    final service = '${listing['service_type'] ?? 'parking'}';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            openPage<void>(context, BookingPage(id: '${booking['id']}')),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      service == 'charging'
                          ? Icons.bolt_rounded
                          : Icons.directions_car_rounded,
                      size: 19,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Booking #${identifier(booking['id'])}',
                          style: t.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          label(service),
                          style: t.textTheme.bodySmall?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                        Text(
                          '${bookingDate(booking['starts_at'])} · ${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])}',
                          style: t.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          money(booking['amount_minor']),
                          style: t.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (onApprove != null && onDecline != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Theme(
                        data: t.copyWith(
                          filledButtonTheme: FilledButtonThemeData(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 44),
                              backgroundColor: accent.lime,
                              foregroundColor: accent.onLime,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                          ),
                        ),
                        child: TaskButton(
                          label: 'Approve',
                          task: onApprove!,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Theme(
                        data: t.copyWith(
                          outlinedButtonTheme: OutlinedButtonThemeData(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 44),
                              backgroundColor: accent.controlTrack,
                              foregroundColor: colors.onSurface,
                              side: BorderSide.none,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                          ),
                        ),
                        child: TaskButton(
                          label: 'Decline',
                          outlined: true,
                          task: onDecline!,
                        ),
                      ),
                    ),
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

class ProviderListingsPage extends StatelessWidget {
  const ProviderListingsPage({super.key});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageHeading(
              'Your spaces',
              subtitle: 'Create a listing or manage the places you offer.',
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Create listing'),
                  onPressed: () =>
                      openPage<void>(context, const ListingEditor()),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Physical resources'),
                  onPressed: () =>
                      openPage<void>(context, const ResourcesPage()),
                ),
              ],
            ),
          ],
        ),
      ),
      Expanded(
        child: PagedRecords(
          action: 'provider_listings',
          emptyTitle: 'Offer your first space',
          empty: 'Create a physical parking or charging resource, then submit a listing for review.',
          emptyIcon: Icons.storefront_outlined,
          tile: (context, l) {
            final revisions = records(l['revisions']);
            final r = revisions.isEmpty ? <String, dynamic>{} : revisions.first;
            return Card(
              child: ListTile(
                title: Text('${r['title'] ?? 'Listing draft'}'),
                subtitle: Text(
                  '${l['archived'] == true
                      ? 'Archived'
                      : l['active'] == true
                      ? 'Published'
                      : 'Paused'} · latest revision ${stateText('${r['status']}')}',
                ),
                onTap: () =>
                    openPage<void>(context, ProviderListingPage(listing: l)),
              ),
            );
          },
        ),
      ),
    ],
  );
}

class ProviderListingPage extends StatelessWidget {
  final Json listing;
  const ProviderListingPage({super.key, required this.listing});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Listing management')),
      body: QueryView(
        action: 'provider_listings',
        data: {'listing_id': listing['id']},
        builder: (context, value) {
          final found = records(value).where((l) => l['id'] == listing['id']);
          final l = found.isEmpty ? listing : found.first;
          final revisions = records(l['revisions']);
          return PageBody(
            children: [
              Info(
                l['archived'] == true
                    ? 'This listing is archived.'
                    : l['active'] == true
                    ? 'The approved revision is published. New edits are reviewed separately.'
                    : 'The listing is paused or awaiting an approved revision.',
              ),
              if (l['archived'] != true) ...[
                OutlinedButton(
                  onPressed: () => openPage<void>(
                    context,
                    ListingEditor(
                      listing: l,
                      revision: revisions.isEmpty ? const {} : revisions.first,
                    ),
                  ),
                  child: const Text('Create a new revision'),
                ),
                TaskButton(
                  label: l['active'] == true
                      ? 'Pause listing'
                      : 'Publish approved listing',
                  task: (id) async {
                    await c.api.command('listing_visibility', {
                      'id': l['id'],
                      'active': l['active'] != true,
                    }, requestId: id);
                    c.changed();
                  },
                ),
                TaskButton(
                  label: 'Archive listing',
                  destructive: true,
                  task: (id) async {
                    if (!await confirmDialog(
                      context,
                      'Archive this listing?',
                      'Existing bookings remain valid. This listing cannot be published again.',
                    ))
                      return;
                    await c.api.command('listing_visibility', {
                      'id': l['id'],
                      'active': false,
                      'archive': true,
                    }, requestId: id);
                    c.changed();
                  },
                ),
              ],
              for (final r in revisions)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Version ${r['version']} · ${r['title']}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        StatusPill(r['status']),
                        Facts({
                          'Address': r['address'],
                          'Description': r['description'],
                          'Service': label(r['service_type']),
                          'Price':
                              '${money(r['rate_minor'])} / ${r['unit_minutes']} minutes',
                          'Reviewer feedback': r['feedback'],
                        }),
                        EvidencePanel(
                          type: 'listing',
                          id: '${r['id']}',
                          files: records(r['files']),
                          categories: const ['photo'],
                          editable: [
                            'draft',
                            'changes_requested',
                            'rejected',
                          ].contains(r['status']),
                        ),
                        if ([
                          'draft',
                          'changes_requested',
                          'rejected',
                        ].contains(r['status']))
                          TaskButton(
                            label: 'Submit this revision for review',
                            task: (id) async {
                              await c.api.command('submit_listing', {
                                'id': r['id'],
                              }, requestId: id);
                              c.changed();
                            },
                          ),
                      ],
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

class ListingEditor extends StatefulWidget {
  final Json listing, revision;
  const ListingEditor({
    super.key,
    this.listing = const {},
    this.revision = const {},
  });
  @override
  State<ListingEditor> createState() => _ListingEditorState();
}

class _ListingEditorState extends State<ListingEditor> {
  late TextEditingController title, description, address, access, rate;
  String type = 'parking';
  int unit = 60;
  double lat = 31.5204, lng = 74.3587;
  final selected = <String>{}, vehicles = <String>{'car'};
  @override
  void initState() {
    super.initState();
    final r = widget.revision;
    title = TextEditingController(text: '${r['title'] ?? ''}');
    description = TextEditingController(text: '${r['description'] ?? ''}');
    address = TextEditingController(text: '${r['address'] ?? ''}');
    access = TextEditingController(text: '${r['access_instructions'] ?? ''}');
    rate = TextEditingController(
      text: r['rate_minor'] == null ? '' : decimalInput(r['rate_minor']),
    );
    type = '${r['service_type'] ?? 'parking'}';
    unit = r['unit_minutes'] == null ? 60 : whole(r['unit_minutes']);
    lat = r['latitude'] == null ? lat : number(r['latitude']);
    lng = r['longitude'] == null ? lng : number(r['longitude']);
    selected.addAll((r['resource_ids'] as List? ?? []).map((x) => '$x'));
    if (r['vehicle_types'] is List) {
      vehicles.clear();
      vehicles.addAll((r['vehicle_types'] as List).map((x) => '$x'));
    }
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    address.dispose();
    access.dispose();
    rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Listing revision')),
      body: PageBody(
        children: [
          const Info(
            'Each save creates a new draft revision. Add current photos and submit it for administrator approval.',
          ),
          TextField(
            controller: title,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Listing title'),
          ),
          TextField(
            controller: description,
            maxLines: 4,
            maxLength: 4000,
            decoration: const InputDecoration(labelText: 'Description'),
          ),
          DropdownButtonFormField<String>(
            initialValue: type,
            decoration: const InputDecoration(labelText: 'Service type'),
            items: ['parking', 'charging', 'combined']
                .map((x) => DropdownMenuItem(value: x, child: Text(label(x))))
                .toList(),
            onChanged: (v) => setState(() {
              type = v!;
              selected.clear();
            }),
          ),
          QueryView(
            action: 'resources',
            data: const {'limit': 50},
            builder: (context, value) {
              final resources = records(value)
                  .where(
                    (r) =>
                        r['active'] == true &&
                        (type == 'combined' || r['kind'] == type),
                  )
                  .toList();
              return Column(
                children: [
                  if (resources.isEmpty)
                    const Info('Create a matching physical resource first.'),
                  OutlinedButton(
                    onPressed: () =>
                        openPage<void>(context, const ResourcesPage()),
                    child: const Text('Manage resources'),
                  ),
                  for (final r in resources)
                    CheckboxListTile(
                      title: Text('${r['label']} · ${label(r['kind'])}'),
                      subtitle: Text(
                        'Capacity ${r['capacity']} · ${r['connector'] ?? ''}',
                      ),
                      value: selected.contains('${r['id']}'),
                      onChanged: (v) => setState(() {
                        if (v == true)
                          selected.add('${r['id']}');
                        else
                          selected.remove('${r['id']}');
                      }),
                    ),
                ],
              );
            },
          ),
          TextField(
            controller: address,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Full address'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.place_outlined),
            label: Text(
              'Pin location · ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
            ),
            onPressed: () async {
              final p = await openPage<Json>(
                context,
                LocationPicker(latitude: lat, longitude: lng),
              );
              if (p != null)
                setState(() {
                  lat = number(p['latitude']);
                  lng = number(p['longitude']);
                });
            },
          ),
          TextField(
            controller: access,
            maxLines: 3,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Access instructions'),
          ),
          Text(
            'Suitable vehicle categories',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Wrap(
            spacing: 8,
            children: vehicleCategories
                .map(
                  (x) => FilterChip(
                    label: Text(label(x)),
                    selected: vehicles.contains(x),
                    onSelected: (v) => setState(() {
                      if (v)
                        vehicles.add(x);
                      else
                        vehicles.remove(x);
                    }),
                  ),
                )
                .toList(),
          ),
          TextField(
            controller: rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Time-based rate · PKR',
            ),
          ),
          DropdownButtonFormField<int>(
            initialValue: unit,
            decoration: const InputDecoration(labelText: 'Pricing unit'),
            items: [15, 30, 60, 120, 1440]
                .map(
                  (x) => DropdownMenuItem(value: x, child: Text('$x minutes')),
                )
                .toList(),
            onChanged: (v) => unit = v!,
          ),
          const Info(
            'Charging is priced by booked time. Energy metering and remote charger control are outside this service.',
          ),
          TaskButton(
            label: 'Save draft revision',
            task: (id) async {
              if (title.text.trim().isEmpty ||
                  description.text.trim().isEmpty ||
                  address.text.trim().isEmpty)
                throw const FormatException(
                  'Enter a title, description and full address.',
                );
              if (selected.isEmpty || vehicles.isEmpty)
                throw const FormatException(
                  'Choose a physical resource and suitable vehicle category.',
                );
              if (minorFromInput(rate.text) <= 0)
                throw const FormatException('Enter a price greater than zero.');
              final data = {
                'title': title.text.trim(),
                'description': description.text.trim(),
                'address': address.text.trim(),
                'access_instructions': access.text.trim(),
                'service_type': type,
                'latitude': lat,
                'longitude': lng,
                'vehicle_types': vehicles.toList(),
                'resource_ids': selected.toList(),
                'rate_minor': minorFromInput(rate.text),
                'unit_minutes': unit,
                if (widget.listing['id'] != null) 'id': widget.listing['id'],
              };
              final result = object(
                await c.api.command('save_listing', data, requestId: id),
              );
              c.changed();
              if (context.mounted) {
                Navigator.pop(context);
                await openPage<void>(
                  context,
                  ProviderListingPage(listing: {'id': result['id']}),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

class ResourcesPage extends StatelessWidget {
  const ResourcesPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Physical resources'),
      actions: [
        IconButton(
          tooltip: 'Create resource',
          icon: const Icon(Icons.add),
          onPressed: () => openPage<void>(context, const ResourceEditor()),
        ),
      ],
    ),
    body: PagedRecords(
      action: 'resources',
      emptyTitle: 'Add your physical resources',
      empty: 'Create a parking bay or charging point and set its capacity and opening hours.',
      emptyIcon: Icons.inventory_2_outlined,
      emptyAction: FilledButton.icon(
        onPressed: () => openPage<void>(context, const ResourceEditor()),
        icon: const Icon(Icons.add),
        label: const Text('Add a resource'),
      ),
      tile: (context, r) => Card(
        child: ListTile(
          title: Text('${r['label']}'),
          subtitle: Text(
            '${label(r['kind'])} · capacity ${r['capacity']}\n${r['connector'] ?? ''}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openPage<void>(context, ResourcePage(resource: r)),
        ),
      ),
    ),
  );
}

class ResourceEditor extends StatefulWidget {
  final Json resource;
  const ResourceEditor({super.key, this.resource = const {}});
  @override
  State<ResourceEditor> createState() => _ResourceEditorState();
}

class _ResourceEditorState extends State<ResourceEditor> {
  late TextEditingController name, capacity, power;
  String kind = 'parking', connector = connectors.first;
  List<Json> opening = [];
  @override
  void initState() {
    super.initState();
    final r = widget.resource;
    name = TextEditingController(text: '${r['label'] ?? ''}');
    capacity = TextEditingController(text: '${r['capacity'] ?? 1}');
    power = TextEditingController(text: '${r['power_kw'] ?? ''}');
    kind = '${r['kind'] ?? 'parking'}';
    connector = '${r['connector'] ?? connectors.first}';
    opening = records(r['opening']);
  }

  @override
  void dispose() {
    name.dispose();
    capacity.dispose();
    power.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Physical resource details')),
      body: PageBody(
        children: [
          if (widget.resource.isNotEmpty)
            const Info(
              'Material edits require fresh listing approval. Existing reservations must be resolved before material resource edits.',
            ),
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Resource label'),
          ),
          DropdownButtonFormField<String>(
            initialValue: kind,
            decoration: const InputDecoration(labelText: 'Resource type'),
            items: ['parking', 'charging']
                .map((x) => DropdownMenuItem(value: x, child: Text(label(x))))
                .toList(),
            onChanged: widget.resource.isNotEmpty
                ? null
                : (v) => setState(() => kind = v!),
          ),
          TextField(
            controller: capacity,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Physical capacity'),
          ),
          if (kind == 'charging') ...[
            DropdownButtonFormField<String>(
              initialValue: connector,
              decoration: const InputDecoration(labelText: 'Connector'),
              items: connectors
                  .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                  .toList(),
              onChanged: (v) => connector = v!,
            ),
            TextField(
              controller: power,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Rated power · kW'),
            ),
          ],
          ScheduleEditor(initial: opening, onChanged: (v) => opening = v),
          TaskButton(
            label: 'Save resource',
            task: (id) async {
              if (name.text.trim().isEmpty)
                throw const FormatException('Enter a resource label.');
              if ((int.tryParse(capacity.text) ?? 0) < 1)
                throw const FormatException(
                  'Enter a capacity of at least one.',
                );
              if (opening.isEmpty)
                throw const FormatException(
                  'Add your opening hours before saving.',
                );
              await c.api.command('save_resource', {
                if (widget.resource['id'] != null) 'id': widget.resource['id'],
                'label': name.text.trim(),
                'kind': kind,
                'capacity': int.tryParse(capacity.text),
                'connector': kind == 'charging' ? connector : null,
                'power_kw': kind == 'charging'
                    ? double.tryParse(power.text)
                    : null,
                'opening': opening,
              }, requestId: id);
              c.changed();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

class ScheduleEditor extends StatefulWidget {
  final List<Json> initial;
  final void Function(List<Json>) onChanged;
  const ScheduleEditor({
    super.key,
    this.initial = const [],
    required this.onChanged,
  });
  @override
  State<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<ScheduleEditor> {
  late List<Json> entries;
  int day = 1;
  @override
  void initState() {
    super.initState();
    entries = widget.initial.map((r) => {...r}).toList();
  }

  void emit() {
    widget.onChanged(entries.map((r) => {...r}).toList());
  }

  Future<void> add() async {
    final a = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
    );
    if (a == null || !mounted) return;
    final b = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 20, minute: 0),
    );
    if (b == null || !mounted) return;
    final start = a.hour * 60 + a.minute,
        end = (b.hour == 0 && b.minute == 0) ? 1440 : b.hour * 60 + b.minute;
    if (end <= start) {
      AppScope.of(context)
          .tell('End must follow start. Split overnight hours into two days.');
      return;
    }
    setState(() {
      entries.add({'weekday': day, 'start_minute': start, 'end_minute': end});
      emit();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Weekly opening hours · Pakistan time',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      for (var i = 0; i < entries.length; i++)
        ListTile(
          title: Text(
            '${weekdays[whole(entries[i]['weekday'])]} · ${minuteText(entries[i]['start_minute'])}–${minuteText(entries[i]['end_minute'])}',
          ),
          trailing: IconButton(
            tooltip: 'Remove opening interval',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => setState(() {
              entries.removeAt(i);
              emit();
            }),
          ),
        ),
      DropdownButtonFormField<int>(
        initialValue: day,
        decoration: const InputDecoration(
          labelText: 'Weekday for new interval',
        ),
        items: List.generate(
          7,
          (i) => DropdownMenuItem(value: i, child: Text(weekdays[i])),
        ),
        onChanged: (v) => day = v!,
      ),
      OutlinedButton.icon(
        icon: const Icon(Icons.add),
        onPressed: add,
        label: const Text('Add opening interval'),
      ),
      OutlinedButton(
        onPressed: () => setState(() {
          entries.add({'weekday': day, 'start_minute': 0, 'end_minute': 1440});
          emit();
        }),
        child: const Text('Open this day for 24 hours'),
      ),
      const Text(
        'Days without intervals are closed. Use separate intervals for breaks. Choose 00:00 as the end to close at midnight.',
      ),
    ],
  );
}

class ResourcePage extends StatefulWidget {
  final Json resource;
  const ResourcePage({super.key, required this.resource});
  @override
  State<ResourcePage> createState() => _ResourcePageState();
}

class _ResourcePageState extends State<ResourcePage> {
  List<Json>? opening;
  DateTime? start, end;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.resource['label']}')),
      body: QueryView(
        action: 'resources',
        data: {'id': widget.resource['id']},
        builder: (context, value) {
          final rows = records(value)
              .where((r) => r['id'] == widget.resource['id']);
          final r = rows.isEmpty ? widget.resource : rows.first;
          return PageBody(
            children: [
              Facts({
                'Type': label(r['kind']),
                'Capacity': r['capacity'],
                'Connector': r['connector'],
                'Power': '${r['power_kw'] ?? '—'} kW',
              }),
              OutlinedButton(
                onPressed: () =>
                    openPage<void>(context, ResourceEditor(resource: r)),
                child: const Text('Edit material details'),
              ),
              ScheduleEditor(
                key: ValueKey('${r['id']}-${r['opening']}'),
                initial: records(r['opening']),
                onChanged: (v) => opening = v,
              ),
              TaskButton(
                label: 'Save weekly availability',
                task: (id) async {
                  await c.api.command('save_availability', {
                    'id': r['id'],
                    'opening': opening ?? r['opening'],
                  }, requestId: id);
                  c.changed();
                },
              ),
              Text(
                'Temporary closures',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final b in records(r['blackouts']))
                ListTile(
                  title: Text('${b['reason']}'),
                  subtitle: Text(
                    '${dateTimeText(b['starts_at'])} – ${dateTimeText(b['ends_at'])}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove blackout',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () =>
                        runCommand(context, 'remove_blackout', {'id': b['id']}),
                  ),
                ),
              IntervalPicker(
                onChanged: (s, e) {
                  start = s;
                  end = e;
                },
              ),
              TaskButton(
                label: 'Block this interval',
                task: (id) async {
                  if (start == null || end == null || !end!.isAfter(start!))
                    throw const FormatException(
                      'Choose a valid closure interval.',
                    );
                  final reason = await reasonDialog(
                    context,
                    'Temporary closure',
                    minimum: 3,
                  );
                  if (reason == null) return;
                  await c.api.command('add_blackout', {
                    'resource_id': r['id'],
                    'starts_at': start?.toIso8601String(),
                    'ends_at': end?.toIso8601String(),
                    'reason': reason,
                  }, requestId: id);
                  c.changed();
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class EarningsPage extends StatefulWidget {
  const EarningsPage({super.key});
  @override
  State<EarningsPage> createState() => _EarningsPageState();
}

class _EarningsPageState extends State<EarningsPage> {
  int page = 0;
  @override
  Widget build(BuildContext context) => QueryView(
    action: 'earnings',
    data: {'limit': 20, 'offset': page * 20},
    builder: (context, value) {
      final e = object(value);
      return PageBody(
        children: [
          const PageHeading(
            'Your earnings',
            subtitle: 'Verified service payments and confirmed settlements.',
          ),
          StatGrid({
            'Gross earnings': money(e['gross_minor']),
            'Platform fees': money(e['fee_minor']),
            'Net earnings': money(e['net_minor']),
            'Settled amount': money(e['settled_minor']),
            'Awaiting settlement': money(
              whole(e['net_minor']) - whole(e['settled_minor']),
            ),
          }),
          const Info(
            'Earnings are created from verified service payments. Actual transfers are shown only when verified against the approved merchant settlement arrangement.',
          ),
          if (records(e['entries']).isEmpty)
            const EmptyState(
              title: 'No earnings recorded yet',
              message: 'Your earnings appear after a completed service receives a verified payment.',
              icon: Icons.account_balance_wallet_outlined,
            ),
          for (final p in records(e['entries']))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Facts({
                  'Booking': identifier(p['booking_id']),
                  'Gross': money(p['gross_minor']),
                  'Fee': money(p['fee_minor']),
                  'Net': money(p['net_minor']),
                  'State': p['reversed'] == true
                      ? 'Reversed'
                      : 'Verified earned',
                  'Recorded': dateTimeText(p['created_at']),
                  'Payment provider': p['payment_provider'],
                  'Payment reference': p['payment_reference'],
                  'Payment status': p['payment_status'],
                  'Environment': p['environment'],
                }),
              ),
            ),
          Wrap(
            spacing: 12,
            children: [
              if (page > 0)
                OutlinedButton(
                  onPressed: () => setState(() => page--),
                  child: const Text('Previous earnings'),
                ),
              if (records(e['entries']).length == 20)
                OutlinedButton(
                  onPressed: () => setState(() => page++),
                  child: const Text('Next earnings'),
                ),
            ],
          ),
          Text(
            'Settlement history',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (records(e['settlements']).isEmpty)
            const Text('No confirmed settlements yet.'),
          for (final s in records(e['settlements']))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Facts({
                  'Reference': s['gateway_reference'],
                  'Amount': money(s['amount_minor']),
                  'Status': stateText('${s['status']}'),
                  'Recorded': dateTimeText(s['created_at']),
                }),
              ),
            ),
          TaskButton(
            label: 'Save earnings statement',
            task: (_) async {
              final all = await AppScope.of(context).api
                  .read('earnings_export');
              await saveJson('Park_N_Charge_Earnings.json', all);
            },
          ),
        ],
      );
    },
  );
}
