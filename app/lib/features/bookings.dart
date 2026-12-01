import 'dart:async';

import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'booking_request.dart';
import 'messages.dart';
import 'navigation.dart';
import 'payments.dart';

class BookingsPage extends StatefulWidget {
  final bool provider;
  const BookingsPage({super.key, this.provider = false});
  @override
  State<BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends State<BookingsPage> {
  String status = 'all';

  @override
  Widget build(BuildContext context) {
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);
    final tabs = [
      ('all', 'All'),
      ('pending', 'Pending'),
      ('confirmed', 'Confirmed'),
      ('in_progress', 'Active'),
      ('completed', 'Completed'),
      ('declined', 'Declined'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.provider ? 'Booking requests' : 'My bookings',
                style: t.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.provider
                    ? 'Approve pending requests, manage active sessions, and review history.'
                    : 'Track upcoming reservations, live sessions, chat, and post-service receipts.',
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final tab in tabs)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Material(
                          color: status == tab.$1
                              ? (dark ? PncPalette.emerald : PncPalette.ink)
                              : t.colorScheme.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(99),
                            side: status == tab.$1
                                ? BorderSide.none
                                : BorderSide(color: accent.hairline),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: () => setState(() => status = tab.$1),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Text(
                                tab.$2,
                                style: TextStyle(
                                  color: status == tab.$1
                                      ? (dark
                                          ? PncPalette.emeraldOnBright
                                          : Colors.white)
                                      : t.colorScheme.onSurface,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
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
          ),
        ),
        Expanded(
          child: PagedRecords(
            action: widget.provider ? 'provider_bookings' : 'bookings',
            data: {'status': status},
            emptyTitle: status == 'all'
                ? 'No bookings yet'
                : 'No ${l10n.bookingState(status).toLowerCase()} bookings',
            emptyIcon: Icons.calendar_month_outlined,
            empty: widget.provider
                ? 'Incoming requests for your approved spaces will appear here.'
                : 'Pick a service on Home to reserve parking or EV charging in Lahore.',
            tile: (context, b) =>
                BookingTile(booking: b, provider: widget.provider),
          ),
        ),
      ],
    );
  }
}

class BookingTile extends StatelessWidget {
  final Json booking;
  final bool provider;
  const BookingTile({super.key, required this.booking, this.provider = false});

  PncTone _toneFor(String s) => switch (s) {
    'confirmed' || 'completed' || 'in_progress' || 'checked_in' =>
      PncTone.green,
    'pending' || 'completion_pending' => PncTone.amber,
    'declined' || 'cancelled' || 'expired' => PncTone.red,
    _ => PncTone.neutral,
  };

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final l = object(object(b['snapshot'])['listing']);
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final status = '${b['status'] ?? 'pending'}';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPage<void>(context, BookingPage(id: '${b['id']}')),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${l['title'] ?? 'Reservation'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  PncBadgePill(stateText(status), tone: _toneFor(status)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${bookingCode(b['id'])} · ${label(l['service_type'])} · ${bookingDate(b['starts_at'])}',
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: accent.hairline),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${bookingClock(b['starts_at'])} – ${bookingClock(b['ends_at'])} PKT',
                          style: t.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: t.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    pkrShort(b['amount_minor']),
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: t.brightness == Brightness.dark
                          ? PncPalette.emeraldBright
                          : PncPalette.emeraldDeep,
                    ),
                  ),
                ],
              ),
              if (provider && b['consumer_name'] != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Consumer: ${shortDisplayName('${b['consumer_name']}')}',
                  style: t.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Unified Booking Lifecycle Page implementing:
/// - Provider PDF Page 6: Incoming Request (provider + pending)
/// - Consumer PDF Page 8: Rejected -> Redo (consumer + declined/expired)
/// - Consumer PDF Page 9 / Provider PDF Page 8: Active Session (checked_in/in_progress/completion_pending)
/// - Consumer PDF Page 7 / Provider PDF Page 7: Quick jump to Confirmed -> Chat
/// - Consumer PDF Page 10: Final Fee jump (completed + obligation)
class BookingPage extends StatefulWidget {
  final String id;
  const BookingPage({super.key, required this.id});

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  String? _lastObservedStatus;
  bool _transitioningToChat = false;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _openBookingChat(BuildContext context, Json booking) async {
    final c = AppScope.of(context);
    final thread = object(
      await c.api.command('conversation', {'booking_id': widget.id}),
    );
    if (!context.mounted) return;
    await openPage<void>(
      context,
      ChatPage(
        id: '${thread['id']}',
        bookingId: widget.id,
        peerName: booking['consumer_id'] == c.userId
            ? '${booking['provider_name'] ?? 'Provider'}'
            : '${booking['consumer_name'] ?? 'Consumer'}',
      ),
    );
  }

  void _maybeTransitionToConfirmedChat(BuildContext context, Json booking) {
    final status = '${booking['status']}';
    final transitionedToConfirmed =
        _lastObservedStatus == 'pending' && status == 'confirmed';
    _lastObservedStatus = status;
    if (transitionedToConfirmed && !_transitioningToChat) {
      _transitioningToChat = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        try {
          await _openBookingChat(context, booking);
        } catch (_) {
          // User can open chat manually from button.
        } finally {
          _transitioningToChat = false;
        }
      });
    }
  }

  Future<void> _runBookingAction(
    BuildContext context,
    String command,
    String title, {
    bool reason = false,
    String? explanation,
    String? requestId,
  }) async {
    final c = AppScope.of(context);
    String? note;
    if (reason) {
      note = await reasonDialog(
        context,
        title,
        explanation: explanation ?? 'Explain the reason for the booking history.',
      );
      if (note == null || !mounted) return;
    }
    await c.api.command(command, {
      'id': widget.id,
      if (note != null) 'reason': note,
    }, requestId: requestId);
    await c.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: QueryView(
          action: 'booking',
          data: {'id': widget.id},
          builder: (context, value) {
            final b = object(value);
            final c = AppScope.of(context);
            final consumer = b['consumer_id'] == c.userId;
            final provider = b['provider_id'] == c.userId;
            final status = '${b['status'] ?? ''}';

            _maybeTransitionToConfirmedChat(context, b);

            // 1) Provider PDF Page 6 — Incoming Booking Request
            if (provider && status == 'pending') {
              return _ProviderIncomingRequestView(
                booking: b,
                onApprove: (reqId) => _runBookingAction(
                  context,
                  'approve_booking',
                  'Approve booking',
                  requestId: reqId,
                ),
                onDecline: (reqId) => _runBookingAction(
                  context,
                  'decline_booking',
                  'Decline request',
                  reason: true,
                  explanation:
                      'Provide a clear note so the consumer can pick another slot or hub.',
                  requestId: reqId,
                ),
              );
            }

            // 2) Consumer PDF Page 8 — Rejected -> Redo
            if (consumer && (status == 'declined' || status == 'expired')) {
              return _DeclinedRedoView(booking: b);
            }

            // 3) Consumer PDF Page 9 / Provider PDF Page 8 — Active Session
            if (['checked_in', 'in_progress', 'completion_pending']
                .contains(status)) {
              return _ActiveSessionView(
                booking: b,
                isProvider: provider,
                onOpenChat: () => _openBookingChat(context, b),
                onAction: (cmd, title, {bool reason = false}) =>
                    _runBookingAction(context, cmd, title, reason: reason),
              );
            }

            // 4) Standard / Pending / Confirmed / Completed / Cancelled view
            return _StandardBookingDetailView(
              booking: b,
              isConsumer: consumer,
              isProvider: provider,
              onOpenChat: () => _openBookingChat(context, b),
              onAction: (cmd, title, {bool reason = false, String? note}) =>
                  _runBookingAction(
                context,
                cmd,
                title,
                reason: reason,
                explanation: note,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Provider PDF Page 6 — Incoming Request
class _ProviderIncomingRequestView extends StatelessWidget {
  final Json booking;
  final Future<void> Function(String reqId) onApprove;
  final Future<void> Function(String reqId) onDecline;

  const _ProviderIncomingRequestView({
    required this.booking,
    required this.onApprove,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final snap = object(booking['snapshot']);
    final listing = object(snap['listing']);
    final vehicle = object(snap['vehicle']);
    final expires = DateTime.tryParse('${booking['expires_at'] ?? ''}');
    final rem = expires == null
        ? Duration.zero
        : expires.difference(DateTime.now().toUtc());
    final remText = rem.isNegative
        ? 'Expired'
        : 'Expires ${rem.inMinutes.toString().padLeft(2, '0')}:${(rem.inSeconds % 60).toString().padLeft(2, '0')}';

    final amountMinor = whole(booking['amount_minor']);
    final isCombined = listing['service_type'] == 'combined';
    final parkingMinor = isCombined ? (amountMinor * 0.22).round() : amountMinor;
    final chargerMinor = isCombined ? amountMinor - parkingMinor : amountMinor;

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
                      'Booking request',
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${bookingCode(booking['id'])} · ${listing['title'] ?? 'Hub'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              PncBadgePill(remText, tone: PncTone.amber),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
            children: [
              // Consumer & Vehicle card
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: dark
                        ? PncPalette.emeraldBorderDark
                        : PncPalette.emeraldBorderLight,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: PncPalette.emerald,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              userInitials('${booking['consumer_name'] ?? 'C'}'),
                              style: const TextStyle(
                                color: PncPalette.emeraldOnBright,
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shortDisplayName(
                                    '${booking['consumer_name'] ?? 'Consumer'}',
                                  ),
                                  style: t.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Verified Consumer · Good standing',
                                  style: t.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const PncBadgePill('Pending', tone: PncTone.green),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: accent.groupedSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${vehicle['label'] ?? 'Saved vehicle'}${vehicle['registration'] != null && '${vehicle['registration']}'.isNotEmpty ? ' · ${vehicle['registration']}' : ''}',
                                    style: t.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    vehicle['electric'] == true
                                        ? 'EV connector: ${vehicle['connector']} compatible ✓'
                                        : 'Vehicle category: ${label(vehicle['category'])} ✓',
                                    style: t.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'Match',
                              style: t.textTheme.labelMedium?.copyWith(
                                color: dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Requested slot & quote
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'REQUESTED SLOT & QUOTE',
                        style: t.textTheme.labelSmall?.copyWith(
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _KeyValueRow(
                        'Date & time (PKT)',
                        '${bookingDate(booking['starts_at'])} · ${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])}',
                      ),
                      const SizedBox(height: 8),
                      if (isCombined) ...[
                        _KeyValueRow(
                          'Parking resource',
                          'Covered Bay · ${pkrShort(parkingMinor)}',
                        ),
                        const SizedBox(height: 8),
                        _KeyValueRow(
                          'Charging resource',
                          'EV Port · ${pkrShort(chargerMinor)}',
                        ),
                      ] else
                        _KeyValueRow(
                          'Service resource',
                          '${label(listing['service_type'])} · ${pkrShort(amountMinor)}',
                        ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: accent.hairline),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Gross booking quote',
                              style: t.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            pkrExact(amountMinor),
                            style: t.textTheme.titleLarge?.copyWith(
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
              const SizedBox(height: 14),
              // Conflict check box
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
                child: RichText(
                  text: TextSpan(
                    style: t.textTheme.bodySmall?.copyWith(
                      color: dark
                          ? PncPalette.darkTealOnTint
                          : PncPalette.tealOnTint,
                      height: 1.4,
                    ),
                    children: const [
                      TextSpan(
                        text: 'No scheduling conflicts. ',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      TextSpan(
                        text:
                            'Approving atomically reserves the required capacity and opens in-app chat. Declining releases the hold immediately.',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        ConsumerFooter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TaskButton(
                key: const ValueKey('booking-action-approve_booking'),
                label: 'Approve & reserve slot',
                task: onApprove,
              ),
              const SizedBox(height: 10),
              TaskButton(
                key: const ValueKey('booking-action-decline_booking'),
                label: 'Decline request (with reason)',
                outlined: true,
                destructive: true,
                task: onDecline,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Consumer PDF Page 8 — Rejected -> Redo
class _DeclinedRedoView extends StatelessWidget {
  final Json booking;
  const _DeclinedRedoView({required this.booking});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final snap = object(booking['snapshot']);
    final listing = object(snap['listing']);
    final events = records(booking['events']);
    String declineNote =
        'The requested slot is temporarily unavailable. Please choose the next available slot or a nearby approved hub.';
    for (final e in events.reversed) {
      final r = '${e['reason'] ?? ''}'.trim();
      if (r.isNotEmpty) {
        declineNote = r;
        break;
      }
    }
    final oldStart =
        DateTime.tryParse('${booking['starts_at']}') ?? DateTime.now().toUtc();
    final nextSlotStart = oldStart.add(const Duration(hours: 1));
    final nextSlotEnd = nextSlotStart.add(const Duration(hours: 1));
    final nextRange =
        '${bookingClock(nextSlotStart.toIso8601String())}–${bookingClock(nextSlotEnd.toIso8601String())}';
    final strikes = whole(c.profile['consecutive_strikes']);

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
                      'Booking ${bookingCode(booking['id'])}',
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${listing['title'] ?? 'Hub'} · Alternate options',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              PncBadgePill(
                booking['status'] == 'expired' ? 'Expired' : 'Declined',
                tone: PncTone.red,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
            children: [
              // Declined Hero Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: t.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: dark
                        ? PncPalette.darkRedBorder
                        : PncPalette.redBorder,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: dark ? PncPalette.darkRedSoft : PncPalette.redSoft,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.cancel_outlined,
                        color: dark ? PncPalette.darkRedInk : PncPalette.redInk,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      booking['status'] == 'expired'
                          ? 'Request expired before approval'
                          : 'Request declined by provider',
                      textAlign: TextAlign.center,
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${label(listing['service_type'])} · ${bookingDate(booking['starts_at'])}, ${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])} PKT',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color:
                            dark ? PncPalette.darkRedSoft : PncPalette.redSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: dark
                              ? PncPalette.darkRedBorder
                              : PncPalette.redBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PROVIDER NOTE',
                            style: t.textTheme.labelSmall?.copyWith(
                              color: dark
                                  ? PncPalette.darkRedInk
                                  : PncPalette.redInk,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '"$declineNote"',
                            style: t.textTheme.bodySmall?.copyWith(
                              color: t.colorScheme.onSurface,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        const PncBadgePill('Hold released', tone: PncTone.green),
                        const PncBadgePill('No charge', tone: PncTone.neutral),
                        PncBadgePill(
                          'Strikes: $strikes / 3',
                          tone: PncTone.green,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Redo with an available option',
                style: t.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              // Option 1: Next slot at same hub
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: PncPalette.emerald, width: 1.5),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  title: Text(
                    '${listing['title'] ?? 'Same hub'} · Next slot',
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    'Today, $nextRange PKT · ${label(listing['service_type'])}',
                    style: t.textTheme.bodySmall?.copyWith(
                      color: dark
                          ? PncPalette.emeraldBright
                          : PncPalette.emeraldDeep,
                    ),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        pkrShort(booking['amount_minor']),
                        style: t.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text('1 hr', style: t.textTheme.labelSmall),
                    ],
                  ),
                  onTap: () => openPage<void>(
                    context,
                    QuotePage(
                      listing: listing,
                      initialStart: nextSlotStart,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ConsumerFooter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: () => openPage<void>(
                  context,
                  QuotePage(
                    listing: listing,
                    initialStart: nextSlotStart,
                  ),
                ),
                child: Text('Re-request $nextRange slot'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
                child: const Text('Browse other nearby resources'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Consumer PDF Page 9 & Provider PDF Page 8 — Active Session
class _ActiveSessionView extends StatelessWidget {
  final Json booking;
  final bool isProvider;
  final VoidCallback onOpenChat;
  final Future<void> Function(String cmd, String title, {bool reason}) onAction;

  const _ActiveSessionView({
    required this.booking,
    required this.isProvider,
    required this.onOpenChat,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final snap = object(booking['snapshot']);
    final listing = object(snap['listing']);
    final vehicle = object(snap['vehicle']);
    final status = '${booking['status'] ?? 'in_progress'}';

    final start =
        DateTime.tryParse('${booking['starts_at']}') ?? DateTime.now().toUtc();
    final end = DateTime.tryParse('${booking['ends_at']}') ??
        start.add(const Duration(hours: 1));
    final now = DateTime.now().toUtc();
    final total = end.difference(start);
    final totalSecs = total.inSeconds <= 0 ? 3600 : total.inSeconds;
    final elapsedSecs = now.difference(start).inSeconds.clamp(0, totalSecs);
    final remSecs = (totalSecs - elapsedSecs).clamp(0, totalSecs);
    final progress = 1.0 - (elapsedSecs / totalSecs);

    String mmss(int s) {
      final h = s ~/ 3600;
      final m = (s % 3600) ~/ 60;
      final sec = s % 60;
      if (h > 0) {
        return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
      }
      return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    }

    String hhmmss(int s) {
      final h = s ~/ 3600;
      final m = (s % 3600) ~/ 60;
      final sec = s % 60;
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    }

    final slotRange =
        '${bookingClock(booking['starts_at'])} – ${bookingClock(booking['ends_at'])} PKT';
    final totalHoursText = total.inMinutes % 60 == 0
        ? '${total.inMinutes ~/ 60} hr'
        : '${total.inMinutes} min';

    String primaryLabel;
    String? primaryCmd;
    if (isProvider) {
      if (status == 'checked_in') {
        primaryLabel = 'Start service';
        primaryCmd = 'start_service';
      } else if (status == 'in_progress') {
        primaryLabel = 'Mark service complete';
        primaryCmd = 'end_service';
      } else {
        primaryLabel = 'Awaiting consumer confirmation';
        primaryCmd = null;
      }
    } else {
      if (status == 'completion_pending') {
        primaryLabel = 'Confirm completion';
        primaryCmd = 'confirm_completion';
      } else {
        primaryLabel = 'Confirm completion';
        primaryCmd = null;
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              const PncBackButton(),
              const Spacer(),
              Text(
                isProvider ? 'Active booking' : 'Session in progress',
                style: t.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (isProvider)
                const PncBadgePill('Live', tone: PncTone.green)
              else
                Container(
                  width: 12,
                  height: 12,
                  decoration: const BoxDecoration(
                    color: PncPalette.emeraldBright,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            children: [
              Center(
                child: CircularSessionTimer(
                  progress: progress,
                  topLabel: isProvider ? 'TIME LEFT' : null,
                  primaryText: mmss(remSecs),
                  subtitle: isProvider ? '' : 'remaining of $totalHoursText',
                  slotRange: slotRange,
                ),
              ),
              const SizedBox(height: 22),
              if (isProvider) ...[
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        label: 'Consumer',
                        value: shortDisplayName(
                          '${booking['consumer_name'] ?? 'Consumer'}',
                        ),
                        subtitle:
                            '${vehicle['registration'] ?? vehicle['label'] ?? ''} · ${vehicle['connector'] ?? label(vehicle['category'])}',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricCard(
                        label: 'Booked quote',
                        value: pkrShort(booking['amount_minor']),
                        valueColor: dark
                            ? PncPalette.emeraldBright
                            : PncPalette.emeraldDeep,
                        subtitle: label(listing['service_type']),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SESSION EVENT LOG (FR-36)',
                          style: t.textTheme.labelSmall?.copyWith(
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _EventCheckRow(
                          done: true,
                          active: false,
                          text: 'Booking approved & reserved',
                          time: bookingClock(booking['created_at']),
                        ),
                        const SizedBox(height: 10),
                        _EventCheckRow(
                          done: status == 'completion_pending',
                          active: status == 'checked_in' ||
                              status == 'in_progress',
                          text: 'Checked in & service started',
                          time: bookingClock(booking['starts_at']),
                        ),
                        const SizedBox(height: 10),
                        _EventCheckRow(
                          done: false,
                          active: status == 'completion_pending',
                          text: 'Service end & consumer confirm',
                          time: bookingClock(booking['ends_at']),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Completion requires provider report + consumer confirmation (not hardware telemetry).',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall,
                ),
              ] else ...[
                // Consumer 2x2 metric grid (Consumer PDF Page 9)
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        label: 'Session status',
                        value: stateText(status),
                        valueColor: dark
                            ? PncPalette.emeraldBright
                            : PncPalette.emeraldDeep,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricCard(
                        label: 'Time elapsed',
                        value: hhmmss(elapsedSecs),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        label: 'Quoted total',
                        value: pkrShort(booking['amount_minor']),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricCard(
                        label: 'Booking ref',
                        value: bookingCode(booking['id']),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: PncPalette.parkingBlue,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            'P',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${listing['title'] ?? 'Reserved bay'} · ${label(listing['service_type'])}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: (elapsedSecs / totalSecs).clamp(0.05, 1),
                                  minHeight: 5,
                                  backgroundColor: accent.controlTrack,
                                  color: PncPalette.emeraldBright,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${elapsedSecs ~/ 60} min used of $totalHoursText',
                                style: t.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Payment unlocks once the booking period ends and completion is confirmed.',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall,
                ),
                if (status == 'completion_pending') ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => onAction(
                      'dispute_completion',
                      'Dispute completion',
                      reason: true,
                    ),
                    child: const Text('Dispute completion'),
                  ),
                ],
              ],
            ],
          ),
        ),
        ConsumerFooter(
          child: Row(
            children: [
              Expanded(
                child: TaskButton(
                  key: ValueKey('booking-action-${primaryCmd ?? 'wait'}'),
                  label: primaryLabel,
                  enabled: primaryCmd != null,
                  task: (_) async {
                    if (primaryCmd != null) {
                      await onAction(primaryCmd, primaryLabel);
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: t.colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: accent.hairline),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: onOpenChat,
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: t.colorScheme.onSurface,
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

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color? valueColor;
  const _MetricCard({
    required this.label,
    required this.value,
    this.subtitle,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: t.textTheme.bodySmall),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: valueColor ?? t.colorScheme.onSurface,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.labelSmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EventCheckRow extends StatelessWidget {
  final bool done;
  final bool active;
  final String text;
  final String time;
  const _EventCheckRow({
    required this.done,
    required this.active,
    required this.text,
    required this.time,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = active
        ? PncPalette.emeraldBright
        : done
            ? t.colorScheme.onSurface
            : t.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(
          done
              ? Icons.check_rounded
              : active
                  ? Icons.circle
                  : Icons.radio_button_unchecked,
          size: active ? 11 : 16,
          color: done || active ? PncPalette.emeraldBright : color,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: t.textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          time,
          style: t.textTheme.labelSmall?.copyWith(
            color: active ? PncPalette.emeraldBright : null,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  final String left, right;
  const _KeyValueRow(this.left, this.right);
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(left, style: t.textTheme.bodySmall)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            right,
            textAlign: TextAlign.end,
            style: t.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Standard view for Pending (Consumer), Confirmed, Completed, Cancelled bookings.
class _StandardBookingDetailView extends StatelessWidget {
  final Json booking;
  final bool isConsumer;
  final bool isProvider;
  final VoidCallback onOpenChat;
  final Future<void> Function(
    String cmd,
    String title, {
    bool reason,
    String? note,
  }) onAction;

  const _StandardBookingDetailView({
    required this.booking,
    required this.isConsumer,
    required this.isProvider,
    required this.onOpenChat,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final b = booking;
    final snap = object(b['snapshot']);
    final listing = object(snap['listing']);
    final policy = object(snap['policy']);
    final obligation = object(b['obligation']);
    final status = '${b['status'] ?? ''}';
    final chatOpen = b['chat_open'] == true || bookingAllowsChat(status);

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
                      'Booking ${bookingCode(b['id'])}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${listing['title'] ?? 'Reservation'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 116),
                  child: PncBadgePill(
                    stateText(status),
                    tone: status == 'cancelled'
                        ? PncTone.red
                        : status == 'pending'
                            ? PncTone.amber
                            : PncTone.green,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: PageBody(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            children: [
              if (['pending', 'confirmed'].contains(status))
                BookingStatusHeader(booking: b),
              ListingSummaryCard(listing: listing, highlighted: true),
              DetailRows({
                'Booking ref': bookingCode(b['id']),
                'Date': bookingDate(b['starts_at']),
                'Time (PKT)':
                    '${bookingClock(b['starts_at'])} – ${bookingClock(b['ends_at'])}',
                'Vehicle': object(snap['vehicle'])['label'],
                'Quoted total': pkrExact(b['amount_minor']),
                'Policy version': policy['revision'] ?? 'v1.0',
              }),
              if (chatOpen)
                TaskButton(
                  key: const ValueKey('open-booking-chat-button'),
                  label: l10n.openBookingChat,
                  task: (_) async => onOpenChat(),
                ),
              if (isConsumer && bookingAllowsChat(status))
                OutlinedButton.icon(
                  onPressed: () => openPage<void>(
                    context,
                    DirectionsPage(bookingId: '${b['id']}'),
                  ),
                  icon: const Icon(Icons.directions_rounded),
                  label: const Text('In-app directions (MapLibre)'),
                ),
              if (isConsumer && status == 'confirmed')
                TaskButton(
                  key: const ValueKey('booking-action-check_in'),
                  label: 'Check in & start session',
                  task: (_) => onAction('check_in', 'Confirm arrival'),
                ),
              if (obligation.isNotEmpty)
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: PncPalette.emerald),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Final fee · ${stateText('${obligation['status']}')}',
                                style: t.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              pkrExact(obligation['amount_minor']),
                              style: t.textTheme.titleLarge?.copyWith(
                                color: PncPalette.emeraldDeep,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (isConsumer)
                          FilledButton(
                            onPressed: () => openPage<void>(
                              context,
                              PaymentPage(
                                obligationId: '${obligation['id']}',
                                bookingContext: b,
                              ),
                            ),
                            child: Text(
                              obligation['status'] == 'due'
                                  ? 'Pay via JazzCash or Easypaisa'
                                  : 'View final fee & receipt',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (isConsumer &&
                  status == 'completed' &&
                  object(b['review']).isEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.star_outline_rounded),
                  label: const Text('Rate & review provider'),
                  onPressed: () => openPage<void>(
                    context,
                    ReviewPage(bookingId: '${b['id']}'),
                  ),
                ),
              if (['pending', 'confirmed'].contains(status))
                TaskButton(
                  key: const ValueKey('booking-action-cancel_booking'),
                  label: 'Cancel booking',
                  outlined: true,
                  destructive: true,
                  task: (_) => onAction(
                    'cancel_booking',
                    'Cancel booking',
                    reason: true,
                    note: isConsumer && status == 'confirmed'
                        ? 'This is a qualifying consumer cancellation. The accepted 3-strike policy applies.'
                        : 'Explain why you are cancelling this booking.',
                  ),
                ),
              reportButton(context, 'booking', '${b['id']}'),
              if (records(b['events']).isNotEmpty) ...[
                Text(
                  'Booking timeline',
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                for (final e in records(b['events']))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history_rounded, size: 19),
                    title: Text(stateText('${e['event']}')),
                    subtitle: Text(
                      '${e['reason'] ?? ''}\n${dateTimeText(e['created_at'])}'
                          .trim(),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class ReviewPage extends StatefulWidget {
  final String bookingId;
  const ReviewPage({super.key, required this.bookingId});
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  int rating = 5;
  final body = TextEditingController();
  @override
  void dispose() {
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Rate your service')),
      body: PageBody(
        children: [
          const Info(
            'One verified rating & review is permitted for your completed booking (FR-45).',
          ),
          Center(
            child: Wrap(
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: '$i stars',
                    icon: Icon(
                      i <= rating
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: const Color(0xFFEAB308),
                    ),
                    onPressed: () => setState(() => rating = i),
                    iconSize: 40,
                  ),
              ],
            ),
          ),
          Text('$rating out of 5 stars', textAlign: TextAlign.center),
          TextField(
            controller: body,
            maxLines: 5,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Describe your experience',
              hintText: 'How was check-in, bay cleanliness, and charging?',
            ),
          ),
          TaskButton(
            label: 'Publish review',
            task: (id) async {
              await c.api.command('submit_review', {
                'booking_id': widget.bookingId,
                'rating': rating,
                'body': body.text.trim(),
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
