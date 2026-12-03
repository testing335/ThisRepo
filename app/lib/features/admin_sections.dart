import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'admin.dart';

/// Navigation destinations matching the 8-page Admin Operations Console PDF.
enum AdminSection {
  priorityQueues,
  providerKyc,
  listingReviews,
  appealsStrikes,
  reportsModeration,
  paymentConfirmations,
  policies,
  auditExports,
}

typedef AdminNavigate = void Function(AdminSection section, {String? selectId});

// ---------------------------------------------------------------------------
// Shared Admin Console Visual Primitives (light + dark, zero overflow at 200%)
// ---------------------------------------------------------------------------

class AdminHeaderBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final String pageBadge;
  final List<Widget> titlePills;
  final List<Widget> trailing;

  const AdminHeaderBar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.pageBadge,
    this.titlePills = const [],
    this.trailing = const [],
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: t.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  ...titlePills,
                ],
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: t.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...trailing,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: accent.groupedSurface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: accent.hairline),
              ),
              child: Text(
                pageBadge,
                style: t.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class AdminKpiCard extends StatelessWidget {
  final String labelText;
  final String value;
  final String subtitle;
  final PncTone tone;
  final bool highlightBorder;
  final VoidCallback? onTap;

  const AdminKpiCard({
    super.key,
    required this.labelText,
    required this.value,
    required this.subtitle,
    this.tone = PncTone.neutral,
    this.highlightBorder = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);
    final borderColor = switch (tone) {
      PncTone.red => PncPalette.redInk.withValues(alpha: dark ? 0.55 : 0.35),
      PncTone.green =>
        (dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep)
            .withValues(alpha: 0.45),
      PncTone.amber => PncPalette.amberInk.withValues(alpha: 0.4),
      PncTone.blue => PncPalette.parkingBlue.withValues(alpha: 0.4),
      PncTone.neutral => accent.hairline,
    };
    final bgColor = highlightBorder && tone == PncTone.red
        ? (dark
            ? const Color(0xFF281216)
            : PncPalette.redSoft.withValues(alpha: 0.5))
        : t.colorScheme.surface;
    final subColor = switch (tone) {
      PncTone.red => dark ? const Color(0xFFFCA5A5) : PncPalette.redInk,
      PncTone.green => dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep,
      PncTone.amber => dark ? const Color(0xFFFCD34D) : PncPalette.amberInk,
      PncTone.blue => dark ? const Color(0xFF93C5FD) : PncPalette.parkingBlue,
      PncTone.neutral => t.colorScheme.onSurfaceVariant,
    };
    final valColor = tone == PncTone.green && highlightBorder
        ? (dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep)
        : tone == PncTone.red && highlightBorder
            ? (dark ? const Color(0xFFF87171) : PncPalette.redInk)
            : t.colorScheme.onSurface;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: highlightBorder ? borderColor : accent.hairline,
          width: highlightBorder ? 1.2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                labelText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.labelMedium?.copyWith(
                  color: tone == PncTone.red && highlightBorder
                      ? subColor
                      : t.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: t.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: valColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.labelSmall?.copyWith(
                  color: subColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminPanelCard extends StatelessWidget {
  final String? heading;
  final Widget? trailing;
  final Widget child;
  final Color? borderColor;

  const _AdminPanelCard({
    this.heading,
    this.trailing,
    required this.child,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? accent.hairline),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heading != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  heading!,
                  style: t.textTheme.labelMedium?.copyWith(
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w800,
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

Widget _responsiveGrid({
  required double maxWidth,
  required List<Widget> items,
  required int maxColumns,
  double minTileWidth = 175,
}) {
  final cols = (maxWidth / minTileWidth).floor().clamp(1, maxColumns);
  final tileWidth = (maxWidth - 12 * (cols - 1)) / cols;
  return Wrap(
    spacing: 12,
    runSpacing: 12,
    children: [
      for (final item in items) SizedBox(width: tileWidth, child: item),
    ],
  );
}

Widget _responsiveSplit({
  required double maxWidth,
  required Widget left,
  required Widget right,
  double breakpoint = 780,
}) {
  if (maxWidth < breakpoint) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [left, const SizedBox(height: 16), right],
    );
  }
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 6, child: left),
      const SizedBox(width: 16),
      Expanded(flex: 4, child: right),
    ],
  );
}

String _relativeAge(dynamic utc) {
  if (utc == null) return '—';
  final dt = DateTime.tryParse('$utc')?.toUtc();
  if (dt == null) return '—';
  final diff = DateTime.now().toUtc().difference(dt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} mins ago';
  if (diff.inHours < 24) return '${diff.inHours} hrs ago';
  if (diff.inDays == 1) return 'Yesterday';
  return '${diff.inDays} days ago';
}

String _queueCode(String kind, dynamic id) {
  final short = identifier(id);
  final prefix = switch (kind) {
    'payment_disagreement' => '#PNC-',
    'providers' => '#PRV-',
    'listings' => '#LST-',
    'appeals' => '#APL-',
    'cases' => '#RPT-',
    _ => '#',
  };
  return '$prefix${short.length >= 4 ? short.substring(0, 4) : short}';
}

String _pktClockShort(dynamic utc) {
  if (utc == null) return '';
  return bookingClock('$utc');
}

// ---------------------------------------------------------------------------
// PAGE 2 / 8 — PRIORITY QUEUES (Administrator Workspace)
// ---------------------------------------------------------------------------

class AdminPriorityQueuesView extends StatefulWidget {
  final Json dashboard;
  final AdminNavigate onNavigate;

  const AdminPriorityQueuesView({
    super.key,
    required this.dashboard,
    required this.onNavigate,
  });

  @override
  State<AdminPriorityQueuesView> createState() =>
      _AdminPriorityQueuesViewState();
}

class _AdminPriorityQueuesViewState extends State<AdminPriorityQueuesView> {
  String _filter = 'actionable';

  @override
  Widget build(BuildContext context) {
    final d = widget.dashboard;
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final providers = whole(d['providers']);
    final providerResubs = whole(d['provider_resubmissions']);
    final listings = whole(d['listings']);
    final listingEdits = whole(d['listing_revision_edits']);
    final appeals = whole(d['appeals']);
    final cases = whole(d['cases']);
    final chatOpen = whole(d['chat_reports_open']);
    final reviewOpen = whole(d['review_reports_open']);
    final disagreements = whole(d['payment_disagreements']);
    final awaiting = whole(d['awaiting_payment_confirmations']);
    final totalActionable =
        providers + listings + appeals + cases + disagreements;
    final approvedListings = whole(d['approved_listings']);
    final completedBookings = whole(d['completed_bookings']);

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return ListView(
          padding: EdgeInsets.all(w >= 700 ? 24 : 16),
          children: [
            AdminHeaderBar(
              title: 'Administrator Workspace',
              subtitle:
                  '${karachiDayLabel(DateTime.now().toUtc())} · PKT (UTC+5) · Lahore pilot · Staging',
              pageBadge: '2 / 8 · PRIORITY QUEUES',
              trailing: [
                PncBadgePill(
                  'Awaiting participant response: $awaiting',
                  tone: PncTone.neutral,
                ),
              ],
            ),
            const SizedBox(height: 18),
            _responsiveGrid(
              maxWidth: w - (w >= 700 ? 48 : 32),
              maxColumns: 5,
              minTileWidth: 165,
              items: [
                AdminKpiCard(
                  labelText: 'Provider KYC',
                  value: '$providers',
                  subtitle: providerResubs > 0
                      ? '$providerResubs resubmission${providerResubs == 1 ? '' : 's'}'
                      : 'Pending verification',
                  tone: PncTone.green,
                  onTap: () => widget.onNavigate(AdminSection.providerKyc),
                ),
                AdminKpiCard(
                  labelText: 'Listing Reviews',
                  value: '$listings',
                  subtitle: listingEdits > 0
                      ? '$listingEdits revision edit${listingEdits == 1 ? '' : 's'}'
                      : 'Pending approval',
                  tone: PncTone.blue,
                  onTap: () => widget.onNavigate(AdminSection.listingReviews),
                ),
                AdminKpiCard(
                  labelText: '3-Strike Appeals',
                  value: '$appeals',
                  subtitle: 'Restricted users',
                  tone: PncTone.amber,
                  onTap: () => widget.onNavigate(AdminSection.appealsStrikes),
                ),
                AdminKpiCard(
                  labelText: 'Reports & Moderation',
                  value: '$cases',
                  subtitle: '$chatOpen chat · $reviewOpen reviews',
                  tone: PncTone.neutral,
                  onTap: () =>
                      widget.onNavigate(AdminSection.reportsModeration),
                ),
                AdminKpiCard(
                  labelText: 'Payment Disagreements',
                  value: '$disagreements',
                  subtitle: 'Conflicting answers',
                  tone: PncTone.red,
                  highlightBorder: true,
                  onTap: () =>
                      widget.onNavigate(AdminSection.paymentConfirmations),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _AdminPanelCard(
              heading: 'Priority Work Queue',
              trailing: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _FilterChipPill(
                    label: 'Actionable ($totalActionable)',
                    active: _filter == 'actionable',
                    onTap: () => setState(() => _filter = 'actionable'),
                  ),
                  _FilterChipPill(
                    label: 'Disagreements',
                    active: _filter == 'disagreements',
                    onTap: () => setState(() => _filter = 'disagreements'),
                  ),
                  _FilterChipPill(
                    label: 'Awaiting Reply ($awaiting)',
                    active: _filter == 'awaiting',
                    onTap: () => setState(() => _filter = 'awaiting'),
                  ),
                ],
              ),
              child: _filter == 'awaiting'
                  ? QueryView(
                      action: 'admin_payment_confirmations',
                      data: const {'status': 'all', 'limit': 20, 'offset': 0},
                      builder: (context, value) {
                        final rows = records(value)
                            .where(
                              (r) => const {
                                'awaiting_confirmations',
                                'consumer_reported_paid',
                                'provider_reported_received',
                                'one_reports_unpaid',
                              }.contains(r['confirmation_status']),
                            )
                            .toList();
                        if (rows.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              'No bookings currently awaiting participant payment reply.',
                            ),
                          );
                        }
                        return Column(
                          children: [
                            for (final r in rows)
                              _PriorityQueueRow(
                                queueId: _queueCode(
                                  'payment_disagreement',
                                  r['booking_id'] ?? r['id'],
                                ),
                                category: 'Awaiting Reply',
                                categoryTone: PncTone.blue,
                                subject:
                                    '${r['listing_title'] ?? 'Booking'} · ${pkrExact(r['amount_minor'])} · ${directPaymentStatusLabel('${r['confirmation_status']}')}',
                                submitted: _relativeAge(r['created_at']),
                                statusText: 'Non-urgent',
                                statusTone: PncTone.neutral,
                                actionLabel: 'Inspect →',
                                onTap: () => widget.onNavigate(
                                  AdminSection.paymentConfirmations,
                                  selectId: '${r['id']}',
                                ),
                              ),
                          ],
                        );
                      },
                    )
                  : QueryView(
                      action: 'admin_priority_queue',
                      data: const {'limit': 30, 'offset': 0},
                      builder: (context, value) {
                        final allRows = records(value);
                        final rows = _filter == 'disagreements'
                            ? allRows
                                .where((r) => r['kind'] == 'payment_disagreement')
                                .toList()
                            : allRows;
                        if (rows.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              'All actionable queues are clear right now.',
                            ),
                          );
                        }
                        return Column(
                          children: [
                            for (final r in rows)
                              _buildQueueRow(r),
                          ],
                        );
                      },
                    ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: accent.groupedSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.hairline),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Staging Counts: $approvedListings Approved Listings · $completedBookings Completed Bookings',
                    style: t.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Non-urgent: $awaiting bookings awaiting participant payment response (not flagged as urgent)',
                    style: t.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildQueueRow(Json r) {
    final kind = '${r['kind']}';
    final (tone, actionLabel, section) = switch (kind) {
      'payment_disagreement' => (
          PncTone.red,
          'Review case →',
          AdminSection.paymentConfirmations,
        ),
      'providers' => (PncTone.blue, 'Inspect KYC →', AdminSection.providerKyc),
      'listings' => (
          PncTone.blue,
          'Review Revision →',
          AdminSection.listingReviews,
        ),
      'appeals' => (PncTone.amber, 'Decide Appeal →', AdminSection.appealsStrikes),
      _ => (PncTone.red, 'Moderate →', AdminSection.reportsModeration),
    };
    return _PriorityQueueRow(
      queueId: _queueCode(kind, r['entity_id'] ?? r['id']),
      category: '${r['category'] ?? label(kind)}',
      categoryTone: tone,
      subject: '${r['subject'] ?? ''}',
      submitted: _relativeAge(r['submitted_at']),
      statusText: stateText('${r['status']}'),
      statusTone: kind == 'payment_disagreement' ? PncTone.red : PncTone.amber,
      actionLabel: actionLabel,
      highlight: kind == 'payment_disagreement',
      onTap: () => widget.onNavigate(section, selectId: '${r['id']}'),
    );
  }
}

class _PriorityQueueRow extends StatelessWidget {
  final String queueId;
  final String category;
  final PncTone categoryTone;
  final String subject;
  final String submitted;
  final String statusText;
  final PncTone statusTone;
  final String actionLabel;
  final bool highlight;
  final VoidCallback onTap;

  const _PriorityQueueRow({
    required this.queueId,
    required this.category,
    required this.categoryTone,
    required this.subject,
    required this.submitted,
    required this.statusText,
    required this.statusTone,
    required this.actionLabel,
    this.highlight = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: highlight
            ? (dark
                ? const Color(0xFF281216)
                : PncPalette.redSoft.withValues(alpha: 0.45))
            : accent.groupedSurface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight
              ? PncPalette.redInk.withValues(alpha: 0.35)
              : accent.hairline,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    queueId,
                    style: t.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(width: 8),
                  PncBadgePill(category, tone: categoryTone),
                ],
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 180, maxWidth: 420),
                child: Text(
                  subject,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: t.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(submitted, style: t.textTheme.labelSmall),
                  PncBadgePill(statusText, tone: statusTone),
                  Text(
                    actionLabel,
                    style: t.textTheme.labelMedium?.copyWith(
                      color: dark
                          ? PncPalette.emeraldBright
                          : PncPalette.emeraldDeep,
                      fontWeight: FontWeight.w800,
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

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);
    return Material(
      color: active
          ? (dark ? PncPalette.emeraldSoftDark : PncPalette.emeraldSoftLight)
          : accent.groupedSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: active ? PncPalette.emerald : accent.hairline,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active
                  ? (dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep)
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// PAGE 3 / 8 — PROVIDER KYC (Provider Verification)
// ---------------------------------------------------------------------------

class AdminProviderKycView extends StatefulWidget {
  final String? initialId;
  const AdminProviderKycView({super.key, this.initialId});

  @override
  State<AdminProviderKycView> createState() => _AdminProviderKycViewState();
}

class _AdminProviderKycViewState extends State<AdminProviderKycView> {
  String _statusFilter = 'all';
  String? _selectedId;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialId;
  }

  @override
  void didUpdateWidget(covariant AdminProviderKycView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialId != null && widget.initialId != oldWidget.initialId) {
      _selectedId = widget.initialId;
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submitDecision(BuildContext context, String id, String decision) async {
    final c = AppScope.of(context);
    final note = _reason.text.trim();
    if (note.length < 5) {
      c.tell('Enter a mandatory audit reason (at least 5 characters).');
      return;
    }
    await c.api.command('provider_decision', {
      'id': id,
      'decision': decision,
      'reason': note,
    });
    _reason.clear();
    c.changed();
    c.tell('Provider decision recorded (${label(decision)}).');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return QueryView(
          action: 'admin_providers',
          data: {'status': _statusFilter, 'limit': 30, 'offset': 0},
          builder: (context, value) {
            final items = records(value);
            if (_selectedId == null ||
                !items.any((x) => '${x['id']}' == _selectedId)) {
              _selectedId = items.isEmpty ? null : '${items.first['id']}';
            }
            return ListView(
              padding: EdgeInsets.all(w >= 700 ? 24 : 16),
              children: [
                AdminHeaderBar(
                  title: _selectedId != null
                      ? 'Provider Verification · ${_queueCode('providers', _selectedId)}'
                      : 'Provider Verification',
                  subtitle: 'Applicant private evidence review & KYC governance',
                  pageBadge: '3 / 8 · PROVIDER KYC',
                  trailing: [
                    _FilterChipPill(
                      label: 'All (${items.length})',
                      active: _statusFilter == 'all',
                      onTap: () => setState(() => _statusFilter = 'all'),
                    ),
                    _FilterChipPill(
                      label: 'Pending',
                      active: _statusFilter == 'pending',
                      onTap: () => setState(() => _statusFilter = 'pending'),
                    ),
                    _FilterChipPill(
                      label: 'Suspended',
                      active: _statusFilter == 'suspended',
                      onTap: () => setState(() => _statusFilter = 'suspended'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  const EmptyState(
                    title: 'No provider applications in this filter',
                    message:
                        'New provider KYC submissions and resubmissions appear here for audited verification.',
                    icon: Icons.verified_user_outlined,
                  )
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final item in items)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: '${item['id']}' == _selectedId,
                              label: Text(
                                '${_queueCode('providers', item['id'])} · ${item['legal_name'] ?? 'Applicant'} (${stateText('${item['status']}')})',
                              ),
                              onSelected: (_) => setState(
                                () => _selectedId = '${item['id']}',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_selectedId != null)
                    QueryView(
                      key: ValueKey('kyc-$_selectedId'),
                      action: 'admin_provider',
                      data: {
                        'id': _selectedId,
                        'purpose':
                            'Review provider identity and property permission evidence in Admin Console.',
                      },
                      builder: (context, rawDetail) {
                        final p = object(rawDetail);
                        final id = '${p['id'] ?? _selectedId}';
                        final revNum = whole(p['revision']);
                        final revisions = records(p['revisions']);
                        final files = records(p['files']);
                        final canDecide =
                            const ['pending', 'suspended'].contains(p['status']);
                        final activeSuspensionId = p['active_suspension_id'];
                        return _responsiveSplit(
                          maxWidth: w - (w >= 700 ? 48 : 32),
                          left: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AdminPanelCard(
                                heading: 'APPLICANT SUMMARY',
                                trailing: PncBadgePill(
                                  revNum > 1
                                      ? 'Resubmission Rev $revNum'
                                      : stateText('${p['status']}'),
                                  tone: p['status'] == 'approved'
                                      ? PncTone.green
                                      : p['status'] == 'suspended'
                                          ? PncTone.red
                                          : PncTone.amber,
                                ),
                                child: Facts({
                                  'Legal name': p['legal_name'],
                                  'Public display name':
                                      p['display_name'] ?? '—',
                                  'CNIC / Identity': p['identity_number'],
                                  'Property permission':
                                      p['permission_description'],
                                  'Revision': 'Rev ${revNum > 0 ? revNum : 1}',
                                }),
                              ),
                              const SizedBox(height: 14),
                              _AdminPanelCard(
                                heading: 'PRIVATE EVIDENCE FILES',
                                child: EvidencePanel(
                                  type: 'provider',
                                  id: id,
                                  files: files,
                                  editable: false,
                                  purpose:
                                      'Verify identity and ownership for this provider application.',
                                ),
                              ),
                              const SizedBox(height: 14),
                              _AdminPanelCard(
                                heading: 'PRESERVED REVIEW HISTORY',
                                child: revisions.isEmpty
                                    ? Text(
                                        'No prior review revisions recorded yet. Previous feedback: ${p['feedback'] ?? 'None'}',
                                        style: t.textTheme.bodySmall,
                                      )
                                    : Column(
                                        children: [
                                          for (final h in revisions)
                                            Container(
                                              width: double.infinity,
                                              margin: const EdgeInsets.only(
                                                bottom: 10,
                                              ),
                                              padding: const EdgeInsets.all(14),
                                              decoration: BoxDecoration(
                                                color: dark
                                                    ? const Color(0xFF241E11)
                                                    : PncPalette.amberSoft,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: PncPalette.amberInk
                                                      .withValues(alpha: 0.35),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Wrap(
                                                    spacing: 8,
                                                    alignment:
                                                        WrapAlignment
                                                            .spaceBetween,
                                                    children: [
                                                      Text(
                                                        'Rev ${h['revision']} · ${stateText('${h['status']}')}',
                                                        style: t
                                                            .textTheme
                                                            .labelMedium
                                                            ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: dark
                                                              ? const Color(
                                                                  0xFFFCD34D,
                                                                )
                                                              : PncPalette
                                                                  .amberInk,
                                                        ),
                                                      ),
                                                      Text(
                                                        dateTimeText(
                                                          h['created_at'],
                                                        ),
                                                        style:
                                                            t.textTheme.labelSmall,
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    '${object(h['snapshot'])['feedback'] ?? h['feedback'] ?? 'Submitted revision snapshot preserved.'}',
                                                    style: t.textTheme.bodySmall,
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                              ),
                            ],
                          ),
                          right: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AdminPanelCard(
                                heading: 'Verification Decision',
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Mandatory audit reason (recorded in append-only audit log)',
                                      style: t.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 10),
                                    TextField(
                                      key: const ValueKey(
                                        'admin-kyc-reason-field',
                                      ),
                                      controller: _reason,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                        hintText:
                                            'Document verification findings across CNIC, NOC/permission, and site photos...',
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: dark
                                            ? PncPalette.emeraldSoftDark
                                            : PncPalette.emeraldSoftLight,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: dark
                                              ? PncPalette.emeraldBorderDark
                                              : PncPalette.emeraldBorderLight,
                                        ),
                                      ),
                                      child: Text(
                                        'Resulting state on approval: Provider approved · Can submit listings for review',
                                        style: t.textTheme.bodySmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: dark
                                              ? PncPalette.darkTealOnTint
                                              : PncPalette.tealOnTint,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    TaskButton(
                                      key: const ValueKey(
                                        'admin-approve-provider-btn',
                                      ),
                                      label: 'Approve provider',
                                      enabled: canDecide,
                                      task: (_) => _submitDecision(
                                        context,
                                        id,
                                        'approved',
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: canDecide
                                                ? () => _submitDecision(
                                                      context,
                                                      id,
                                                      'changes_requested',
                                                    )
                                                : null,
                                            child: const Text(
                                              'Request changes',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: PncPalette.redInk,
                                            ),
                                            onPressed: canDecide
                                                ? () => _submitDecision(
                                                      context,
                                                      id,
                                                      'rejected',
                                                    )
                                                : null,
                                            child: const Text('Reject'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              _AdminPanelCard(
                                heading: 'Suspension & Reverification',
                                trailing: const PncBadgePill(
                                  'Post-Approval',
                                  tone: PncTone.red,
                                ),
                                borderColor: PncPalette.redInk.withValues(
                                  alpha: 0.35,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Suspending blocks new bookings while keeping existing reservations visible for controlled resolution.',
                                      style: t.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 12),
                                    if (activeSuspensionId != null)
                                      OutlinedButton(
                                        onPressed: () => runCommand(
                                          context,
                                          'clear_suspension',
                                          {'id': '$activeSuspensionId'},
                                          reasonTitle: 'Reinstate provider',
                                        ),
                                        child: const Text(
                                          'Clear suspension & reinstate',
                                        ),
                                      )
                                    else
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: PncPalette.redInk,
                                        ),
                                        onPressed: p['user_id'] == null
                                            ? null
                                            : () => runCommand(
                                                  context,
                                                  'suspend_user',
                                                  {
                                                    'user_id': p['user_id'],
                                                    'restriction_type':
                                                        'provider_suspension',
                                                  },
                                                  reasonTitle:
                                                      'Suspend provider privileges',
                                                ),
                                        child: const Text('Suspend provider'),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// PAGE 4 / 8 — LISTING REVIEWS
// ---------------------------------------------------------------------------

class AdminListingReviewsView extends StatefulWidget {
  final String? initialId;
  const AdminListingReviewsView({super.key, this.initialId});

  @override
  State<AdminListingReviewsView> createState() =>
      _AdminListingReviewsViewState();
}

class _AdminListingReviewsViewState extends State<AdminListingReviewsView> {
  String _statusFilter = 'all';
  String? _selectedId;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialId;
  }

  @override
  void didUpdateWidget(covariant AdminListingReviewsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialId != null && widget.initialId != oldWidget.initialId) {
      _selectedId = widget.initialId;
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submitDecision(BuildContext context, String id, String decision) async {
    final c = AppScope.of(context);
    final note = _reason.text.trim();
    if (note.length < 5) {
      c.tell('Enter an audit reason & feedback (at least 5 characters).');
      return;
    }
    await c.api.command('listing_decision', {
      'id': id,
      'decision': decision,
      'reason': note,
    });
    _reason.clear();
    c.changed();
    c.tell('Listing revision marked ${label(decision)}.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return QueryView(
          action: 'admin_listings',
          data: {'status': _statusFilter, 'limit': 30, 'offset': 0},
          builder: (context, value) {
            final items = records(value);
            if (_selectedId == null ||
                !items.any((x) => '${x['id']}' == _selectedId)) {
              _selectedId = items.isEmpty ? null : '${items.first['id']}';
            }
            return ListView(
              padding: EdgeInsets.all(w >= 700 ? 24 : 16),
              children: [
                AdminHeaderBar(
                  title: _selectedId != null
                      ? 'Listing Review · ${_queueCode('listings', _selectedId)}'
                      : 'Listing Reviews',
                  subtitle:
                      'Independent revision approval with separate owner visibility toggle',
                  pageBadge: '4 / 8 · LISTING REVIEW',
                  trailing: [
                    _FilterChipPill(
                      label: 'All (${items.length})',
                      active: _statusFilter == 'all',
                      onTap: () => setState(() => _statusFilter = 'all'),
                    ),
                    _FilterChipPill(
                      label: 'Pending',
                      active: _statusFilter == 'pending',
                      onTap: () => setState(() => _statusFilter = 'pending'),
                    ),
                    _FilterChipPill(
                      label: 'Approved',
                      active: _statusFilter == 'approved',
                      onTap: () => setState(() => _statusFilter = 'approved'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  const EmptyState(
                    title: 'No listing revisions in this filter',
                    message:
                        'Submitted listing drafts and revision edits appear here for review.',
                    icon: Icons.ev_station_outlined,
                  )
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final item in items)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: '${item['id']}' == _selectedId,
                              label: Text(
                                '${_queueCode('listings', item['id'])} · ${item['title']} (v${item['version'] ?? 1})',
                              ),
                              onSelected: (_) => setState(
                                () => _selectedId = '${item['id']}',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_selectedId != null)
                    QueryView(
                      key: ValueKey('listing-$_selectedId'),
                      action: 'admin_listing',
                      data: {'id': _selectedId},
                      builder: (context, rawDetail) {
                        final r = object(rawDetail);
                        final id = '${r['id'] ?? _selectedId}';
                        final resources = records(r['resources']);
                        final bays = resources
                            .where((s) => s['kind'] == 'parking')
                            .fold<int>(0, (sum, s) => sum + whole(s['capacity']));
                        final ports = resources
                            .where((s) => s['kind'] == 'charging')
                            .fold<int>(0, (sum, s) => sum + whole(s['capacity']));
                        final chargerSpec = resources
                            .where((s) => s['kind'] == 'charging')
                            .map(
                              (s) =>
                                  '${s['connector'] ?? 'EV'} · ${s['power_kw'] ?? '—'} kW',
                            )
                            .join(', ');
                        final pausedByOwner = r['paused_by_owner'] == true;
                        final archived = r['listing_archived'] == true;
                        final isPending = r['status'] == 'pending';
                        final unitMinutes = whole(r['unit_minutes'] ?? 60);
                        final rateLabel =
                            '${pkrExact(r['rate_minor'])} / ${unitMinutes == 60 ? 'hr' : '${unitMinutes}m'} · ${label(r['service_type'])}';

                        return _responsiveSplit(
                          maxWidth: w - (w >= 700 ? 48 : 32),
                          left: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AdminPanelCard(
                                heading: 'SUBMITTED REVISION SPECIFICATION',
                                trailing: Wrap(
                                  spacing: 6,
                                  children: [
                                    PncBadgePill(
                                      label(r['service_type']),
                                      tone: PncTone.blue,
                                    ),
                                    PncBadgePill(
                                      'v${r['version'] ?? 1} · ${stateText('${r['status']}')}',
                                      tone: isPending
                                          ? PncTone.amber
                                          : PncTone.green,
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _SpecTileGrid(
                                      items: [
                                        (
                                          'Title & Address',
                                          '${r['title'] ?? '—'} · ${r['address'] ?? '—'}',
                                        ),
                                        (
                                          'Resource Capacity',
                                          [
                                            if (bays > 0) '$bays Parking Bays',
                                            if (ports > 0) '$ports Charger Ports',
                                            if (bays == 0 && ports == 0)
                                              '${resources.length} resource(s)',
                                          ].join(' · '),
                                        ),
                                        (
                                          'Connector & Power',
                                          chargerSpec.isEmpty
                                              ? 'Parking only'
                                              : chargerSpec,
                                        ),
                                        (
                                          'Provider & Vehicles',
                                          '${r['owner_name'] ?? 'Provider'} · ${(r['vehicle_types'] as List? ?? []).join(', ')}',
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: dark
                                            ? PncPalette.emeraldSoftDark
                                            : PncPalette.emeraldSoftLight,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: dark
                                              ? PncPalette.emeraldBorderDark
                                              : PncPalette.emeraldBorderLight,
                                        ),
                                      ),
                                      child: Wrap(
                                        spacing: 10,
                                        runSpacing: 6,
                                        alignment:
                                            WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Time-Based PKR Rate (Non-kWh ✓)',
                                                style: t.textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: dark
                                                      ? PncPalette.emeraldBright
                                                      : PncPalette.emeraldDeep,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                rateLabel,
                                                style: t.textTheme.titleSmall
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const PncBadgePill(
                                            'PKR / time',
                                            tone: PncTone.green,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Access: ${r['access_instructions'] ?? '—'} · Coordinates ${r['latitude'] ?? '—'}, ${r['longitude'] ?? '—'}',
                                      style: t.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 12),
                                    EvidencePanel(
                                      type: 'listing',
                                      id: id,
                                      files: records(r['files']),
                                      editable: false,
                                      purpose:
                                          'Inspect resource photos for listing approval.',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              _AdminPanelCard(
                                heading:
                                    'RESULTING VISIBILITY (SEPARATE FROM APPROVAL)',
                                trailing: PncBadgePill(
                                  archived
                                      ? 'Archived'
                                      : pausedByOwner
                                          ? 'Paused by owner'
                                          : 'Active when approved',
                                  tone: archived
                                      ? PncTone.red
                                      : pausedByOwner
                                          ? PncTone.amber
                                          : PncTone.green,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _SpecTileGrid(
                                      items: [
                                        (
                                          'Owner toggle state',
                                          archived
                                              ? 'Archived by owner'
                                              : pausedByOwner
                                                  ? 'Paused by owner'
                                                  : 'Active (ready to publish)',
                                        ),
                                        (
                                          'Visibility after approval',
                                          archived
                                              ? 'Stays archived'
                                              : pausedByOwner
                                                  ? 'Stays Paused until owner resumes'
                                                  : 'Published immediately',
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Approving a revision marks the specs compliant. Public visibility is shown separately (Published when active, or Paused by owner if the provider paused the listing).',
                                      style: t.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          right: _AdminPanelCard(
                            heading: 'Revision Review Decision',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Audit reason & feedback to provider',
                                  style: t.textTheme.bodySmall,
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _reason,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                    hintText:
                                        'Verify capacity, opening hours, photos, and time-based PKR rates...',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: accent.groupedSurface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: PncPalette.parkingBlue
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Text(
                                    'Approving Revision v${r['version'] ?? 1} preserves existing booked snapshots while allowing the owner to publish when ready.',
                                    style: t.textTheme.bodySmall?.copyWith(
                                      color: dark
                                          ? const Color(0xFF93C5FD)
                                          : PncPalette.parkingBlue,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TaskButton(
                                  label: 'Approve revision',
                                  enabled: isPending,
                                  task: (_) =>
                                      _submitDecision(context, id, 'approved'),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: isPending
                                            ? () => _submitDecision(
                                                  context,
                                                  id,
                                                  'changes_requested',
                                                )
                                            : null,
                                        child: const Text(
                                          'Request changes',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: PncPalette.redInk,
                                        ),
                                        onPressed: isPending
                                            ? () => _submitDecision(
                                                  context,
                                                  id,
                                                  'rejected',
                                                )
                                            : null,
                                        child: const Text('Reject revision'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _SpecTileGrid extends StatelessWidget {
  final List<(String, String)> items;
  const _SpecTileGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final cols = box.maxWidth >= 420 ? 2 : 1;
        final tileW = (box.maxWidth - 10 * (cols - 1)) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (k, v) in items)
              Container(
                width: tileW,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accent.groupedSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(k, style: t.textTheme.labelSmall),
                    const SizedBox(height: 3),
                    Text(
                      v,
                      style: t.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// PAGE 5 / 8 — APPEALS & STRIKES (Cancellation Appeal)
// ---------------------------------------------------------------------------

class AdminAppealsView extends StatefulWidget {
  final String? initialId;
  const AdminAppealsView({super.key, this.initialId});

  @override
  State<AdminAppealsView> createState() => _AdminAppealsViewState();
}

class _AdminAppealsViewState extends State<AdminAppealsView> {
  String _statusFilter = 'all';
  String? _selectedId;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialId;
  }

  @override
  void didUpdateWidget(covariant AdminAppealsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialId != null && widget.initialId != oldWidget.initialId) {
      _selectedId = widget.initialId;
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submitAppeal(BuildContext context, String id, String decision) async {
    final c = AppScope.of(context);
    final note = _reason.text.trim();
    if (note.length < 5) {
      c.tell('Enter a recorded administrative reason (at least 5 characters).');
      return;
    }
    await c.api.command('appeal_decision', {
      'id': id,
      'decision': decision,
      'reason': note,
    });
    _reason.clear();
    c.changed();
    c.tell(
      decision == 'approved'
          ? 'Appeal approved and booking restriction cleared.'
          : 'Appeal rejected; restriction remains active.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return QueryView(
          action: 'admin_appeals',
          data: {'status': _statusFilter, 'limit': 30, 'offset': 0},
          builder: (context, value) {
            final items = records(value);
            if (_selectedId == null ||
                !items.any((x) => '${x['id']}' == _selectedId)) {
              _selectedId = items.isEmpty ? null : '${items.first['id']}';
            }
            return ListView(
              padding: EdgeInsets.all(w >= 700 ? 24 : 16),
              children: [
                AdminHeaderBar(
                  title: _selectedId != null
                      ? 'Cancellation Appeal · ${_queueCode('appeals', _selectedId)}'
                      : 'Appeals & Strikes',
                  subtitle:
                      '3-strike booking restriction review & independent moderation check',
                  pageBadge: '5 / 8 · STRIKES & APPEALS',
                  trailing: [
                    _FilterChipPill(
                      label: 'All (${items.length})',
                      active: _statusFilter == 'all',
                      onTap: () => setState(() => _statusFilter = 'all'),
                    ),
                    _FilterChipPill(
                      label: 'Pending',
                      active: _statusFilter == 'pending',
                      onTap: () => setState(() => _statusFilter = 'pending'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  const EmptyState(
                    title: 'No cancellation appeals in this filter',
                    message:
                        'When a restricted consumer submits an appeal with evidence, it appears here for review.',
                    icon: Icons.gavel_rounded,
                  )
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final item in items)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: '${item['id']}' == _selectedId,
                              label: Text(
                                '${_queueCode('appeals', item['id'])} · ${item['consumer_name'] ?? 'Consumer'} (${stateText('${item['status']}')})',
                              ),
                              onSelected: (_) => setState(
                                () => _selectedId = '${item['id']}',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_selectedId != null)
                    QueryView(
                      key: ValueKey('appeal-$_selectedId'),
                      action: 'admin_appeal',
                      data: {'id': _selectedId},
                      builder: (context, rawDetail) {
                        final a = object(rawDetail);
                        final id = '${a['id'] ?? _selectedId}';
                        final strikes = whole(a['consecutive_strikes']);
                        final otherRestrictions =
                            whole(a['other_active_restrictions']);
                        final cancels = records(a['qualifying_cancellations']);
                        final isPending = a['status'] == 'pending';

                        return _responsiveSplit(
                          maxWidth: w - (w >= 700 ? 48 : 32),
                          left: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AdminPanelCard(
                                heading: 'CONSECUTIVE QUALIFYING CANCELLATIONS',
                                trailing: PncBadgePill(
                                  '$strikes / 3 — ${strikes >= 3 ? 'Blocked' : 'Active'}',
                                  tone: PncTone.red,
                                ),
                                child: cancels.isEmpty
                                    ? Text(
                                        'Restriction reason: ${object(a['restriction'])['explanation'] ?? 'Three consecutive qualifying consumer cancellations.'}',
                                        style: t.textTheme.bodySmall,
                                      )
                                    : _responsiveGrid(
                                        maxWidth: 620,
                                        maxColumns: 3,
                                        minTileWidth: 165,
                                        items: [
                                          for (var i = 0; i < cancels.length; i++)
                                            Container(
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                color: dark
                                                    ? const Color(0xFF281216)
                                                    : PncPalette.redSoft
                                                        .withValues(alpha: 0.6),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: PncPalette.redInk
                                                      .withValues(alpha: 0.35),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'Strike ${i + 1} · ${bookingDate(cancels[i]['updated_at'])}',
                                                    style: t.textTheme.labelSmall
                                                        ?.copyWith(
                                                      color: dark
                                                          ? const Color(
                                                              0xFFFCA5A5,
                                                            )
                                                          : PncPalette.redInk,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    bookingCode(
                                                      '${cancels[i]['id']}',
                                                    ),
                                                    style: t
                                                        .textTheme.titleSmall
                                                        ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${cancels[i]['reason'] ?? 'Qualifying cancellation'}',
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style:
                                                        t.textTheme.labelSmall,
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                              ),
                              const SizedBox(height: 14),
                              _AdminPanelCard(
                                heading: 'CONSUMER APPEAL & SUPPORTING EVIDENCE',
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      '"${a['explanation'] ?? '—'}"',
                                      style: t.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    EvidencePanel(
                                      type: 'appeal',
                                      id: id,
                                      files: records(a['files']),
                                      editable: false,
                                      purpose:
                                          'Review evidence for a cancellation appeal.',
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Icon(
                                          otherRestrictions == 0
                                              ? Icons.verified_rounded
                                              : Icons.warning_amber_rounded,
                                          size: 18,
                                          color: otherRestrictions == 0
                                              ? PncPalette.emerald
                                              : PncPalette.redInk,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            otherRestrictions == 0
                                                ? 'Independent Restriction Check: No other active moderation or abuse restrictions.'
                                                : 'Independent Restriction Check: $otherRestrictions other active suspension restriction(s) remain independent of this appeal.',
                                            style: t.textTheme.bodySmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: otherRestrictions == 0
                                                  ? (dark
                                                      ? PncPalette.emeraldBright
                                                      : PncPalette.emeraldDeep)
                                                  : PncPalette.redInk,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          right: _AdminPanelCard(
                            heading: 'Appeal Decision & Clearance',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Recorded administrative reason (required)',
                                  style: t.textTheme.bodySmall,
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _reason,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                    hintText:
                                        'Document evidence verification and clearance basis...',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? PncPalette.emeraldSoftDark
                                        : PncPalette.emeraldSoftLight,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: dark
                                          ? PncPalette.emeraldBorderDark
                                          : PncPalette.emeraldBorderLight,
                                    ),
                                  ),
                                  child: Text(
                                    'Clearance rule: Approving this appeal clears the consumer\'s booking restriction immediately and logs the decision. Rejecting keeps the restriction active until cleared through an approved administrative review.',
                                    style: t.textTheme.bodySmall?.copyWith(
                                      color: dark
                                          ? PncPalette.darkTealOnTint
                                          : PncPalette.tealOnTint,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TaskButton(
                                  label: 'Approve appeal & clear restriction',
                                  enabled: isPending,
                                  task: (_) =>
                                      _submitAppeal(context, id, 'approved'),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: PncPalette.redInk,
                                  ),
                                  onPressed: isPending
                                      ? () =>
                                          _submitAppeal(context, id, 'rejected')
                                      : null,
                                  child: const Text(
                                    'Reject appeal · restriction remains',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// PAGE 6 / 8 — REPORTS & MODERATION
// ---------------------------------------------------------------------------

class AdminModerationView extends StatefulWidget {
  final Json dashboard;
  final String? initialId;
  final AdminNavigate onNavigate;

  const AdminModerationView({
    super.key,
    required this.dashboard,
    this.initialId,
    required this.onNavigate,
  });

  @override
  State<AdminModerationView> createState() => _AdminModerationViewState();
}

class _AdminModerationViewState extends State<AdminModerationView> {
  String? _selectedId;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialId;
  }

  @override
  void didUpdateWidget(covariant AdminModerationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialId != null && widget.initialId != oldWidget.initialId) {
      _selectedId = widget.initialId;
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dashboard;
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final chatOpen = whole(d['chat_reports_open']);
    final completionOpen = whole(d['completion_disputes_open']);
    final paymentDisagreements = whole(d['payment_disagreements']);

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return QueryView(
          action: 'admin_cases',
          data: const {'status': 'all', 'limit': 40, 'offset': 0},
          builder: (context, value) {
            final allCases = records(value);
            final chatCases = allCases
                .where(
                  (x) => const ['message', 'conversation']
                      .contains(x['entity_type']),
                )
                .toList();
            final otherCases = allCases
                .where(
                  (x) => !const ['message', 'conversation']
                      .contains(x['entity_type']),
                )
                .toList();
            if (_selectedId == null ||
                !allCases.any((x) => '${x['id']}' == _selectedId)) {
              _selectedId = chatCases.isNotEmpty
                  ? '${chatCases.first['id']}'
                  : (allCases.isNotEmpty ? '${allCases.first['id']}' : null);
            }

            return ListView(
              padding: EdgeInsets.all(w >= 700 ? 24 : 16),
              children: [
                const AdminHeaderBar(
                  title: 'Reports & Moderation',
                  subtitle:
                      'Chat moderation, distinct dispute types & review governance',
                  pageBadge: '6 / 8 · REPORTS & MODERATION',
                ),
                const SizedBox(height: 16),
                _responsiveGrid(
                  maxWidth: w - (w >= 700 ? 48 : 32),
                  maxColumns: 3,
                  minTileWidth: 220,
                  items: [
                    AdminKpiCard(
                      labelText: 'Harassment / Contact Sharing',
                      value: '$chatOpen open',
                      subtitle:
                          'Abusive messages or prohibited phone/social sharing',
                      tone: PncTone.red,
                      highlightBorder: true,
                    ),
                    AdminKpiCard(
                      labelText: 'Service completion disputed',
                      value: '$completionOpen open',
                      subtitle: 'Asks whether the booked service actually finished',
                      tone: PncTone.amber,
                      highlightBorder: true,
                    ),
                    AdminKpiCard(
                      labelText: 'Payment reports disagree',
                      value: '$paymentDisagreements open',
                      subtitle:
                          'Asks what happened after service finished (see Page 7)',
                      tone: PncTone.blue,
                      highlightBorder: true,
                      onTap: () => widget
                          .onNavigate(AdminSection.paymentConfirmations),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_selectedId != null)
                  QueryView(
                    key: ValueKey('case-$_selectedId'),
                    action: 'admin_case',
                    data: {
                      'id': _selectedId,
                      'purpose':
                          'Investigate reported case and retained moderation evidence.',
                    },
                    builder: (context, rawDetail) {
                      final cs = object(rawDetail);
                      final id = '${cs['id'] ?? _selectedId}';
                      final reportedMsg = object(cs['reported_message']);
                      final chatEvidence = records(cs['chat_evidence']);
                      final review = object(cs['review']);
                      final booking = object(cs['booking']);
                      final entityType = '${cs['entity_type']}';

                      return _responsiveSplit(
                        maxWidth: w - (w >= 700 ? 48 : 32),
                        left: _AdminPanelCard(
                          heading:
                              'Case ${_queueCode('cases', id)} · ${cs['category'] ?? label(entityType)}',
                          trailing: PncBadgePill(
                            stateText('${cs['status']}'),
                            tone: cs['status'] == 'resolved'
                                ? PncTone.green
                                : PncTone.red,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${cs['explanation'] ?? '—'}',
                                style: t.textTheme.bodyMedium,
                              ),
                              if (reportedMsg.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? const Color(0xFF281216)
                                        : PncPalette.redSoft,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: PncPalette.redInk
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Text(
                                    'Reported message: "${reportedMsg['body']}"',
                                    style: t.textTheme.bodySmall?.copyWith(
                                      color: dark
                                          ? const Color(0xFFFCA5A5)
                                          : PncPalette.redInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              if (review.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Facts({
                                  'Rating': '${review['rating']} / 5',
                                  'Review body': review['body'],
                                  'Published': review['published'],
                                }),
                              ],
                              if (booking.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Facts({
                                  'Booking': bookingCode('${booking['id']}'),
                                  'Status': stateText('${booking['status']}'),
                                  'Consumer': booking['consumer_name'],
                                  'Provider': booking['provider_name'],
                                }),
                              ],
                              if (chatEvidence.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(
                                  'Retained chat transcript (${chatEvidence.length} messages)',
                                  style: t.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                for (final msg in chatEvidence.take(5))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text(
                                      '${msg['sender_name'] ?? 'Participant'} (${_pktClockShort(msg['created_at'])}): ${msg['body']}',
                                      style: t.textTheme.bodySmall,
                                    ),
                                  ),
                              ],
                              const SizedBox(height: 10),
                              Text(
                                'Direct payment is permitted; harassment & contact sharing are not.',
                                style: t.textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        right: _AdminPanelCard(
                          heading: 'Moderation Action',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _reason,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  hintText:
                                      'Enter mandatory moderation reason & notification summary...',
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton(
                                    onPressed: () async {
                                      final note = _reason.text.trim();
                                      if (note.length < 5) {
                                        AppScope.of(context).tell(
                                          'Enter a reason (at least 5 characters).',
                                        );
                                        return;
                                      }
                                      final c = AppScope.of(context);
                                      await c.api.command('case_decision', {
                                        'id': id,
                                        'status': 'resolved',
                                        'reason': note,
                                        if (entityType == 'completion' &&
                                            booking['status'] ==
                                                'completion_pending')
                                          'booking_disposition': 'complete',
                                      });
                                      _reason.clear();
                                      c.changed();
                                      c.tell('Case resolved and audited.');
                                    },
                                    child: Text(
                                      entityType == 'completion'
                                          ? 'Resolve & complete'
                                          : 'Issue warning / resolve',
                                    ),
                                  ),
                                  if (const ['review', 'message']
                                      .contains(entityType))
                                    OutlinedButton(
                                      onPressed: () async {
                                        final note = _reason.text.trim();
                                        if (note.length < 5) {
                                          AppScope.of(context).tell(
                                            'Enter a reason (at least 5 characters).',
                                          );
                                          return;
                                        }
                                        final c = AppScope.of(context);
                                        await c.api.command('moderate_content', {
                                          'id': cs['entity_id'],
                                          'case_id': id,
                                          'hidden': true,
                                          'reason': note,
                                        });
                                        _reason.clear();
                                        c.changed();
                                        c.tell('Reported content hidden.');
                                      },
                                      child: const Text('Hide content'),
                                    ),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: PncPalette.redInk,
                                    ),
                                    onPressed: () => openPage<void>(
                                      context,
                                      AdminDetail(kind: 'cases', record: cs),
                                    ),
                                    child: const Text('Full case controls'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 16),
                _AdminPanelCard(
                  heading:
                      'Reported Reviews & Service Disputes · Providers cannot delete unfavourable reviews directly',
                  trailing: PncBadgePill(
                    '${otherCases.length} records',
                    tone: PncTone.amber,
                  ),
                  child: allCases.isEmpty
                      ? const Text('No reported cases yet.')
                      : Column(
                          children: [
                            for (final cs in allCases)
                              _PriorityQueueRow(
                                queueId: _queueCode('cases', cs['id']),
                                category: label(cs['entity_type']),
                                categoryTone: cs['entity_type'] == 'completion'
                                    ? PncTone.amber
                                    : cs['entity_type'] == 'review'
                                        ? PncTone.neutral
                                        : PncTone.red,
                                subject:
                                    '${cs['category']} · ${cs['reporter_name'] ?? 'User'}',
                                submitted: _relativeAge(cs['created_at']),
                                statusText: stateText('${cs['status']}'),
                                statusTone: cs['status'] == 'resolved'
                                    ? PncTone.green
                                    : PncTone.amber,
                                actionLabel: 'Inspect →',
                                onTap: () =>
                                    setState(() => _selectedId = '${cs['id']}'),
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// PAGE 7 / 8 — PAYMENT CONFIRMATIONS (Direct consumer-to-provider model)
// ---------------------------------------------------------------------------

class AdminPaymentConfirmationsView extends StatefulWidget {
  final Json dashboard;
  final String? initialId;

  const AdminPaymentConfirmationsView({
    super.key,
    required this.dashboard,
    this.initialId,
  });

  @override
  State<AdminPaymentConfirmationsView> createState() =>
      _AdminPaymentConfirmationsViewState();
}

class _AdminPaymentConfirmationsViewState
    extends State<AdminPaymentConfirmationsView> {
  String? _selectedId;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialId;
  }

  @override
  void didUpdateWidget(covariant AdminPaymentConfirmationsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialId != null && widget.initialId != oldWidget.initialId) {
      _selectedId = widget.initialId;
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _recordOutcome(
    BuildContext context,
    String obligationId,
    String outcome,
  ) async {
    final c = AppScope.of(context);
    final note = _reason.text.trim();
    if (note.length < 5) {
      c.tell('Enter an audit reason before recording case outcome.');
      return;
    }
    await c.api.command('resolve_payment_confirmation_case', {
      'obligation_id': obligationId,
      'outcome': outcome,
      'reason': note,
    });
    _reason.clear();
    c.changed();
    c.tell(
      'Separate case outcome recorded (${label(outcome)}); original participant answers preserved.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dashboard;
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return QueryView(
          action: 'admin_payment_confirmations',
          data: const {'status': 'all', 'limit': 40, 'offset': 0},
          builder: (context, value) {
            final rows = records(value);
            if (_selectedId == null ||
                !rows.any((r) => '${r['id']}' == _selectedId)) {
              _selectedId = rows.isEmpty ? null : '${rows.first['id']}';
            }
            Json? selected;
            for (final r in rows) {
              if ('${r['id']}' == _selectedId) {
                selected = r;
                break;
              }
            }

            return ListView(
              padding: EdgeInsets.all(w >= 700 ? 24 : 16),
              children: [
                const AdminHeaderBar(
                  title: 'Payment Confirmations',
                  subtitle:
                      'Direct consumer-to-provider payment model · Dual confirmation & disagreement review',
                  pageBadge: '7 / 8 · PAYMENT CONFIRMATIONS',
                ),
                const SizedBox(height: 16),
                _responsiveGrid(
                  maxWidth: w - (w >= 700 ? 48 : 32),
                  maxColumns: 4,
                  minTileWidth: 180,
                  items: [
                    AdminKpiCard(
                      labelText: 'Disagreement (Case open)',
                      value: '${whole(d['payment_disagreements'])}',
                      subtitle: 'Conflicting participant answers',
                      tone: PncTone.red,
                      highlightBorder: true,
                    ),
                    AdminKpiCard(
                      labelText: 'Awaiting reply',
                      value: '${whole(d['awaiting_payment_confirmations'])}',
                      subtitle: 'Waiting for consumer or provider',
                      tone: PncTone.blue,
                      highlightBorder: true,
                    ),
                    AdminKpiCard(
                      labelText: 'Both report unpaid',
                      value: '${whole(d['both_unpaid_count'])}',
                      subtitle: 'Both participants answered No',
                      tone: PncTone.amber,
                    ),
                    AdminKpiCard(
                      labelText: 'Confirmed by both',
                      value: '${whole(d['confirmed_by_both_count'])}',
                      subtitle: pkrExact(d['confirmed_by_both_minor']),
                      tone: PncTone.green,
                      highlightBorder: true,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _AdminPanelCard(
                  heading: 'DIRECT PAYMENT CONFIRMATIONS',
                  child: rows.isEmpty
                      ? const Text(
                          'No completed direct-payment bookings recorded yet.',
                        )
                      : Column(
                          children: [
                            for (final r in rows)
                              _PaymentConfirmationRow(
                                row: r,
                                selected: '${r['id']}' == _selectedId,
                                onTap: () => setState(
                                  () => _selectedId = '${r['id']}',
                                ),
                              ),
                          ],
                        ),
                ),
                if (selected != null) ...[
                  const SizedBox(height: 16),
                  _AdminPanelCard(
                    heading:
                        'Open Case · ${bookingCode('${selected['booking_id'] ?? selected['id']}')} (${pkrExact(selected['amount_minor'])})',
                    trailing: const PncBadgePill(
                      'Original answers preserved',
                      tone: PncTone.red,
                    ),
                    borderColor: PncPalette.redInk.withValues(alpha: 0.4),
                    child: _responsiveSplit(
                      maxWidth: w - (w >= 700 ? 84 : 52),
                      left: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _responsiveGrid(
                            maxWidth: 560,
                            maxColumns: 2,
                            minTileWidth: 210,
                            items: [
                              _ImmutableAnswerCard(
                                heading: 'Consumer answer (immutable)',
                                answered: selected['consumer_confirmed'],
                                at: selected['consumer_confirmed_at'],
                                note: selected['consumer_payment_note'],
                                participant:
                                    '${selected['consumer_name'] ?? 'Consumer'}',
                              ),
                              _ImmutableAnswerCard(
                                heading: 'Provider answer (immutable)',
                                answered: selected['provider_confirmed'],
                                at: selected['provider_confirmed_at'],
                                note: selected['provider_payment_note'],
                                participant:
                                    '${selected['provider_name'] ?? 'Provider'}',
                              ),
                            ],
                          ),
                          if (selected['admin_resolution'] != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: accent.groupedSurface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: accent.hairline),
                              ),
                              child: Text(
                                'Recorded separate case outcome: ${label(selected['admin_resolution'])} · ${selected['admin_resolution_reason'] ?? ''} (${dateTimeText(selected['admin_resolved_at'])})',
                                style: t.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                          if (records(selected['case_files']).isNotEmpty) ...[
                            const SizedBox(height: 12),
                            EvidencePanel(
                              type: 'case',
                              id: '${selected['open_case_id'] ?? selected['id']}',
                              files: records(selected['case_files']),
                              editable: false,
                              purpose:
                                  'Inspect payment transfer proof for disagreement case.',
                            ),
                          ],
                        ],
                      ),
                      right: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Record Separate Case Outcome',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Recording a case outcome never overwrites either participant\'s original Yes/No answer.',
                            style: t.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            key: const ValueKey('admin-payment-case-reason'),
                            controller: _reason,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              hintText:
                                  'Reviewed transfer screenshot and timestamp. Recording case outcome separately...',
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              TaskButton(
                                key: const ValueKey(
                                  'admin-resolve-paid-verified',
                                ),
                                label: 'Resolve: Paid verified',
                                task: (_) => _recordOutcome(
                                  context,
                                  '${selected!['id']}',
                                  'paid_verified',
                                ),
                              ),
                              OutlinedButton(
                                key: const ValueKey('admin-resolve-unpaid'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: dark
                                      ? const Color(0xFFFCA5A5)
                                      : PncPalette.redInk,
                                ),
                                onPressed: () => _recordOutcome(
                                  context,
                                  '${selected!['id']}',
                                  'unpaid',
                                ),
                                child: const Text('Resolve: Unpaid'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _PaymentConfirmationRow extends StatelessWidget {
  final Json row;
  final bool selected;
  final VoidCallback onTap;

  const _PaymentConfirmationRow({
    required this.row,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);
    final st = '${row['confirmation_status'] ?? 'awaiting_confirmations'}';
    final isDisagreement = st == 'disagreement';
    final tone = switch (st) {
      'confirmed_by_both' => PncTone.green,
      'disagreement' => PncTone.red,
      'both_report_unpaid' || 'one_reports_unpaid' => PncTone.amber,
      _ => PncTone.blue,
    };
    String ansText(dynamic v, dynamic at) {
      if (v == true) return 'Yes · ${_pktClockShort(at)}';
      if (v == false) return 'No · ${_pktClockShort(at)}';
      return 'No reply yet';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: selected
            ? (isDisagreement
                ? (dark ? const Color(0xFF281216) : PncPalette.redSoft)
                : (dark
                    ? PncPalette.emeraldSoftDark
                    : PncPalette.emeraldSoftLight))
            : accent.groupedSurface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? (isDisagreement ? PncPalette.redInk : PncPalette.emerald)
              : accent.hairline,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    bookingCode('${row['booking_id'] ?? row['id']}'),
                    style: t.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    pkrExact(row['amount_minor']),
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              Text(
                'Consumer: ${ansText(row['consumer_confirmed'], row['consumer_confirmed_at'])}',
                style: t.textTheme.bodySmall?.copyWith(
                  color: row['consumer_confirmed'] == true
                      ? (dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep)
                      : row['consumer_confirmed'] == false
                          ? PncPalette.redInk
                          : t.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Provider: ${ansText(row['provider_confirmed'], row['provider_confirmed_at'])}',
                style: t.textTheme.bodySmall?.copyWith(
                  color: row['provider_confirmed'] == true
                      ? (dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep)
                      : row['provider_confirmed'] == false
                          ? PncPalette.redInk
                          : t.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              PncBadgePill(directPaymentStatusLabel(st), tone: tone),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImmutableAnswerCard extends StatelessWidget {
  final String heading;
  final dynamic answered;
  final dynamic at;
  final dynamic note;
  final String participant;

  const _ImmutableAnswerCard({
    required this.heading,
    required this.answered,
    required this.at,
    required this.note,
    required this.participant,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final yes = answered == true;
    final no = answered == false;
    final border = yes
        ? PncPalette.emerald.withValues(alpha: 0.45)
        : no
            ? PncPalette.redInk.withValues(alpha: 0.45)
            : PncAccentTheme.of(context).hairline;
    final bg = yes
        ? (dark ? PncPalette.emeraldSoftDark : PncPalette.emeraldSoftLight)
        : no
            ? (dark
                ? const Color(0xFF281216)
                : PncPalette.redSoft.withValues(alpha: 0.6))
            : PncAccentTheme.of(context).groupedSurface;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$heading · $participant',
            style: t.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            yes
                ? 'Yes · ${_pktClockShort(at)} PKT'
                : no
                    ? 'No · ${_pktClockShort(at)} PKT'
                    : 'No reply yet',
            style: t.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: yes
                  ? (dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep)
                  : no
                      ? (dark ? const Color(0xFFFCA5A5) : PncPalette.redInk)
                      : t.colorScheme.onSurface,
            ),
          ),
          if ('${note ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('"$note"', style: t.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// PAGE 8 / 8 — AUDIT HISTORY & PILOT METRICS (+ Users/Restrictions/Data Reqs)
// ---------------------------------------------------------------------------

class AdminAuditMetricsView extends StatefulWidget {
  final Json dashboard;
  const AdminAuditMetricsView({super.key, required this.dashboard});

  @override
  State<AdminAuditMetricsView> createState() => _AdminAuditMetricsViewState();
}

class _AdminAuditMetricsViewState extends State<AdminAuditMetricsView> {
  final _search = TextEditingController();
  String _query = '';
  int _subTab = 0; // 0 = Audit Log, 1 = Users, 2 = Restrictions, 3 = Data Reqs

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dashboard;
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final confirmedMinor = whole(d['confirmed_by_both_minor']);
    final completedBookings = whole(d['completed_bookings']);
    final confirmedCount = whole(d['confirmed_by_both_count']);
    final awaiting = whole(d['awaiting_payment_confirmations']);
    final disagreements = whole(d['payment_disagreements']);
    final bothUnpaid = whole(d['both_unpaid_count']);

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return ListView(
          padding: EdgeInsets.all(w >= 700 ? 24 : 16),
          children: [
            AdminHeaderBar(
              title: 'Audit History & Pilot Metrics',
              subtitle:
                  'Protected append-only UTC audit records & aggregate JSON export',
              pageBadge: '8 / 8 · AUDIT & METRICS',
              trailing: [
                FilledButton.icon(
                  onPressed: () =>
                      openPage<void>(context, const MetricsPage()),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Export aggregate report'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _responsiveGrid(
              maxWidth: w - (w >= 700 ? 48 : 32),
              maxColumns: 4,
              minTileWidth: 180,
              items: [
                AdminKpiCard(
                  labelText: 'Amount confirmed by both',
                  value: pkrExact(confirmedMinor),
                  subtitle: 'Counted only when both answered Yes',
                  tone: PncTone.green,
                  highlightBorder: true,
                ),
                AdminKpiCard(
                  labelText: 'Completed Bookings',
                  value: '$completedBookings',
                  subtitle: '$confirmedCount confirmed by both parties',
                  tone: PncTone.green,
                ),
                AdminKpiCard(
                  labelText: 'Unanswered Confirmations',
                  value: '$awaiting',
                  subtitle: 'Awaiting participant reply',
                  tone: PncTone.blue,
                ),
                AdminKpiCard(
                  labelText: 'Payment Disagreements',
                  value: '$disagreements',
                  subtitle: '$bothUnpaid both unpaid · $disagreements open case',
                  tone: PncTone.red,
                  highlightBorder: true,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChipPill(
                  label: 'Protected Audit Log (UTC)',
                  active: _subTab == 0,
                  onTap: () => setState(() => _subTab = 0),
                ),
                _FilterChipPill(
                  label: 'Users (${whole(d['total_users'])})',
                  active: _subTab == 1,
                  onTap: () => setState(() => _subTab = 1),
                ),
                _FilterChipPill(
                  label: 'Restrictions (${whole(d['active_restrictions'])})',
                  active: _subTab == 2,
                  onTap: () => setState(() => _subTab = 2),
                ),
                _FilterChipPill(
                  label: 'Data Requests',
                  active: _subTab == 3,
                  onTap: () => setState(() => _subTab = 3),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_subTab == 0)
              _AdminPanelCard(
                heading: 'Protected Append-Only Audit Log (UTC)',
                trailing: SizedBox(
                  width: w >= 600 ? 290 : double.infinity,
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Search by correlation ID, actor, or action...',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.search_rounded, size: 18),
                        onPressed: () =>
                            setState(() => _query = _search.text.trim()),
                      ),
                    ),
                    onSubmitted: (v) => setState(() => _query = v.trim()),
                  ),
                ),
                child: QueryView(
                  action: 'admin_audit',
                  data: {'action': _query, 'limit': 30, 'offset': 0},
                  builder: (context, value) {
                    final logs = records(value);
                    if (logs.isEmpty) {
                      return const Text('No matching audit records found.');
                    }
                    return Column(
                      children: [
                        for (final row in logs)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: accent.groupedSurface.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: accent.hairline),
                            ),
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${row['created_at'] ?? '—'}',
                                  style: t.textTheme.labelSmall?.copyWith(
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                Text(
                                  'CORR-${identifier(row['correlation_id'])}',
                                  style: t.textTheme.labelSmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                PncBadgePill(
                                  '${row['action'] ?? 'event'}'.toUpperCase(),
                                  tone: _auditTone('${row['action']}'),
                                ),
                                Text(
                                  '${row['actor_name'] ?? (row['actor_id'] == null ? 'System' : identifier(row['actor_id']))}',
                                  style: t.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${row['entity_type'] ?? ''} ${row['entity_id'] == null ? '' : identifier(row['entity_id'])}',
                                  style: t.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              )
            else if (_subTab == 1)
              SizedBox(
                height: 520,
                child: const AdminList(kind: 'users'),
              )
            else if (_subTab == 2)
              SizedBox(
                height: 520,
                child: const AdminList(kind: 'restrictions'),
              )
            else
              SizedBox(
                height: 520,
                child: const AdminList(kind: 'data_requests'),
              ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: accent.groupedSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.hairline),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Lahore pilot · Staging · Aggregate JSON export excludes CNIC, tokens & personal contacts',
                    style: t.textTheme.labelSmall,
                  ),
                  Text(
                    'Retention: 12 months audit · 180 days chat · 90 days superseded KYC',
                    style: t.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  PncTone _auditTone(String action) {
    if (action.contains('approved') || action.contains('confirmed')) {
      return PncTone.green;
    }
    if (action.contains('suspend') || action.contains('reject')) {
      return PncTone.red;
    }
    if (action.contains('appeal') || action.contains('dispute')) {
      return PncTone.amber;
    }
    return PncTone.blue;
  }
}
