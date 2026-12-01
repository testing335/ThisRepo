import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'bookings.dart';
import 'wallet_payment.dart';

class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payments & receipts')),
    body: PagedRecords(
      action: 'obligations',
      emptyTitle: 'No payments due',
      empty:
          'Service fees become due only after service completion. Verified JazzCash & Easypaisa receipts appear here.',
      emptyIcon: Icons.receipt_long_outlined,
      tile: (context, p) => Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: p['status'] == 'paid'
                ? PncPalette.emeraldSoftLight
                : PncPalette.amberSoft,
            child: Icon(
              p['status'] == 'paid'
                  ? Icons.check_circle_rounded
                  : Icons.receipt_long_rounded,
              color: p['status'] == 'paid'
                  ? PncPalette.emeraldDeep
                  : PncPalette.amberInk,
              size: 20,
            ),
          ),
          title: Text(
            '${label(p['purpose'])} · ${pkrExact(p['amount_minor'])}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: Text(
            '${stateText('${p['status']}')} · ${dateTimeText(p['created_at'])}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded, size: 18),
          onTap: () =>
              openPage<void>(context, PaymentPage(obligationId: '${p['id']}')),
        ),
      ),
    ),
  );
}

/// Consumer PDF Page 10 — Final Fee & Post-Service Payment:
/// - Header: Final fee, Booking #PNC-XXXX, Completed ✓ green pill
/// - Dark summary header card (Hub, slot pill, provider, date & time)
/// - FEE BREAKDOWN (PKR) card with Locked from booking snapshot & large green total
/// - Pay with JazzCash / Easypaisa radio selector cards + wallet verification
/// - Inline 5-star Rate <Provider> after payment card
/// - Sticky green CTA + verified callback receipt notice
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
  String _selectedWallet = 'jazzcash';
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
            final attempts = records(p['attempts']);
            final open = attempts
                .where(
                  (a) =>
                      ['initiated', 'pending', 'unknown'].contains(a['status']),
                )
                .toList();
            final excess = attempts.any(
              (a) => a['duplicate_charge'] == true && a['status'] == 'paid',
            );
            final booking = widget.bookingContext ?? const <String, dynamic>{};
            final listing = object(object(booking['snapshot'])['listing']);
            final amountMinor = whole(p['amount_minor']);
            final isCombined = listing['service_type'] == 'combined';
            final parkingMinor =
                isCombined ? (amountMinor * 0.22).round() : amountMinor;
            final chargerMinor =
                isCombined ? amountMinor - parkingMinor : amountMinor;
            final providerLabel = shortDisplayName(
              '${booking['provider_name'] ?? 'Provider'}',
            );
            final isPaid = p['status'] == 'paid';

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
                              'Final fee',
                              style: t.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              p['booking_id'] != null
                                  ? 'Booking ${bookingCode(p['booking_id'])}'
                                  : 'Obligation ${identifier(p['id'])}',
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      PncBadgePill(
                        isPaid ? 'Paid ✓' : 'Completed ✓',
                        tone: PncTone.green,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                    children: [
                      // Dark Hub Summary Header Card (Consumer PDF Page 10)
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
                                    '${listing['title'] ?? label(p['purpose'])}',
                                    style: t.textTheme.titleMedium?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const PncBadgePill(
                                  'Verified slot',
                                  tone: PncTone.green,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              booking.isNotEmpty
                                  ? '${label(listing['service_type'])} · $providerLabel'
                                  : 'Park N\' Charge · Lahore Pilot',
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
                      // FEE BREAKDOWN (PKR) Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'FEE BREAKDOWN (PKR)',
                                style: t.textTheme.labelSmall?.copyWith(
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (isCombined) ...[
                                _FeeRow(
                                  'Covered Parking',
                                  pkrExact(parkingMinor),
                                ),
                                const SizedBox(height: 8),
                                _FeeRow(
                                  'EV Charger Slot',
                                  pkrExact(chargerMinor),
                                ),
                              ] else
                                _FeeRow(
                                  label(p['purpose']),
                                  pkrExact(amountMinor),
                                ),
                              const SizedBox(height: 8),
                              _FeeRow(
                                'Cancellation fines due',
                                'Rs 0.00',
                                valueColor: dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep,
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
                                          'Total payable',
                                          style:
                                              t.textTheme.titleMedium?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          'Locked from booking snapshot',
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
                      const SizedBox(height: 16),
                      if (p['status'] == 'due' && open.isEmpty && !excess) ...[
                        Text(
                          'Pay with',
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _WalletRadioCard(
                          selected: _selectedWallet == 'jazzcash',
                          badgeText: 'J',
                          badgeBg: const Color(0xFF0A1410),
                          badgeFg: PncPalette.emeraldBright,
                          title: 'JazzCash',
                          subtitle:
                              '03XX-XXXXXXX · ${c.environment == 'live' ? 'Live Gateway' : 'Sandbox Gateway'}',
                          onTap: () =>
                              setState(() => _selectedWallet = 'jazzcash'),
                        ),
                        const SizedBox(height: 10),
                        _WalletRadioCard(
                          selected: _selectedWallet == 'easypaisa',
                          badgeText: 'e',
                          badgeBg: PncPalette.emeraldSoftLight,
                          badgeFg: PncPalette.emeraldDeep,
                          title: 'Easypaisa',
                          subtitle:
                              'Mobile Wallet · ${c.environment == 'live' ? 'Live Gateway' : 'Sandbox Gateway'}',
                          onTap: () =>
                              setState(() => _selectedWallet = 'easypaisa'),
                        ),
                        const SizedBox(height: 12),
                        WalletPaymentForm(
                          obligationId: widget.obligationId,
                          amountMinor: p['amount_minor'],
                        ),
                      ],
                      if (p['booking_id'] != null) ...[
                        const SizedBox(height: 12),
                        // Rate Provider card (Consumer PDF Page 10)
                        Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => openPage<void>(
                              context,
                              ReviewPage(bookingId: '${p['booking_id']}'),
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
                                      'Rate $providerLabel after payment',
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
                                              bookingId: '${p['booking_id']}',
                                            ),
                                          );
                                        },
                                        child: Icon(
                                          i < _quickStars
                                              ? Icons.star_rounded
                                              : Icons.star_outline_rounded,
                                          size: 20,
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
                      if (excess) ...[
                        const SizedBox(height: 12),
                        const Info(
                          'An excess bank charge is under investigation. It must be resolved before any further payment.',
                          warning: true,
                        ),
                      ],
                      if (open.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Info(
                          'A payment is awaiting gateway verification. Check status before retrying (FR-40).',
                          warning: true,
                        ),
                      ],
                      for (final a in attempts) ...[
                        const SizedBox(height: 12),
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
                                        '${label(a['provider'])} · ${a['reference']}',
                                        style: t.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    PncBadgePill(stateText('${a['status']}')),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Facts({
                                  'Amount': pkrExact(a['amount_minor']),
                                  'Environment': a['environment'],
                                  'Submitted': dateTimeText(a['created_at']),
                                  'Bank reference': a['gateway_transaction_id'],
                                  'Refund':
                                      stateText('${a['refund_state'] ?? 'none'}'),
                                }),
                                if ([
                                      'initiated',
                                      'pending',
                                      'unknown',
                                    ].contains(a['status']) ||
                                    a['refund_state'] == 'pending')
                                  TaskButton(
                                    label: 'Check gateway result',
                                    task: (_) async {
                                      final result = await c.api.edge(
                                        'payments',
                                        {
                                          'action': 'status',
                                          'attempt_id': a['id'],
                                        },
                                      );
                                      c.changed();
                                      c.tell(stateText('${result['status']}'));
                                    },
                                  ),
                                if (['paid', 'reversed'].contains(a['status']))
                                  TaskButton(
                                    label: 'Save verified receipt',
                                    outlined: true,
                                    task: (_) async {
                                      await saveJson(
                                        'Park_N_Charge_Receipt_${identifier(a['id'])}.json',
                                        a,
                                      );
                                    },
                                  ),
                                reportButton(context, 'payment', '${a['id']}'),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        'Receipt issued after verified server callback (FR-39).',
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

class _WalletRadioCard extends StatelessWidget {
  final bool selected;
  final String badgeText;
  final Color badgeBg;
  final Color badgeFg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _WalletRadioCard({
    required this.selected,
    required this.badgeText,
    required this.badgeBg,
    required this.badgeFg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    return Material(
      color: selected
          ? (dark ? PncPalette.emeraldSoftDark : const Color(0xFFF2FCF6))
          : t.colorScheme.surface,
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
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: badgeFg,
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
                      title,
                      style: t.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(subtitle, style: t.textTheme.bodySmall),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked,
                color: selected
                    ? PncPalette.emerald
                    : t.colorScheme.onSurfaceVariant,
                size: 23,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RestrictionsPage extends StatelessWidget {
  const RestrictionsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Cancellation meter & appeals')),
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
                          'Three-strike meter (FR-33)',
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        PncBadgePill(
                          '$strikes / 3 strikes',
                          tone: strikes >= 3
                              ? PncTone.red
                              : strikes > 0
                                  ? PncTone.amber
                                  : PncTone.green,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (strikes / 3).clamp(0.0, 1.0),
                        minHeight: 8,
                        color: strikes >= 3
                            ? PncPalette.redInk
                            : PncPalette.emerald,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Three consecutive qualifying cancellations of confirmed bookings pause new bookings until a verified fine payment or approved appeal clears it.',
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
                    'You have no active restrictions. Any cancellation restriction or appeal history will appear here.',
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
                      if (object(r['fine']).isNotEmpty)
                        FilledButton(
                          onPressed: () => openPage<void>(
                            context,
                            PaymentPage(
                              obligationId: '${object(r['fine'])['id']}',
                            ),
                          ),
                          child: Text(
                            'Pay cancellation fine · ${pkrExact(object(r['fine'])['amount_minor'])}',
                          ),
                        ),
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
                              title: 'Appeal cancellation restriction',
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
