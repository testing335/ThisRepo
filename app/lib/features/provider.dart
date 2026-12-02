import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'bookings.dart';
import 'location_picker.dart';
import 'messages.dart';

/// Provider PDF Page 3 — Provider Home (Dashboard):
/// - Top bar: Consumer | Provider switcher pill + Notification bell + 3-pill menu
/// - Greeting: "Verified Provider · Lahore" / "Welcome, <Name>"
/// - 3 stat cards: Pending, Today bookings, Net verified earnings
/// - Highlighted emerald "ACTION NEEDED · #PNC-XXXX" card with "Review →"
/// - "My listings" with "+ New listing", Active / Under review badges, and
///   inline "Schedule · Pause" / "Edit draft" actions.
class ProviderDashboard extends StatefulWidget {
  final VoidCallback? onOpenMenu;
  const ProviderDashboard({super.key, this.onOpenMenu});
  @override
  State<ProviderDashboard> createState() => _ProviderDashboardState();
}

class _ProviderDashboardState extends State<ProviderDashboard> {
  Future<List<dynamic>>? _dashboardFuture;
  int _rev = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = AppScope.of(context);
    if (_rev != c.revision) {
      _rev = c.revision;
      _dashboardFuture = Future.wait<dynamic>([
        c.api.read('provider_bookings', {
          'status': 'all',
          'limit': 30,
          'offset': 0,
        }),
        c.api.read('provider_listings', {'limit': 20, 'offset': 0}),
        c.api.read('earnings', {'limit': 10, 'offset': 0}),
        c.api.read('provider_dashboard').catchError((_) => const <String, dynamic>{}),
      ]);
    }
  }

  String _compactPkr(dynamic minor) {
    final major = whole(minor) / 100.0;
    if (major >= 1000) {
      return 'Rs ${(major / 1000).toStringAsFixed(1)}k';
    }
    return pkrShort(minor);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final displayName =
        shortDisplayName('${c.profile['display_name'] ?? 'Provider'}');
    final city = '${c.profile['city'] ?? 'Lahore'}';

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // Top bar matching Provider PDF Page 3
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 16, 4),
            child: Row(
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: dark ? const Color(0xFF101827) : accent.controlTrack,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: accent.hairline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            key: const ValueKey('switch-to-consumer'),
                            onTap: () => c.setWorkspace('consumer'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              child: Text(
                                'Consumer',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: PncPalette.emerald,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Text(
                              'Provider',
                              style: TextStyle(
                                color: PncPalette.emeraldOnBright,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
                if (widget.onOpenMenu != null) ...[
                  const SizedBox(width: 8),
                  PncPillMenuButton(onPressed: widget.onOpenMenu!),
                ],
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<dynamic>>(
              future: _dashboardFuture,
              builder: (context, state) {
                if (state.connectionState == ConnectionState.waiting &&
                    !state.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state.hasError) {
                  return PageBody(
                    children: [
                      Info(friendlyError(state.error!), warning: true),
                      FilledButton.icon(
                        onPressed: () => c.changed(),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry'),
                      ),
                    ],
                  );
                }

                final allBookings = records(state.data?[0]);
                final nowUtc = DateTime.now().toUtc();
                final pending = allBookings.where((b) {
                  if (b['status'] != 'pending') return false;
                  final exp = DateTime.tryParse('${b['expires_at'] ?? ''}');
                  return exp == null || exp.isAfter(nowUtc);
                }).toList();
                final listings = records(state.data?[1]);
                final earnings = object(state.data?[2]);
                final dash = object(state.data != null && state.data!.length > 3
                    ? state.data![3]
                    : null);
                final hasDashCounts = dash.containsKey('pending');
                final pendingCount =
                    hasDashCounts ? whole(dash['pending']) : pending.length;
                final activeCount = hasDashCounts
                    ? whole(dash['confirmed']) +
                        whole(dash['checked_in']) +
                        whole(dash['in_progress']) +
                        whole(dash['completion_pending'])
                    : allBookings
                        .where(
                          (b) => [
                            'confirmed',
                            'checked_in',
                            'in_progress',
                            'completion_pending',
                          ].contains(b['status']),
                        )
                        .length;
                final suspended =
                    c.providerSuspended || dash['suspended'] == true;
                final latestPending = pending.isNotEmpty ? pending.first : null;
                final confirmedMinor = earnings.containsKey('confirmed_by_both_minor')
                    ? earnings['confirmed_by_both_minor']
                    : earnings['net_minor'];

                return RefreshIndicator(
                  onRefresh: () async => c.changed(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                    children: [
                      if (suspended) ...[
                        const Info(
                          'Provider privileges are currently suspended. New listings and approvals are disabled; you retain read-only access to existing reservations and direct payment history.',
                          warning: true,
                        ),
                        const SizedBox(height: 12),
                      ],
                      Text(
                        '${suspended ? 'Suspended Provider' : 'Verified Provider'} · $city',
                        style: t.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Welcome, $displayName',
                        style: t.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 3 KPI Stat Cards (server aggregate counts #22)
                      Row(
                        children: [
                          Expanded(
                            child: _KpiStatCard(
                              title: 'Pending',
                              value: '$pendingCount',
                              subtitle: pendingCount == 0 ? 'all clear' : 'action due',
                              highlightBorder: pendingCount > 0,
                              valueColor: pendingCount > 0
                                  ? PncPalette.chargingLime
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _KpiStatCard(
                              title: 'Active',
                              value: '$activeCount',
                              subtitle: 'bookings',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _KpiStatCard(
                              title: 'Confirmed',
                              value: _compactPkr(confirmedMinor),
                              subtitle: 'by both',
                              valueColor: dark
                                  ? PncPalette.emeraldBright
                                  : PncPalette.emeraldDeep,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // ACTION NEEDED Banner (Provider PDF Page 3)
                      if (latestPending != null) ...[
                        Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: dark
                                ? PncPalette.emeraldSoftDark
                                : PncPalette.emeraldSoftLight,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: PncPalette.emerald,
                              width: 1.3,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'ACTION NEEDED · ${bookingCode(latestPending['id'])}',
                                      style: t.textTheme.labelSmall?.copyWith(
                                        color: dark
                                            ? PncPalette.chargingLime
                                            : PncPalette.emeraldDeep,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${shortDisplayName('${latestPending['consumer_name'] ?? 'Consumer'}')} · ${label(object(object(latestPending['snapshot'])['listing'])['service_type'])}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${bookingClock(latestPending['starts_at'])}–${bookingClock(latestPending['ends_at'])} · ${pkrShort(latestPending['amount_minor'])}',
                                      style: t.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              FilledButton(
                                key: const ValueKey('provider-review-action'),
                                onPressed: () => openPage<void>(
                                  context,
                                  BookingPage(id: '${latestPending['id']}'),
                                ),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text('Review →'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                      // My listings section
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'My listings',
                            style: t.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextButton(
                            onPressed: () => openPage<void>(
                              context,
                              const ListingEditor(),
                            ),
                            child: Text(
                              '+ New listing',
                              style: t.textTheme.labelLarge?.copyWith(
                                color: dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (listings.isEmpty)
                        EmptyState(
                          title: 'Offer your first space',
                          message:
                              'Create a physical parking bay or EV charger, then submit a listing for admin review.',
                          icon: Icons.storefront_outlined,
                          action: FilledButton.icon(
                            onPressed: () => openPage<void>(
                              context,
                              const ListingEditor(),
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Create listing'),
                          ),
                        )
                      else
                        for (final l in listings) ...[
                          _ProviderListingHomeCard(
                            listing: l,
                            onSchedule: () => openPage<void>(
                              context,
                              const ResourcesPage(),
                            ),
                            onTogglePause: () async {
                              await runCommand(context, 'listing_visibility', {
                                'id': l['id'],
                                'active': l['active'] != true,
                              });
                            },
                            onOpen: () => openPage<void>(
                              context,
                              ProviderListingPage(listing: l),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.schedule_rounded, size: 19),
                        label: const Text('Manage availability & blackouts'),
                        onPressed: () => openPage<void>(
                          context,
                          const ResourcesPage(),
                        ),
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

class _KpiStatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final bool highlightBorder;
  final Color? valueColor;

  const _KpiStatCard({
    required this.title,
    required this.value,
    required this.subtitle,
    this.highlightBorder = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlightBorder ? PncPalette.emerald : accent.hairline,
          width: highlightBorder ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.textTheme.labelSmall),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor ?? t.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(subtitle, style: t.textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _ProviderListingHomeCard extends StatelessWidget {
  final Json listing;
  final VoidCallback onSchedule;
  final VoidCallback onTogglePause;
  final VoidCallback onOpen;

  const _ProviderListingHomeCard({
    required this.listing,
    required this.onSchedule,
    required this.onTogglePause,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final revisions = records(listing['revisions']);
    final r = revisions.isEmpty ? <String, dynamic>{} : revisions.first;
    final active = listing['active'] == true && listing['archived'] != true;
    final statusText = listing['archived'] == true
        ? 'Archived'
        : active
            ? 'Active'
            : stateText('${r['status'] ?? 'draft'}');
    final tone = active
        ? PncTone.green
        : r['status'] == 'pending'
            ? PncTone.amber
            : PncTone.neutral;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${r['title'] ?? 'Listing draft'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${label(r['service_type'])} · ${r['address'] ?? 'Lahore'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PncBadgePill(statusText, tone: tone),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: accent.hairline),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r['rate_minor'] != null
                          ? listingRate(r)
                          : 'Set PKR rate',
                      style: t.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: t.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (active) ...[
                    GestureDetector(
                      onTap: onSchedule,
                      child: const Text(
                        'Schedule',
                        style: TextStyle(
                          color: PncPalette.parkingBlueLight,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Text(' · ', style: TextStyle(fontSize: 12.5)),
                    GestureDetector(
                      onTap: onTogglePause,
                      child: const Text(
                        'Pause',
                        style: TextStyle(
                          color: PncPalette.parkingBlueLight,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ] else
                    Text(
                      'Edit draft',
                      style: t.textTheme.labelMedium?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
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
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'My listings',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New listing'),
              onPressed: () => openPage<void>(context, const ListingEditor()),
            ),
          ],
        ),
      ),
      Expanded(
        child: PagedRecords(
          action: 'provider_listings',
          emptyTitle: 'Offer your first space',
          empty:
              'Create a physical parking or charging resource, then submit a listing for review.',
          emptyIcon: Icons.storefront_outlined,
          tile: (context, l) => _ProviderListingHomeCard(
            listing: l,
            onSchedule: () => openPage<void>(context, const ResourcesPage()),
            onTogglePause: () async {
              await runCommand(context, 'listing_visibility', {
                'id': l['id'],
                'active': l['active'] != true,
              });
            },
            onOpen: () =>
                openPage<void>(context, ProviderListingPage(listing: l)),
          ),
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
                    ? 'This listing is archived. Existing bookings remain valid (FR-22).'
                    : l['active'] == true
                        ? 'Approved revision is live. Material edits create a new revision for review (FR-21).'
                        : 'Paused or awaiting administrator approval before going live (FR-19).',
              ),
              if (l['archived'] != true) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => openPage<void>(
                    context,
                    ListingEditor(
                      listing: l,
                      revision: revisions.isEmpty ? const {} : revisions.first,
                    ),
                  ),
                  label: const Text('Configure new revision'),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TaskButton(
                        label: l['active'] == true ? 'Pause listing' : 'Publish',
                        outlined: true,
                        task: (id) async {
                          await c.api.command('listing_visibility', {
                            'id': l['id'],
                            'active': l['active'] != true,
                          }, requestId: id);
                          c.changed();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TaskButton(
                        label: 'Archive',
                        outlined: true,
                        destructive: true,
                        task: (id) async {
                          if (!await confirmDialog(
                            context,
                            'Archive this listing?',
                            'Existing bookings remain valid. This listing cannot be published again.',
                          )) {
                            return;
                          }
                          await c.api.command('listing_visibility', {
                            'id': l['id'],
                            'active': false,
                            'archive': true,
                          }, requestId: id);
                          c.changed();
                        },
                      ),
                    ),
                  ],
                ),
              ],
              for (final r in revisions)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Revision v${r['version']} · ${r['title']}',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            PncBadgePill(stateText('${r['status']}')),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Facts({
                          'Address': r['address'],
                          'Service': label(r['service_type']),
                          'Price':
                              '${pkrShort(r['rate_minor'])} / ${r['unit_minutes']} min',
                          'Access': r['access_instructions'],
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
                        ].contains(r['status'])) ...[
                          const SizedBox(height: 10),
                          TaskButton(
                            label: 'Submit listing for admin review',
                            task: (id) async {
                              await c.api.command('submit_listing', {
                                'id': r['id'],
                              }, requestId: id);
                              c.changed();
                            },
                          ),
                        ],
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

/// Provider PDF Page 4 — Configure listing & Time-based pricing (PKR):
/// - Header: Configure listing, Revision subtitle, Draft blue pill
/// - LISTING TYPE (FR-15) 3-way buttons: Parking | Charging | Parking + Charging
/// - Form card: title, address + MapLibre pin picker, description, physical resources, access & vehicle suitability
/// - Green-bordered Time-based pricing (PKR) card with Per hour pill
/// - Sticky emerald CTA: "Submit listing for admin review"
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
  String type = 'combined';
  int unit = 60;
  double lat = 31.5100, lng = 74.3450;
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
    type = '${r['service_type'] ?? 'combined'}';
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
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final nextVersion =
        widget.revision['version'] == null ? 1 : whole(widget.revision['version']) + 1;

    Widget typeButton(String id, String text) {
      final active = type == id;
      return Expanded(
        child: Material(
          color: active
              ? (dark ? PncPalette.emerald : PncPalette.ink)
              : t.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: active ? BorderSide.none : BorderSide(color: accent.hairline),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() {
              type = id;
              selected.clear();
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              child: Text(
                text,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active
                      ? (dark ? PncPalette.emeraldOnBright : Colors.white)
                      : t.colorScheme.onSurface,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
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
                          'Configure listing',
                          style: t.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Revision v$nextVersion · Requires admin review',
                          style: t.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const PncBadgePill('Draft', tone: PncTone.blue),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  Text(
                    'LISTING TYPE (FR-15)',
                    style: t.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      typeButton('parking', 'Parking'),
                      const SizedBox(width: 8),
                      typeButton('charging', 'Charging'),
                      const SizedBox(width: 8),
                      typeButton('combined', 'Parking + Charging'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Form Details Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: title,
                            maxLength: 100,
                            decoration: const InputDecoration(
                              labelText: 'Listing title',
                              hintText: 'e.g. Gulberg Hub',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: address,
                            maxLength: 500,
                            decoration: const InputDecoration(
                              labelText: 'Full address',
                              hintText: 'Main Blvd, Gulberg III, Lahore',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.map_outlined, size: 18),
                            label: Text(
                              'Pin on MapLibre · ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                            ),
                            onPressed: () async {
                              final p = await openPage<Json>(
                                context,
                                LocationPicker(latitude: lat, longitude: lng),
                              );
                              if (p != null) {
                                setState(() {
                                  lat = number(p['latitude']);
                                  lng = number(p['longitude']);
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: description,
                            maxLines: 3,
                            maxLength: 4000,
                            decoration: const InputDecoration(
                              labelText: 'Description',
                              hintText:
                                  'Covered bays, security guard, lighting, and charger details',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: access,
                            maxLines: 2,
                            maxLength: 2000,
                            decoration: const InputDecoration(
                              labelText: 'Access & vehicle suitability',
                              hintText: 'Gate 2 · Sedan/SUV (max 2.2 m)',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Suitable vehicle categories',
                            style: t.textTheme.labelMedium,
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: vehicleCategories
                                .map(
                                  (x) => FilterChip(
                                    label: Text(label(x)),
                                    selected: vehicles.contains(x),
                                    onSelected: (v) => setState(() {
                                      if (v) {
                                        vehicles.add(x);
                                      } else {
                                        vehicles.remove(x);
                                      }
                                    }),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 12),
                          QueryView(
                            action: 'resources',
                            data: const {'limit': 50},
                            builder: (context, value) {
                              final resources = records(value)
                                  .where(
                                    (r) =>
                                        r['active'] == true &&
                                        (type == 'combined' ||
                                            r['kind'] == type),
                                  )
                                  .toList();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Attached physical resources',
                                        style: t.textTheme.labelMedium,
                                      ),
                                      const Spacer(),
                                      TextButton(
                                        onPressed: () => openPage<void>(
                                          context,
                                          const ResourcesPage(),
                                        ),
                                        child: const Text('+ Add resource'),
                                      ),
                                    ],
                                  ),
                                  if (resources.isEmpty)
                                    const Info(
                                      'Create a matching physical resource first to attach bays or chargers.',
                                    ),
                                  for (final r in resources)
                                    CheckboxListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        '${r['label']} · ${label(r['kind'])}',
                                      ),
                                      subtitle: Text(
                                        'Capacity ${r['capacity']}${r['connector'] != null ? ' · ${r['connector']}' : ''}',
                                      ),
                                      value: selected.contains('${r['id']}'),
                                      onChanged: (v) => setState(() {
                                        if (v == true) {
                                          selected.add('${r['id']}');
                                        } else {
                                          selected.remove('${r['id']}');
                                        }
                                      }),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Green-bordered Time-based Pricing Card (Provider PDF Page 4)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: dark
                          ? PncPalette.emeraldSoftDark
                          : const Color(0xFFF3FDF7),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: PncPalette.emerald, width: 1.4),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Time-based pricing (PKR)',
                                style: t.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            PncBadgePill(
                              unit == 60 ? 'Per hour' : 'Per $unit min',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: rate,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: const InputDecoration(
                                  labelText: 'Rate (PKR)',
                                  hintText: '550',
                                  prefixText: 'Rs ',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: unit,
                                decoration: const InputDecoration(
                                  labelText: 'Slot unit',
                                ),
                                items: [15, 30, 60, 120, 1440]
                                    .map(
                                      (x) => DropdownMenuItem(
                                        value: x,
                                        child: Text(
                                          x == 60 ? '1 hour' : '$x min',
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setState(() => unit = v ?? 60),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Baseline uses time-slot PKR rates only (not metered kWh). Existing bookings keep their accepted price snapshot (FR-17).',
                          style: t.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ConsumerFooter(
              child: TaskButton(
                label: 'Save & prepare for admin review',
                task: (id) async {
                  if (title.text.trim().isEmpty ||
                      description.text.trim().isEmpty ||
                      address.text.trim().isEmpty) {
                    throw const FormatException(
                      'Enter a title, description and full address.',
                    );
                  }
                  if (selected.isEmpty || vehicles.isEmpty) {
                    throw const FormatException(
                      'Attach at least one physical resource and suitable vehicle category.',
                    );
                  }
                  if (minorFromInput(rate.text) <= 0) {
                    throw const FormatException(
                      'Enter a PKR rate greater than zero.',
                    );
                  }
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
            ),
          ],
        ),
      ),
    );
  }
}

class ResourcesPage extends StatelessWidget {
  const ResourcesPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Resources & schedules'),
      actions: [
        IconButton(
          tooltip: 'Create resource',
          icon: const Icon(Icons.add_rounded),
          onPressed: () => openPage<void>(context, const ResourceEditor()),
        ),
      ],
    ),
    body: PagedRecords(
      action: 'resources',
      emptyTitle: 'Add your physical resources',
      empty:
          'Create a parking bay or EV charger port to manage operating hours and blackouts (FR-18).',
      emptyIcon: Icons.inventory_2_outlined,
      emptyAction: FilledButton.icon(
        onPressed: () => openPage<void>(context, const ResourceEditor()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a resource'),
      ),
      tile: (context, r) => Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: r['kind'] == 'charging'
                ? PncPalette.emeraldSoftLight
                : PncPalette.parkingSoftLight,
            child: Icon(
              r['kind'] == 'charging'
                  ? Icons.bolt_rounded
                  : Icons.local_parking_rounded,
              color: r['kind'] == 'charging'
                  ? PncPalette.emeraldDeep
                  : PncPalette.parkingBlue,
            ),
          ),
          title: Text(
            '${r['label']}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: Text(
            '${label(r['kind'])} · Capacity ${r['capacity']}${r['connector'] != null ? ' · ${r['connector']} ${r['power_kw'] ?? ''} kW' : ''}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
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
    if (opening.isEmpty) {
      for (var d = 0; d < 7; d++) {
        opening.add({'weekday': d, 'start_minute': 0, 'end_minute': 1440});
      }
    }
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
              'Material edits require fresh listing approval (FR-21).',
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
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Rated power · kW'),
            ),
          ],
          ScheduleEditor(initial: opening, onChanged: (v) => opening = v),
          TaskButton(
            label: 'Save resource',
            task: (id) async {
              if (name.text.trim().isEmpty) {
                throw const FormatException('Enter a resource label.');
              }
              if ((int.tryParse(capacity.text) ?? 0) < 1) {
                throw const FormatException(
                  'Enter a capacity of at least one.',
                );
              }
              if (opening.isEmpty) {
                throw const FormatException('Add opening hours before saving.');
              }
              await c.api.command('save_resource', {
                if (widget.resource['id'] != null) 'id': widget.resource['id'],
                'label': name.text.trim(),
                'kind': kind,
                'capacity': int.tryParse(capacity.text),
                'connector': kind == 'charging' ? connector : null,
                'power_kw':
                    kind == 'charging' ? double.tryParse(power.text) : null,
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

  void emit() => widget.onChanged(entries.map((r) => {...r}).toList());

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
      AppScope.of(context).tell('End must follow start.');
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
        'Weekly opening hours · Asia/Karachi (PKT)',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      for (var i = 0; i < entries.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${weekdays[whole(entries[i]['weekday'])]} · ${minuteText(entries[i]['start_minute'])}–${minuteText(entries[i]['end_minute'])}',
          ),
          trailing: IconButton(
            tooltip: 'Remove interval',
            icon: const Icon(Icons.delete_outline, size: 19),
            onPressed: () => setState(() {
              entries.removeAt(i);
              emit();
            }),
          ),
        ),
      DropdownButtonFormField<int>(
        initialValue: day,
        decoration: const InputDecoration(labelText: 'Weekday'),
        items: List.generate(
          7,
          (i) => DropdownMenuItem(value: i, child: Text(weekdays[i])),
        ),
        onChanged: (v) => day = v!,
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add, size: 18),
              onPressed: add,
              label: const Text('Add interval'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() {
                entries.add({
                  'weekday': day,
                  'start_minute': 0,
                  'end_minute': 1440,
                });
                emit();
              }),
              child: const Text('Open 24 hrs'),
            ),
          ),
        ],
      ),
    ],
  );
}

/// Provider PDF Page 5 — Availability & blackouts:
/// - 7-day interactive calendar strip
/// - Operating hours card (Active green pill)
/// - Today's resource slots (Open / red Blocked / blue Locked 🔒)
/// - "+ Add blackout" & "Save schedule" sticky footer
class ResourcePage extends StatefulWidget {
  final Json resource;
  const ResourcePage({super.key, required this.resource});
  @override
  State<ResourcePage> createState() => _ResourcePageState();
}

class _ResourcePageState extends State<ResourcePage> {
  List<Json>? opening;
  int _selectedDayOffset = 0;

  Future<void> _addBlackoutSheet(AppController c, Json resource) async {
    DateTime? start;
    DateTime? end;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add blackout interval',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            IntervalPicker(
              onChanged: (s, e) {
                start = s;
                end = e;
              },
            ),
            const SizedBox(height: 12),
            TaskButton(
              label: 'Block interval',
              task: (reqId) async {
                if (start == null || end == null || !end!.isAfter(start!)) {
                  throw const FormatException('Choose a valid blackout range.');
                }
                final reason = await reasonDialog(
                  context,
                  'Blackout reason',
                  explanation: 'e.g. Electrical inspection or maintenance',
                  minimum: 3,
                );
                if (reason == null) return;
                await c.api.command('add_blackout', {
                  'resource_id': resource['id'],
                  'starts_at': start!.toIso8601String(),
                  'ends_at': end!.toIso8601String(),
                  'reason': reason,
                }, requestId: reqId);
                c.changed();
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final nowPkt = karachiNow();
    final selectedDate = DateTime(nowPkt.year, nowPkt.month, nowPkt.day)
        .add(Duration(days: _selectedDayOffset));
    const dayShorts = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Scaffold(
      body: SafeArea(
        child: QueryView(
          action: 'resources',
          data: {'id': widget.resource['id']},
          builder: (context, value) {
            final rows = records(value)
                .where((r) => r['id'] == widget.resource['id']);
            final r = rows.isEmpty ? widget.resource : rows.first;
            final blackouts = records(r['blackouts']);

            return Column(
              children: [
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
                              'Availability & blackouts',
                              style: t.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${r['label']} · Asia/Karachi (PKT)',
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
                    children: [
                      // 7-day calendar strip (Provider PDF Page 5)
                      Row(
                        children: List.generate(7, (i) {
                          final day = DateTime(
                            nowPkt.year,
                            nowPkt.month,
                            nowPkt.day,
                          ).add(Duration(days: i));
                          final active = i == _selectedDayOffset;
                          return Expanded(
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedDayOffset = i),
                              child: Container(
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 2.5),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: active
                                      ? (dark
                                          ? PncPalette.emerald
                                          : const Color(0xFF0A1F14))
                                      : t.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: active
                                      ? null
                                      : Border.all(color: accent.hairline),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      dayShorts[day.weekday - 1],
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: active
                                            ? (dark
                                                ? PncPalette.emeraldOnBright
                                                : Colors.white70)
                                            : t.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${day.day}',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: active
                                            ? (dark
                                                ? PncPalette.emeraldOnBright
                                                : PncPalette.emeraldBright)
                                            : t.colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 14),
                      // Operating hours card
                      Card(
                        child: ListTile(
                          title: Text(
                            'Operating hours',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${records(r['opening']).length} weekly intervals · Capacity ${r['capacity']}',
                          ),
                          trailing: const PncBadgePill('Active'),
                          onTap: () => openPage<void>(
                            context,
                            ResourceEditor(resource: r),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        "SCHEDULE & BLACKOUTS (${bookingDate(selectedDate.toIso8601String()).toUpperCase()})",
                        style: t.textTheme.labelSmall?.copyWith(
                          letterSpacing: 0.7,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Filter blackouts to ONLY those overlapping the selected Karachi date (#14).
                      ...() {
                        final pktDay = selectedDate.toUtc().add(const Duration(hours: 5));
                        final dayStartUtc = DateTime.utc(pktDay.year, pktDay.month, pktDay.day)
                            .subtract(const Duration(hours: 5));
                        final dayEndUtc = dayStartUtc.add(const Duration(days: 1));
                        final dayBlackouts = blackouts.where((b) {
                          final bs = DateTime.tryParse('${b['starts_at'] ?? ''}')?.toUtc();
                          final be = DateTime.tryParse('${b['ends_at'] ?? ''}')?.toUtc();
                          if (bs == null || be == null) return false;
                          return bs.isBefore(dayEndUtc) && be.isAfter(dayStartUtc);
                        }).toList();
                        final dow = pktDay.weekday % 7; // 0=Sun..6=Sat (matches SQL)
                        final dayOpening = records(r['opening'])
                            .where((o) => whole(o['weekday']) == dow)
                            .toList()
                          ..sort((a, b) =>
                              whole(a['start_minute']).compareTo(whole(b['start_minute'])));
                        return <Widget>[
                          for (final b in dayBlackouts)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: dark
                                    ? PncPalette.darkRedSoft
                                    : PncPalette.redSoft,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: dark
                                      ? PncPalette.darkRedBorder
                                      : PncPalette.redBorder,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${bookingClock(b['starts_at'])} – ${bookingClock(b['ends_at'])} PKT',
                                          style: t.textTheme.titleSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          'Blackout · ${b['reason']}',
                                          style:
                                              t.textTheme.bodySmall?.copyWith(
                                            color: dark
                                                ? PncPalette.darkRedInk
                                                : PncPalette.redInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const PncBadgePill(
                                    'Blocked',
                                    tone: PncTone.red,
                                  ),
                                  IconButton(
                                    tooltip: 'Remove blackout',
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () => runCommand(
                                      context,
                                      'remove_blackout',
                                      {'id': b['id']},
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (dayOpening.isEmpty)
                            Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Closed on ${weekdays[dow]}',
                                            style: t.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            'No opening hours configured for this weekday.',
                                            style: t.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const PncBadgePill(
                                      'Closed',
                                      tone: PncTone.neutral,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            for (final slot in dayOpening)
                              Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${minuteText(slot['start_minute'])} – ${minuteText(slot['end_minute'])} PKT',
                                              style: t.textTheme.titleSmall
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            Text(
                                              'Scheduled opening · Pooled capacity ${r['capacity']}',
                                              style: t.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: dark
                                                    ? PncPalette.emeraldBright
                                                    : PncPalette.emeraldDeep,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const PncBadgePill(
                                        'Scheduled',
                                        tone: PncTone.green,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ];
                      }(),
                      const SizedBox(height: 6),
                      Text(
                        'Already-reserved slots cannot be overwritten by new blackouts (FR-18).',
                        textAlign: TextAlign.center,
                        style: t.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: ScheduleEditor(
                            key: ValueKey('${r['id']}-${r['opening']}'),
                            initial: records(r['opening']),
                            onChanged: (v) => opening = v,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ConsumerFooter(
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _addBlackoutSheet(c, r),
                          child: const Text('+ Add blackout'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TaskButton(
                          label: 'Save schedule',
                          task: (id) async {
                            await c.api.command('save_availability', {
                              'id': r['id'],
                              'opening': opening ?? r['opening'],
                            }, requestId: id);
                            c.changed();
                            c.tell('Availability schedule saved.');
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Provider PDF Page 9 — Earnings & settlement:
/// Provider direct-payment & confirmation history (#29, #33, #65).
/// Never claims gateway settlement or queued bank payouts.
class EarningsPage extends StatefulWidget {
  const EarningsPage({super.key});
  @override
  State<EarningsPage> createState() => _EarningsPageState();
}

class _EarningsPageState extends State<EarningsPage> {
  int page = 0;

  PncTone _toneFor(String status) => switch (status) {
    'confirmed_by_both' => PncTone.green,
    'disagreement' || 'both_report_unpaid' => PncTone.red,
    _ => PncTone.amber,
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;

    return QueryView(
      action: 'earnings',
      data: {'limit': 20, 'offset': page * 20},
      builder: (context, value) {
        final e = object(value);
        final directPayments = records(e['direct_payments']);
        final confirmedMinor = e.containsKey('confirmed_by_both_minor')
            ? e['confirmed_by_both_minor']
            : e['net_minor'];
        final agreedMinor = e.containsKey('agreed_total_minor')
            ? e['agreed_total_minor']
            : e['gross_minor'];
        final awaitingMinor = e.containsKey('awaiting_confirmation_minor')
            ? e['awaiting_confirmation_minor']
            : 0;
        final disagreements = whole(e['disagreement_count']);
        final totalRows = whole(e['direct_payments_total']);

        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            Text(
              'Direct payment history',
              style: t.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Agreed booking amounts & independent participant confirmations (FR-42, FR-43)',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            // Dark Hero Summary Card — NO gateway settlement or payout claims (#29)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0A1410),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: PncPalette.darkHairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Payment confirmed by both',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ),
                      const PncBadgePill(
                        'Direct payment',
                        tone: PncTone.green,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    pkrExact(confirmedMinor),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Agreed completed total',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              pkrExact(agreedMinor),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Awaiting mutual confirm',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              pkrExact(awaitingMinor),
                              style: const TextStyle(
                                color: PncPalette.darkAmberInk,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (disagreements > 0) ...[
                    const SizedBox(height: 10),
                    Text(
                      '$disagreements payment ${disagreements == 1 ? 'report disagrees' : 'reports disagree'} — open the booking to review.',
                      style: const TextStyle(
                        color: PncPalette.darkRedInk,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'COMPLETED BOOKING PAYMENT CONFIRMATIONS',
              style: t.textTheme.labelSmall?.copyWith(
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (directPayments.isEmpty)
              const EmptyState(
                title: 'No completed bookings yet',
                message:
                    'Once a booking is completed, consumers pay you directly and both of you confirm payment independently here.',
                icon: Icons.account_balance_wallet_outlined,
              )
            else
              for (final p in directPayments) ...[
                () {
                  final status = directPaymentStatusOf(p);
                  final consumerStr = p['consumer_confirmed'] == true
                      ? 'Paid ✓'
                      : p['consumer_confirmed'] == false
                          ? 'Unpaid'
                          : 'No response';
                  final providerStr = p['provider_confirmed'] == true
                      ? 'Received ✓'
                      : p['provider_confirmed'] == false
                          ? 'Not received'
                          : 'No response';
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: p['booking_id'] != null
                          ? () => openPage<void>(
                                context,
                                BookingPage(id: '${p['booking_id']}'),
                              )
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${p['listing_title'] ?? 'Booking ${bookingCode(p['booking_id'])}'}',
                                        style: t.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        '${bookingCode(p['booking_id'])} · ${shortDisplayName('${p['consumer_name'] ?? 'Consumer'}')}',
                                        style: t.textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Flexible(
                                  flex: 0,
                                  child: PncBadgePill(
                                    directPaymentStatusLabel(status),
                                    tone: _toneFor(status),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _LedgerLine(
                              'Agreed amount',
                              pkrExact(p['amount_minor']),
                              valueColor: dark
                                  ? PncPalette.emeraldBright
                                  : PncPalette.emeraldDeep,
                            ),
                            const SizedBox(height: 6),
                            _LedgerLine('Consumer reported', consumerStr),
                            const SizedBox(height: 4),
                            _LedgerLine('Your receipt report', providerStr),
                            const SizedBox(height: 8),
                            Divider(height: 1, color: accent.hairline),
                            const SizedBox(height: 8),
                            Text(
                              'Tap to confirm or update your receipt status →',
                              style: t.textTheme.labelSmall?.copyWith(
                                color: dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }(),
                const SizedBox(height: 10),
              ],
            if (page > 0 || directPayments.length == 20 || totalRows > (page + 1) * 20) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (page > 0)
                    OutlinedButton(
                      onPressed: () => setState(() => page--),
                      child: const Text('Previous'),
                    ),
                  if (page > 0) const SizedBox(width: 12),
                  Text('Page ${page + 1}', style: t.textTheme.bodySmall),
                  if (directPayments.length == 20) ...[
                    const SizedBox(width: 12),
                    OutlinedButton(
                      onPressed: () => setState(() => page++),
                      child: const Text('Next'),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 14),
            TaskButton(
              label: 'Save payment confirmation statement',
              outlined: true,
              task: (_) async {
                final all =
                    await AppScope.of(context).api.read('earnings_export');
                await saveJson('Park_N_Charge_Direct_Payments.json', all);
              },
            ),
          ],
        );
      },
    );
  }
}

class _LedgerLine extends StatelessWidget {
  final String left, right;
  final Color? valueColor;
  const _LedgerLine(this.left, this.right, {this.valueColor});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(left, style: t.textTheme.bodySmall)),
        Text(
          right,
          style: t.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: valueColor ?? t.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
