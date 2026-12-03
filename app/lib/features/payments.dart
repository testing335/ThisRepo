import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'bookings.dart';

/// Reusable post-completion direct-payment confirmation card (#65, #66, #29).
/// Each participant independently confirms only their own side:
/// - Consumer: "Did you pay the provider directly?"
/// - Provider: "Did you receive payment?"
/// Marks "Payment confirmed by both" ONLY when both report yes.
class DirectPaymentConfirmationCard extends StatefulWidget {
  final String bookingId;
  final Json obligation;
  final bool isConsumer;
  final bool isProvider;
  final VoidCallback? onUpdated;

  const DirectPaymentConfirmationCard({
    super.key,
    required this.bookingId,
    required this.obligation,
    required this.isConsumer,
    required this.isProvider,
    this.onUpdated,
  });

  @override
  State<DirectPaymentConfirmationCard> createState() =>
      _DirectPaymentConfirmationCardState();
}

class _DirectPaymentConfirmationCardState
    extends State<DirectPaymentConfirmationCard> {
  late final TextEditingController _noteCtrl;

  @override
  void initState() {
    super.initState();
    final initialNote = widget.isConsumer
        ? '${widget.obligation['consumer_payment_note'] ?? ''}'
        : '${widget.obligation['provider_payment_note'] ?? ''}';
    _noteCtrl = TextEditingController(text: initialNote);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  PncTone _toneFor(String status) => switch (status) {
    'confirmed_by_both' => PncTone.green,
    'disagreement' || 'both_report_unpaid' => PncTone.red,
    _ => PncTone.amber,
  };

  String _sideLabel(dynamic answer, {required bool consumer}) {
    if (answer == true) return consumer ? 'Paid directly ✓' : 'Received payment ✓';
    if (answer == false) {
      return consumer ? 'Reported not paid' : 'Reported not received';
    }
    return 'No response yet';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final o = widget.obligation;
    final status = directPaymentStatusOf(o);
    final statusLabel = directPaymentStatusLabel(status);
    final consumerAns = o['consumer_confirmed'];
    final providerAns = o['provider_confirmed'];
    final myAnswer = widget.isConsumer ? consumerAns : providerAns;

    return Card(
      key: ValueKey('direct-payment-card-${widget.bookingId}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Direct payment confirmation',
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                PncBadgePill(statusLabel, tone: _toneFor(status)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Pay the provider directly using any method you choose (cash, wallet, or bank transfer outside the app). Both participants confirm independently.',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accent.groupedSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _FeeRow(
                    'Agreed booking amount',
                    pkrExact(o['amount_minor']),
                    valueColor: dark
                        ? PncPalette.emeraldBright
                        : PncPalette.emeraldDeep,
                  ),
                  const SizedBox(height: 6),
                  _FeeRow(
                    'Consumer report',
                    _sideLabel(consumerAns, consumer: true),
                  ),
                  if (o['consumer_confirmed_at'] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Recorded ${dateTimeText(o['consumer_confirmed_at'])}${o['consumer_payment_note'] != null ? ' · ${o['consumer_payment_note']}' : ''}',
                        style: t.textTheme.labelSmall,
                      ),
                    ),
                  const SizedBox(height: 6),
                  _FeeRow(
                    'Provider report',
                    _sideLabel(providerAns, consumer: false),
                  ),
                  if (o['provider_confirmed_at'] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Recorded ${dateTimeText(o['provider_confirmed_at'])}${o['provider_payment_note'] != null ? ' · ${o['provider_payment_note']}' : ''}',
                        style: t.textTheme.labelSmall,
                      ),
                    ),
                ],
              ),
            ),
            if (status == 'disagreement') ...[
              const SizedBox(height: 10),
              const Info(
                'Consumer and provider payment reports disagree. Double-check your response or report the issue for administrator review.',
                warning: true,
              ),
            ],
            if (widget.isConsumer || widget.isProvider) ...[
              const SizedBox(height: 12),
              Text(
                widget.isConsumer
                    ? 'Did you pay the provider directly?'
                    : 'Did you receive payment from the consumer?',
                style: t.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: ValueKey('direct-payment-note-${widget.bookingId}'),
                controller: _noteCtrl,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Optional note (e.g. Cash, bank transfer, wallet)',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TaskButton(
                      key: ValueKey('direct-payment-yes-${widget.bookingId}'),
                      label: widget.isConsumer
                          ? (myAnswer == true ? 'Paid ✓' : 'Yes, I paid')
                          : (myAnswer == true ? 'Received ✓' : 'Yes, received'),
                      outlined: myAnswer == true,
                      task: (requestId) async {
                        await c.api.command(
                          'confirm_direct_payment',
                          {
                            'booking_id': widget.bookingId,
                            if (o['id'] != null) 'obligation_id': o['id'],
                            'confirmed': true,
                            if (_noteCtrl.text.trim().isNotEmpty)
                              'note': _noteCtrl.text.trim(),
                          },
                          requestId: requestId,
                        );
                        c.changed();
                        widget.onUpdated?.call();
                        c.tell('Your payment confirmation has been recorded.');
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TaskButton(
                      key: ValueKey('direct-payment-no-${widget.bookingId}'),
                      label: widget.isConsumer
                          ? (myAnswer == false ? 'Marked unpaid' : 'Not paid')
                          : (myAnswer == false
                              ? 'Marked unpaid'
                              : 'Not received'),
                      outlined: true,
                      destructive: myAnswer != false,
                      task: (requestId) async {
                        await c.api.command(
                          'confirm_direct_payment',
                          {
                            'booking_id': widget.bookingId,
                            if (o['id'] != null) 'obligation_id': o['id'],
                            'confirmed': false,
                            if (_noteCtrl.text.trim().isNotEmpty)
                              'note': _noteCtrl.text.trim(),
                          },
                          requestId: requestId,
                        );
                        c.changed();
                        widget.onUpdated?.call();
                        c.tell('Your unpaid report has been recorded.');
                      },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () => saveJson(
                    'Park_N_Charge_Payment_Confirmation_${bookingCode(widget.bookingId)}.json',
                    {
                      'record_type': 'participant_direct_payment_confirmation',
                      'booking_id': widget.bookingId,
                      'agreed_amount_minor': o['amount_minor'],
                      'currency': o['currency'] ?? 'PKR',
                      'confirmation_status': status,
                      'confirmation_label': statusLabel,
                      'consumer_confirmed': consumerAns,
                      'consumer_confirmed_at': o['consumer_confirmed_at'],
                      'provider_confirmed': providerAns,
                      'provider_confirmed_at': o['provider_confirmed_at'],
                    },
                  ),
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Save confirmation record'),
                ),
                if (status == 'disagreement')
                  reportButton(context, 'booking', widget.bookingId),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payments & confirmations')),
    body: PagedRecords(
      action: 'obligations',
      emptyTitle: 'No completed booking payments yet',
      empty:
          'After a booking is completed, pay the provider directly and both of you confirm payment independently here.',
      emptyIcon: Icons.receipt_long_outlined,
      tile: (context, p) {
        final isFine = p['purpose'] == 'fine';
        final isGateway = !isFine && p['payment_mode'] == 'gateway';
        final status = isFine || isGateway ? '${p['status']}' : directPaymentStatusOf(p);
        final settled = isFine || isGateway
            ? status == 'paid' || status == 'waived'
            : status == 'confirmed_by_both';
        final flagged = isFine || isGateway
            ? status == 'reversed'
            : (status == 'disagreement' || status == 'both_report_unpaid');
        final titleText = isFine
            ? 'Cancellation fine · ${pkrExact(p['amount_minor'])}'
            : '${p['listing_title'] ?? label(p['purpose'])} · ${pkrExact(p['amount_minor'])}';
        final subtitlePrefix = isFine
            ? 'Cancellation fine · ${stateText(status)}'
            : isGateway
                ? 'Historical gateway payment · ${stateText(status)}'
                : directPaymentStatusLabel(status);
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: settled
                  ? PncPalette.emeraldSoftLight
                  : flagged
                      ? PncPalette.redSoft
                      : PncPalette.amberSoft,
              child: Icon(
                isFine
                    ? Icons.gavel_rounded
                    : settled
                        ? Icons.check_circle_rounded
                        : flagged
                            ? Icons.warning_amber_rounded
                            : Icons.receipt_long_rounded,
                color: settled
                    ? PncPalette.emeraldDeep
                    : flagged
                        ? PncPalette.redInk
                        : PncPalette.amberInk,
                size: 20,
              ),
            ),
            title: Text(
              titleText,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            subtitle: Text(
              '$subtitlePrefix · ${dateTimeText(p['created_at'])}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () =>
                openPage<void>(context, PaymentPage(obligationId: '${p['id']}')),
          ),
        );
      },
    ),
  );
}

/// Post-completion direct payment & participant confirmation screen (#65, #66, #21).
class PaymentPage extends StatefulWidget {
  final String obligationId;
  final Json? bookingContext;
  const PaymentPage({
    super.key,
    required this.obligationId,
    this.bookingContext,
  });
  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  int _quickStars = 5;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: QueryView(
          action: 'payment_context',
          data: {'id': widget.obligationId},
          builder: (context, value) {
            final p = object(value);
            final booking = widget.bookingContext ?? const <String, dynamic>{};
            final listing = object(object(booking['snapshot'])['listing']);
            final amountMinor = whole(p['amount_minor']);
            final providerLabel = shortDisplayName(
              '${booking['provider_name'] ?? p['provider_name'] ?? 'Provider'}',
            );
            final isFine = p['purpose'] == 'fine';
            final isGateway = !isFine && p['payment_mode'] == 'gateway';
            final isDirectService = !isFine && !isGateway;
            final status = isDirectService
                ? directPaymentStatusOf(p)
                : '${p['status'] ?? 'due'}';
            final confirmedBoth = isDirectService && status == 'confirmed_by_both';
            final isConsumer =
                '${p['consumer_id']}' == c.userId ||
                '${booking['consumer_id']}' == c.userId;
            final isProvider =
                '${p['provider_id']}' == c.userId ||
                '${booking['provider_id']}' == c.userId;
            final bookingId = '${p['booking_id'] ?? booking['id'] ?? ''}';
            final headerBadgeLabel = isDirectService
                ? (confirmedBoth ? 'Confirmed ✓' : 'Completed ✓')
                : stateText(status);
            final headerBadgeTone = isDirectService
                ? (confirmedBoth ? PncTone.green : PncTone.amber)
                : (status == 'paid' || status == 'waived'
                    ? PncTone.green
                    : status == 'reversed'
                        ? PncTone.red
                        : PncTone.amber);

            return Column(
              children: [
                // Header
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
                              isFine
                                  ? 'Cancellation fine'
                                  : isGateway
                                      ? 'Historical payment record'
                                      : 'Final fee & payment',
                              style: t.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              bookingId.isNotEmpty
                                  ? 'Booking ${bookingCode(bookingId)}'
                                  : 'Record ${identifier(p['id'])}',
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      PncBadgePill(
                        headerBadgeLabel,
                        tone: headerBadgeTone,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                    children: [
                      // Dark Hub Summary Header Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A1410),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: PncPalette.darkHairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    isFine
                                        ? 'Cancellation restriction fine'
                                        : '${listing['title'] ?? p['listing_title'] ?? label(p['purpose'])}',
                                    style: t.textTheme.titleMedium?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                PncBadgePill(
                                  isFine
                                      ? 'Fine'
                                      : isGateway
                                          ? 'Gateway record'
                                          : 'Direct payment',
                                  tone: isFine ? PncTone.amber : PncTone.green,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isFine
                                  ? 'Park N\' Charge · Cancellation restriction record'
                                  : isGateway
                                      ? 'Park N\' Charge · Historical gateway payment (read-only)'
                                      : booking.isNotEmpty
                                          ? '${label(listing['service_type'])} · $providerLabel'
                                          : 'Park N\' Charge · Direct participant payment',
                              style: t.textTheme.bodySmall?.copyWith(
                                color: PncPalette.darkMuted,
                              ),
                            ),
                            if (booking['starts_at'] != null) ...[
                              const SizedBox(height: 12),
                              Divider(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.1),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Text(
                                    bookingDate(booking['starts_at']),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${bookingClock(booking['starts_at'])} – ${bookingClock(booking['ends_at'])} PKT',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Accepted booking price or fine card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                isFine
                                    ? 'CANCELLATION FINE AMOUNT (PKR)'
                                    : 'AGREED SERVICE AMOUNT (PKR)',
                                style: t.textTheme.labelSmall?.copyWith(
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _FeeRow(
                                isFine
                                    ? 'Restriction fine (${stateText(status)})'
                                    : '${label(listing['service_type'] ?? p['purpose'])} booking',
                                pkrExact(amountMinor),
                              ),
                              const SizedBox(height: 12),
                              Divider(height: 1, color: accent.hairline),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isFine ? 'Fine amount' : 'Total agreed',
                                          style: t.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          isFine
                                              ? 'Review or appeal from Cancellation meter'
                                              : 'Locked from accepted booking quote',
                                          style: t.textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    pkrExact(amountMinor),
                                    style: t.textTheme.headlineSmall?.copyWith(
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
                      if (isDirectService && bookingId.isNotEmpty)
                        DirectPaymentConfirmationCard(
                          bookingId: bookingId,
                          obligation: p,
                          isConsumer: isConsumer,
                          isProvider: isProvider,
                        )
                      else if (isFine)
                        Info(
                          'Cancellation fine status: ${stateText(status)}. Open Profile → Cancellation meter to review your active restriction or submit an administrator appeal.',
                          warning: status == 'due',
                        )
                      else if (isGateway)
                        Info(
                          'Historical gateway payment (${stateText(status)}). Historical gateway records are preserved as read-only and are not modified by direct-payment confirmations.',
                        ),
                      if (isDirectService && bookingId.isNotEmpty && isConsumer) ...[
                        const SizedBox(height: 12),
                        Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => openPage<void>(
                              context,
                              ReviewPage(
                                bookingId: bookingId,
                                initialRating: _quickStars,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Rate $providerLabel',
                                      style: t.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: List.generate(
                                      5,
                                      (i) => GestureDetector(
                                        onTap: () {
                                          setState(() => _quickStars = i + 1);
                                          openPage<void>(
                                            context,
                                            ReviewPage(
                                              bookingId: bookingId,
                                              initialRating: i + 1,
                                            ),
                                          );
                                        },
                                        child: Icon(
                                          i < _quickStars
                                              ? Icons.star_rounded
                                              : Icons.star_outline_rounded,
                                          size: 22,
                                          color: const Color(0xFFEAB308),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        'This record reflects independent participant payment confirmations (FR-43).',
                        textAlign: TextAlign.center,
                        style: t.textTheme.labelSmall,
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

class _FeeRow extends StatelessWidget {
  final String left, right;
  final Color? valueColor;
  const _FeeRow(this.left, this.right, {this.valueColor});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(left, style: t.textTheme.bodyMedium)),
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

class RestrictionsPage extends StatelessWidget {
  const RestrictionsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Account status & restrictions')),
    body: QueryView(
      action: 'restrictions',
      builder: (context, value) {
        final c = AppScope.of(context);
        final strikes = whole(c.profile['consecutive_strikes']);
        final t = Theme.of(context);
        return PageBody(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Account standing',
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        PncBadgePill(
                          c.restricted ? 'Restricted' : 'Active',
                          tone: c.restricted ? PncTone.red : PncTone.green,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Consecutive cancellation count: $strikes / 3. Administrators may suspend or reinstate accounts with a recorded reason.',
                      style: t.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            if (records(value).isEmpty)
              const EmptyState(
                title: 'Account in good standing',
                message:
                    'You have no active restrictions or suspensions. Any administrative action will appear here.',
                icon: Icons.verified_user_outlined,
              ),
            for (final r in records(value))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PncBadgePill(
                        r['active'] == true ? 'Active restriction' : 'Cleared',
                        tone: r['active'] == true ? PncTone.red : PncTone.green,
                      ),
                      const SizedBox(height: 10),
                      Facts({
                        'Reason': label(r['reason']),
                        'Explanation': r['explanation'],
                        'Issued': dateTimeText(r['created_at']),
                        'Cleared': r['cleared_at'] == null
                            ? '—'
                            : dateTimeText(r['cleared_at']),
                      }),
                      for (final a in records(r['appeals'])) ...[
                        const SizedBox(height: 10),
                        PncBadgePill(
                          stateText('${a['status']}'),
                          tone: PncTone.amber,
                        ),
                        const SizedBox(height: 6),
                        Text('${a['explanation']}'),
                        if (a['decision_reason'] != null)
                          Text('Decision: ${a['decision_reason']}'),
                        EvidencePanel(
                          type: 'appeal',
                          id: '${a['id']}',
                          files: records(a['files']),
                          categories: const ['supporting'],
                          editable: a['status'] == 'pending',
                        ),
                      ],
                      if (r['active'] == true &&
                          r['reason'] == 'cancellation' &&
                          !records(r['appeals'])
                              .any((a) => a['status'] == 'pending')) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: () => openPage<void>(
                            context,
                            CommandForm(
                              title: 'Appeal restriction',
                              action: 'submit_appeal',
                              extra: {'restriction_id': r['id']},
                              fields: const [
                                FieldSpec(
                                  'explanation',
                                  'Explain your circumstances',
                                  lines: 5,
                                ),
                              ],
                              button: 'Submit appeal',
                              introduction:
                                  'Administrators review your appeal and optional supporting evidence (FR-34).',
                            ),
                          ),
                          child: const Text('Submit an appeal'),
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

class PaymentNoticePage extends StatelessWidget {
  final String id;
  const PaymentNoticePage({super.key, required this.id});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payment notification')),
    body: QueryView(
      action: 'payment_attempt',
      data: {'id': id},
      builder: (context, value) {
        final a = object(value);
        return PageBody(
          children: [
            PncBadgePill(stateText('${a['status']}')),
            Facts({
              'Reference': a['reference'],
              'Amount': pkrExact(a['amount_minor']),
              'Environment': a['environment'],
            }),
            FilledButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      PaymentPage(obligationId: '${a['obligation_id']}'),
                ),
              ),
              child: const Text('Open final fee record'),
            ),
          ],
        );
      },
    ),
  );
}
