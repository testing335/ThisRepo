import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/session.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeading(
                widget.provider
                    ? 'Your reservations'
                    : l10n.menuBookingHistory,
                subtitle: widget.provider
                    ? 'Review requests and manage upcoming services.'
                    : 'Track requests, confirmed visits, completed services, and issue reports.',
              ),
              const SizedBox(height: 18),
              DropdownButtonFormField<String>(
                initialValue: status,
                isExpanded: true,
                itemHeight: null,
                decoration: const InputDecoration(
                  labelText: 'Booking status',
                  prefixIcon: Icon(Icons.filter_list_rounded),
                ),
                items: [
                  'all',
                  ...activeBookingStates,
                  'completed',
                  'cancelled',
                  'declined',
                  'expired',
                ]
                    .map(
                      (x) => DropdownMenuItem(
                        value: x,
                        child: Text(
                          x == 'all' ? 'All bookings' : l10n.bookingState(x),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => status = v!),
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
                : 'No bookings in this status',
            emptyIcon: Icons.calendar_month_outlined,
            empty: widget.provider
                ? 'Your booking requests will appear here when a consumer chooses one of your published spaces.'
                : status == 'all'
                    ? 'Choose a service and route to reserve your first space.'
                    : 'Try a different status to view your other bookings.',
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
  @override
  Widget build(BuildContext context) {
    final b = booking,
        l = object(object(b['snapshot'])['listing']),
        t = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPage<void>(context, BookingPage(id: '${b['id']}')),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(b['status']),
              const SizedBox(height: 12),
              Text(
                '${l['title'] ?? 'Reservation'}',
                style: t.textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                '${l['address'] ?? ''}',
                style: t.textTheme.bodyMedium?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(dateTimeText(b['starts_at']))),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    money(b['amount_minor']),
                    style: t.textTheme.titleMedium,
                  ),
                  Text(
                    'Booking ${identifier(b['id'])}',
                    style: t.textTheme.bodySmall,
                  ),
                ],
              ),
              if (provider && b['consumer_name'] != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Guest · ${b['consumer_name']}',
                  style: t.textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class BookingPage extends StatefulWidget {
  final String id;
  const BookingPage({super.key, required this.id});

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  String? _lastObservedStatus;
  bool _transitioningToChat = false;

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
            : '${booking['consumer_name'] ?? 'Guest'}',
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
          // If chat fails to open automatically, the user can tap Open booking chat.
        } finally {
          _transitioningToChat = false;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = PncStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Booking details')),
      body: QueryView(
        action: 'booking',
        data: {'id': widget.id},
        builder: (context, value) {
          final b = object(value),
              snapshot = object(b['snapshot']),
              listing = object(snapshot['listing']),
              policy = object(snapshot['policy']),
              obligation = object(b['obligation']);
          final c = AppScope.of(context);
          final consumer = b['consumer_id'] == c.userId;
          final provider = b['provider_id'] == c.userId;
          final status = '${b['status']}';
          final chatOpen = b['chat_open'] == true || bookingAllowsChat(status);
          final closedBooking = [
            'completed',
            'cancelled',
            'declined',
            'expired',
          ].contains(status);

          _maybeTransitionToConfirmedChat(context, b);

          Widget action(String title, String command, {bool reason = false}) =>
              TaskButton(
                key: ValueKey('booking-action-$command'),
                label: title,
                task: (requestId) async {
                  String? note;
                  if (reason) {
                    note = await reasonDialog(
                      context,
                      title,
                      explanation:
                          command == 'cancel_booking' &&
                                  consumer &&
                                  status == 'confirmed'
                              ? 'This is a qualifying consumer cancellation. The accepted cancellation policy applies.'
                              : 'Explain the reason for the booking history.',
                    );
                    if (note == null || !mounted) return;
                  }
                  await c.api.command(command, {
                    'id': widget.id,
                    if (note != null) 'reason': note,
                  }, requestId: requestId);
                  await c.refresh();
                },
              );

          return Column(
            children: [
              Expanded(
                child: PageBody(
                  padding: const EdgeInsets.all(24),
                  children: [
                    StatusPill(status),
                    if (['pending', 'confirmed'].contains(status))
                      BookingStatusHeader(booking: b),
                    ListingSummaryCard(listing: listing),
                    DetailRows({
                      'Booking ID': identifier(b['id']),
                      'Date': bookingDate(b['starts_at']),
                      'Time':
                          '${bookingClock(b['starts_at'])}–${bookingClock(b['ends_at'])}',
                      'Vehicle': object(snapshot['vehicle'])['label'],
                      'Agreed service price': money(b['amount_minor']),
                    }),
                    Card(
                      child: ExpansionTile(
                        title: const Text('Booking terms and access'),
                        childrenPadding: const EdgeInsets.all(16),
                        children: [
                          Facts({
                            'Provider': b['provider_name'],
                            'Consumer': b['consumer_name'],
                            'Service': label(listing['service_type']),
                            'Address': listing['address'],
                            'Start': dateTimeText(b['starts_at']),
                            'End': dateTimeText(b['ends_at']),
                            'Vehicle': object(snapshot['vehicle'])['label'],
                            'Agreed service price': money(b['amount_minor']),
                            'Request expiry': status == 'pending'
                                ? dateTimeText(b['expires_at'])
                                : null,
                            'Access': snapshot['access_instructions'],
                            'Policy version': policy['revision'],
                          }),
                        ],
                      ),
                    ),
                    if (status == 'pending')
                      Info(
                        b['hold_enabled'] == true
                            ? 'Capacity is held until the request expires. The provider must approve your request before temporary chat opens.'
                            : 'This request does not hold capacity. Availability will be checked again on approval.',
                      ),
                    if (closedBooking)
                      Info(l10n.chatClosedBody),
                    if (chatOpen)
                      TaskButton(
                        key: const ValueKey('open-booking-chat-button'),
                        label: l10n.openBookingChat,
                        task: (_) => _openBookingChat(context, b),
                      ),
                    if (consumer && bookingAllowsChat(status))
                      OutlinedButton.icon(
                        onPressed: () => openPage<void>(
                          context,
                          DirectionsPage(bookingId: widget.id),
                        ),
                        icon: const Icon(Icons.directions_rounded),
                        label: const Text('Directions inside the app'),
                      ),
                    if (provider && status == 'pending') ...[
                      action('Approve booking', 'approve_booking'),
                      action(
                        'Decline request',
                        'decline_booking',
                        reason: true,
                      ),
                    ],
                    if (['pending', 'confirmed'].contains(status))
                      action(
                        'Cancel booking',
                        'cancel_booking',
                        reason: true,
                      ),
                    if (consumer && status == 'confirmed')
                      action('Confirm arrival', 'check_in'),
                    if (provider && status == 'checked_in')
                      action('Start service', 'start_service'),
                    if (provider && status == 'in_progress')
                      action('Mark service finished', 'end_service'),
                    if (consumer && status == 'completion_pending') ...[
                      const Info(
                        'Confirm only when the booked service has finished. A payment obligation is created after confirmation.',
                      ),
                      action(
                        'Confirm service completed',
                        'confirm_completion',
                      ),
                      action(
                        'Dispute completion',
                        'dispute_completion',
                        reason: true,
                      ),
                    ],
                    if (obligation.isNotEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Service payment · ${stateText('${obligation['status']}')}',
                              ),
                              Text(money(obligation['amount_minor'])),
                              if (consumer)
                                OutlinedButton(
                                  onPressed: () => openPage<void>(
                                    context,
                                    PaymentPage(
                                      obligationId: '${obligation['id']}',
                                    ),
                                  ),
                                  child: Text(
                                    obligation['status'] == 'due'
                                        ? 'Pay with JazzCash or Easypaisa'
                                        : 'View payment history',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (consumer &&
                        status == 'completed' &&
                        object(b['review']).isEmpty)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.star_outline_rounded),
                        label: const Text('Review this completed service'),
                        onPressed: () => openPage<void>(
                          context,
                          ReviewPage(bookingId: widget.id),
                        ),
                      ),
                    if (object(b['review']).isNotEmpty)
                      Facts({
                        'Your review': '★ ${object(b['review'])['rating']}',
                        'Review text': object(b['review'])['body'],
                      }),
                    reportButton(context, 'booking', widget.id),
                    Text(
                      'Booking timeline',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    for (final e in records(b['events']))
                      ListTile(
                        leading: const Icon(Icons.history_rounded),
                        title: Text(stateText('${e['event']}')),
                        subtitle: Text(
                          '${e['reason'] ?? ''}\n${dateTimeText(e['created_at'])}',
                        ),
                      ),
                    if (b['strike_applied'] == true)
                      const Info(
                        'This cancellation counted toward your consecutive cancellation restriction.',
                        warning: true,
                      ),
                  ],
                ),
              ),
              if (consumer && status == 'confirmed')
                ConsumerFooter(
                  child: TaskButton(
                    label: l10n.openBookingChat,
                    task: (_) => _openBookingChat(context, b),
                  ),
                )
              else if (consumer && status == 'pending')
                ConsumerFooter(
                  child: OutlinedButton(
                    onPressed: () => openPage<void>(
                      context,
                      Scaffold(
                        appBar: AppBar(title: Text(l10n.menuBookingHistory)),
                        body: const BookingsPage(),
                      ),
                    ),
                    child: Text(l10n.menuBookingHistory),
                  ),
                ),
            ],
          );
        },
      ),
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
          const Info('One review is permitted for your own completed booking.'),
          Wrap(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i stars',
                  icon: Icon(i <= rating ? Icons.star : Icons.star_outline),
                  onPressed: () => setState(() => rating = i),
                  iconSize: 40,
                ),
            ],
          ),
          Text('$rating out of 5'),
          TextField(
            controller: body,
            maxLines: 5,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Describe your experience',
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
