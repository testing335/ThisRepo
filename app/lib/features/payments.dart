import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../shared/widgets.dart';
import '../shared/forms.dart';
import 'wallet_payment.dart';

class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payments and receipts')),
    body: PagedRecords(
      action: 'obligations',
      emptyTitle: 'No payments yet',
      empty: 'Service payments become due after completion. Verified receipts will appear here.',
      emptyIcon: Icons.receipt_long_outlined,
      tile: (context, p) => Card(
        child: ListTile(
          title: Text('${label(p['purpose'])} · ${money(p['amount_minor'])}'),
          subtitle: Text(
            '${stateText('${p['status']}')} · ${dateTimeText(p['created_at'])}',
          ),
          onTap: () =>
              openPage<void>(context, PaymentPage(obligationId: '${p['id']}')),
        ),
      ),
    ),
  );
}

class PaymentPage extends StatefulWidget {
  final String obligationId;
  const PaymentPage({super.key, required this.obligationId});
  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Payment status')),
      body: QueryView(
        action: 'payment_context',
        data: {'id': widget.obligationId},
        builder: (context, value) {
          final p = object(value), attempts = records(p['attempts']);
          final open = attempts
              .where(
                (a) =>
                    ['initiated', 'pending', 'unknown'].contains(a['status']),
              )
              .toList();
          final excess = attempts.any(
            (a) => a['duplicate_charge'] == true && a['status'] == 'paid',
          );
          return PageBody(
            children: [
              PageHeading(
                money(p['amount_minor']),
                subtitle: '${label(p['purpose'])} · PKR',
              ),
              StatusPill(p['status']),
              Facts({
                'Payment purpose': label(p['purpose']),
                'Amount': money(p['amount_minor']),
                'Currency': 'PKR',
                'Obligation': identifier(p['id']),
                'Verified on': p['paid_at'] == null
                    ? '—'
                    : dateTimeText(p['paid_at']),
              }),
              Info(
                c.environment == 'live'
                    ? 'Live payment environment. Confirm the wallet prompt only for the amount shown.'
                    : 'Sandbox environment: test transactions do not transfer real funds.',
                warning: c.environment != 'live',
              ),
              if (p['status'] == 'due' && open.isEmpty && !excess)
                WalletPaymentForm(
                  obligationId: widget.obligationId,
                  amountMinor: p['amount_minor'],
                ),
              if (excess)
                const Info(
                  'An excess bank charge is under investigation. It must be resolved before any further payment.',
                  warning: true,
                ),
              if (open.isNotEmpty)
                const Info(
                  'A payment is awaiting verification. Check the existing attempt before starting another charge.',
                  warning: true,
                ),
              for (final a in attempts)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('${label(a['provider'])} · ${a['reference']}'),
                        StatusPill(a['status']),
                        if (a['duplicate_charge'] == true)
                          const Info(
                            'Excess charge: this payment does not create a second provider earning. Its refund is tracked separately.',
                            warning: true,
                          ),
                        Facts({
                          'Amount': money(a['amount_minor']),
                          'Environment': a['environment'],
                          'Submitted': dateTimeText(a['created_at']),
                          'Bank reference': a['gateway_transaction_id'],
                          'Refund': stateText('${a['refund_state'] ?? 'none'}'),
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
                              final result = await c.api.edge('payments', {
                                'action': 'status',
                                'attempt_id': a['id'],
                              });
                              c.changed();
                              c.tell(stateText('${result['status']}'));
                            },
                          ),
                        if (['paid', 'reversed'].contains(a['status']))
                          TaskButton(
                            label: a['status'] == 'paid'
                                ? 'Save verified receipt'
                                : 'Save updated payment record',
                            task: (_) async {
                              await saveJson(
                                'Park_N_Charge_Receipt_${identifier(a['id'])}.json',
                                {
                                  'obligation': p['id'],
                                  'booking_id': p['booking_id'],
                                  'restriction_id': p['restriction_id'],
                                  'purpose': p['purpose'],
                                  'provider': a['provider'],
                                  'reference': a['reference'],
                                  'bank_transaction':
                                      a['gateway_transaction_id'],
                                  'amount_minor': a['amount_minor'],
                                  'currency': 'PKR',
                                  'environment': a['environment'],
                                  'status': a['status'],
                                  'duplicate_charge':
                                      a['duplicate_charge'] == true,
                                  'verified_at': a['verified_at'],
                                  'reversed_at': a['reversed_at'],
                                },
                              );
                            },
                          ),
                        reportButton(context, 'payment', '${a['id']}'),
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

class RestrictionsPage extends StatelessWidget {
  const RestrictionsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Restrictions and appeals')),
    body: QueryView(
      action: 'restrictions',
      builder: (context, value) {
        final c = AppScope.of(context);
        return PageBody(
          children: [
            Info(
              'Qualifying consecutive cancellations: ${c.profile['consecutive_strikes'] ?? 0} of 3.',
            ),
            if (records(value).isEmpty)
              const EmptyState(
                title: 'Your account is in good standing',
                message: 'You have no restrictions. Your cancellation and appeal history will appear here if needed.',
                icon: Icons.verified_user_outlined,
              ),
            for (final r in records(value))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      StatusPill(r['active'] == true ? 'active' : 'cleared'),
                      Facts({
                        'Reason': label(r['reason']),
                        'Explanation': r['explanation'],
                        'Issued': dateTimeText(r['created_at']),
                        'Cleared': r['cleared_at'] == null
                            ? '—'
                            : dateTimeText(r['cleared_at']),
                      }),
                      if (object(r['fine']).isNotEmpty)
                        OutlinedButton(
                          onPressed: () => openPage<void>(
                            context,
                            PaymentPage(
                              obligationId: '${object(r['fine'])['id']}',
                            ),
                          ),
                          child: Text(
                            'Fine · ${money(object(r['fine'])['amount_minor'])} · ${label(object(r['fine'])['status'])}',
                          ),
                        ),
                      for (final a in records(r['appeals'])) ...[
                        StatusPill(a['status']),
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
                              .any((a) => a['status'] == 'pending'))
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
                              introduction: 'Submitting an appeal does not immediately lift the restriction. Administrators review your explanation and optional supporting evidence.',
                            ),
                          ),
                          child: const Text('Submit an appeal'),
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
            StatusPill(a['status']),
            Facts({
              'Reference': a['reference'],
              'Amount': money(a['amount_minor']),
              'Environment': a['environment'],
            }),
            FilledButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      PaymentPage(obligationId: '${a['obligation_id']}'),
                ),
              ),
              child: const Text('Open payment record'),
            ),
          ],
        );
      },
    ),
  );
}
