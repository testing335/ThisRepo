import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../shared/widgets.dart';
import '../shared/forms.dart';

class AdminGate extends StatefulWidget {
  final Widget child;
  const AdminGate({super.key, required this.child});
  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  final code = TextEditingController();
  String? factor, secret;
  List<Json> factors = [];
  bool loaded = false;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final auth = c.api.client.auth;
    final assurance = auth.mfa.getAuthenticatorAssuranceLevel();
    if ('${assurance.currentLevel}'.split('.').last == 'aal2')
      return widget.child;
    return PageBody(
      children: [
        Text(
          'Administrator verification',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const Info(
          'An authorised administrator role and a verified authenticator session are required for every administrative operation.',
        ),
        if (!loaded)
          TaskButton(
            label: 'Load my authenticators',
            task: (_) async {
              final result = await auth.mfa.listFactors();
              if (mounted)
                setState(() {
                  factors = result.totp
                      .map(
                        (f) => {
                          'id': f.id,
                          'name': f.friendlyName ?? 'Authenticator',
                        },
                      )
                      .toList();
                  factor = factors.isEmpty ? null : '${factors.first['id']}';
                  loaded = true;
                });
            },
          ),
        if (loaded && factors.isEmpty && secret == null)
          TaskButton(
            label: 'Set up an authenticator',
            task: (_) async {
              final result = await auth.mfa.enroll(
                factorType: FactorType.totp,
                friendlyName: 'Park N Charge administrator',
              );
              final totp = result.totp;
              if (totp == null)
                throw const FormatException(
                  'Authenticator enrolment did not return a TOTP secret. Try again.',
                );
              if (mounted)
                setState(() {
                  factor = result.id;
                  secret = totp.secret;
                });
            },
          ),
        if (factors.isNotEmpty)
          DropdownButtonFormField<String>(
            initialValue: factor,
            decoration: const InputDecoration(labelText: 'Authenticator'),
            items: factors
                .map(
                  (f) => DropdownMenuItem(
                    value: '${f['id']}',
                    child: Text('${f['name']}'),
                  ),
                )
                .toList(),
            onChanged: (v) => factor = v,
          ),
        if (secret != null) ...[
          const Info(
            'Add a time-based authenticator entry using this secret. Keep it private. The secret disappears after successful verification.',
          ),
          SelectableText(secret!),
        ],
        if (factor != null) ...[
          TextField(
            controller: code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Six-digit authenticator code',
            ),
          ),
          TaskButton(
            label: 'Verify administrator session',
            task: (_) async {
              if (!RegExp(r'^\d{6}$').hasMatch(code.text))
                throw const FormatException('Enter a six-digit code.');
              await auth.mfa.challengeAndVerify(
                factorId: factor!,
                code: code.text,
              );
              code.clear();
              secret = null;
              await c.refresh();
              if (mounted) setState(() {});
            },
          ),
        ],
      ],
    );
  }
}

/// Admin Workspace matching Screen 12 of the reference design:
/// Clean 2-column square white tile grid with outline icons, bold titles,
/// and direct navigation to each administrative tool.
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});
  @override
  Widget build(BuildContext context) => QueryView(
    action: 'admin_dashboard',
    builder: (context, v) {
      final d = object(v);
      final t = Theme.of(context);
      final tiles = [
        (
          icon: Icons.people_outline_rounded,
          title: 'Providers & listings',
          subtitle:
              'Pending reviews (${whole(d['providers']) + whole(d['listings'])})',
          page: const AdminQueues(),
        ),
        (
          icon: Icons.assessment_outlined,
          title: 'Reports & disputes',
          subtitle: 'Open cases (${d['cases'] ?? 0})',
          page: const AdminList(kind: 'cases'),
        ),
        (
          icon: Icons.manage_accounts_outlined,
          title: 'Users',
          subtitle:
              'Active accounts (${d['total_users'] ?? 0}) · suspend/manage',
          page: const AdminList(kind: 'users'),
        ),
        (
          icon: Icons.gavel_rounded,
          title: 'Restrictions',
          subtitle: 'Active suspensions (${d['active_restrictions'] ?? 0})',
          page: const AdminList(kind: 'restrictions'),
        ),
        (
          icon: Icons.bar_chart_rounded,
          title: 'Analytics',
          subtitle:
              '${d['total_bookings'] ?? 0} bookings · ${d['payment_disagreements'] ?? 0} disagreements',
          page: const MetricsPage(),
        ),
        (
          icon: Icons.settings_outlined,
          title: 'Settings',
          subtitle: 'Policies, audit & data requests',
          page: const AdminSettings(),
        ),
      ];

      return PageBody(
        children: [
          Text('Admin Workspace', style: t.textTheme.headlineMedium),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 330 &&
                      MediaQuery.textScalerOf(context).scale(14) <= 21
                  ? 2
                  : 1;
              final width = (box.maxWidth - 12 * (columns - 1)) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final tile in tiles)
                    SizedBox(
                      width: width,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => openPage<void>(
                            context,
                            Scaffold(
                              appBar: AppBar(title: Text(tile.title)),
                              body: tile.page,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  tile.icon,
                                  size: 26,
                                  color: t.colorScheme.onSurface,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  tile.title,
                                  style: t.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  tile.subtitle,
                                  style: t.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const Info(
            'Provider approval and listing approval are independent. Sensitive evidence views and administrative decisions are recorded in the audit trail.',
          ),
        ],
      );
    },
  );
}

class AdminQueues extends StatelessWidget {
  const AdminQueues({super.key});
  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const PageHeading(
        'Review queues',
        subtitle:
            'Open a queue to inspect its records and supporting evidence.',
      ),
      for (final entry in const {
        'providers': 'Provider verification',
        'listings': 'Listing reviews',
        'appeals': 'Cancellation appeals',
        'payments': 'Payments and reconciliation',
        'restrictions': 'Account restrictions',
        'users': 'Account search',
        'data_requests': 'Privacy requests',
        'audit': 'Audit history',
      }.entries)
        OutlinedButton.icon(
          icon: const Icon(Icons.chevron_right),
          label: Text(entry.value),
          onPressed: () => openPage<void>(context, AdminList(kind: entry.key)),
        ),
    ],
  );
}

class AdminList extends StatefulWidget {
  final String kind;
  const AdminList({super.key, required this.kind});
  @override
  State<AdminList> createState() => _AdminListState();
}

class _AdminListState extends State<AdminList> {
  final search = TextEditingController();
  String status = 'all', term = '';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    final statuses = switch (k) {
      'providers' => [
        'all',
        'pending',
        'approved',
        'changes_requested',
        'rejected',
        'suspended',
      ],
      'listings' => [
        'all',
        'pending',
        'approved',
        'draft',
        'changes_requested',
        'rejected',
      ],
      'appeals' => ['all', 'pending', 'approved', 'rejected'],
      'cases' => ['all', 'open', 'investigating', 'resolved', 'dismissed'],
      'payments' => [
        'all',
        'initiated',
        'pending',
        'unknown',
        'failed',
        'paid',
        'reversed',
      ],
      _ => ['all'],
    };
    return Scaffold(
      appBar: AppBar(title: Text(label(k))),
      body: Column(
        children: [
          if (statuses.length > 1)
            Padding(
              padding: const EdgeInsets.all(16),
              child: DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: statuses
                    .map(
                      (s) =>
                          DropdownMenuItem(value: s, child: Text(stateText(s))),
                    )
                    .toList(),
                onChanged: (v) => setState(() => status = v!),
              ),
            ),
          if (['users', 'audit'].contains(k))
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: search,
                decoration: InputDecoration(
                  labelText: k == 'users' ? 'Name' : 'Audit action',
                  suffixIcon: IconButton(
                    tooltip: 'Search',
                    icon: const Icon(Icons.search),
                    onPressed: () => setState(() => term = search.text.trim()),
                  ),
                ),
                onSubmitted: (v) => setState(() => term = v.trim()),
              ),
            ),
          Expanded(
            child: PagedRecords(
              action: 'admin_$k',
              data: {
                'status': status,
                if (k == 'users') 'name': term,
                if (k == 'audit') 'action': term,
              },
              tile: (context, r) => Card(
                child: ListTile(
                  title: Text(
                    '${r['legal_name'] ?? r['title'] ?? r['category'] ?? r['display_name'] ?? r['reference'] ?? r['action'] ?? label(r['kind'] ?? r['reason'] ?? 'Appeal')}',
                  ),
                  subtitle: Text(
                    '${stateText('${r['status'] ?? r['account_state'] ?? (r['active'] == true ? 'active' : 'recorded')}')} · ${identifier(r['id'])}\n${dateTimeText(r['created_at'])}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openPage<void>(context, AdminDetail(kind: k, record: r)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminDetail extends StatelessWidget {
  final String kind;
  final Json record;
  const AdminDetail({super.key, required this.kind, required this.record});
  @override
  Widget build(BuildContext context) {
    final action = switch (kind) {
      'providers' => 'admin_provider',
      'listings' => 'admin_listing',
      'appeals' => 'admin_appeal',
      'cases' => 'admin_case',
      'payments' => 'admin_payment',
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(title: Text('${label(kind)} ${identifier(record['id'])}')),
      body: action == null
          ? detail(context, record)
          : QueryView(
              action: action,
              data: {
                'id': record['id'],
                'purpose':
                    'Review the assigned $kind record and supporting evidence.',
              },
              builder: (context, r) => detail(context, object(r)),
            ),
    );
  }

  Widget detail(BuildContext context, Json r) {
    final c = AppScope.of(context);
    final id = '${r['id']}';
    final widgets = <Widget>[
      StatusPill(
        r['status'] ??
            r['account_state'] ??
            (r['active'] == true ? 'active' : 'recorded'),
      ),
    ];
    if (kind == 'providers') {
      widgets.addAll([
        Facts({
          'Legal name': r['legal_name'],
          'Identity document': r['identity_number'],
          'Permission': r['permission_description'],
          'Revision': r['revision'],
          'Previous feedback': r['feedback'],
        }),
        EvidencePanel(
          type: 'provider',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose:
              'Verify identity and ownership for this provider application.',
        ),
        for (final h in records(r['revisions']))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Facts({
                'Historical version': h['revision'],
                'Legal name': object(h['snapshot'])['legal_name'],
                'Identity number': object(h['snapshot'])['identity_number'],
                'Permission': object(h['snapshot'])['permission_description'],
                'Feedback': object(h['snapshot'])['feedback'],
              }),
            ),
          ),
        if (['pending', 'suspended'].contains(r['status']))
          ...decisionButtons(context, 'provider_decision', id),
      ]);
    }
    if (kind == 'listings') {
      widgets.addAll([
        Facts({
          'Title': r['title'],
          'Description': r['description'],
          'Address': r['address'],
          'Service': label(r['service_type']),
          'Price': '${money(r['rate_minor'])} / ${r['unit_minutes']} minutes',
          'Coordinates': '${r['latitude']}, ${r['longitude']}',
          'Vehicle categories': (r['vehicle_types'] as List? ?? []).join(', '),
          'Access': r['access_instructions'],
          'Feedback': r['feedback'],
        }),
        for (final s in records(r['resources']))
          Facts({
            'Resource': s['label'],
            'Kind': s['kind'],
            'Capacity': s['capacity'],
            'Connector': s['connector'],
            'Power': s['power_kw'],
          }),
        EvidencePanel(
          type: 'listing',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose: 'Inspect resource photos for listing approval.',
        ),
        if (r['status'] == 'pending')
          ...decisionButtons(context, 'listing_decision', id),
      ]);
    }
    if (kind == 'appeals') {
      widgets.addAll([
        Facts({
          'Explanation': r['explanation'],
          'Restriction': object(r['restriction'])['explanation'],
          'Decision': r['decision_reason'],
        }),
        EvidencePanel(
          type: 'appeal',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose: 'Review evidence for a cancellation appeal.',
        ),
        if (r['status'] == 'pending')
          ...decisionButtons(context, 'appeal_decision', id, changes: false),
      ]);
    }
    if (kind == 'cases') {
      widgets.addAll([
        Facts({
          'Category': r['category'],
          'Report': r['explanation'],
          'Record type': r['entity_type'],
          'Record': identifier(r['entity_id']),
          'Resolution': r['resolution'],
        }),
        EvidencePanel(
          type: 'case',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose: 'Review evidence supplied with this reported case.',
        ),
        if (object(r['reported_message']).isNotEmpty)
          Facts({'Reported message': object(r['reported_message'])['body']}),
        if (object(r['review']).isNotEmpty)
          Facts({
            'Rating': object(r['review'])['rating'],
            'Reported review': object(r['review'])['body'],
          }),
        if (object(r['booking']).isNotEmpty)
          Facts({
            'Booking state': object(r['booking'])['status'],
            'Price': money(object(r['booking'])['amount_minor']),
            'Consumer': object(r['booking'])['consumer_name'],
            'Provider': object(r['booking'])['provider_name'],
          }),
        if (records(r['chat_evidence']).isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Retained booking chat evidence (audited)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  for (final msg in records(r['chat_evidence']))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Facts({
                            '${msg['sender_name'] ?? 'Participant'} · ${dateTimeText(msg['created_at'])}':
                                msg['body'],
                          }),
                          if (r['entity_type'] == 'conversation' &&
                              msg['id'] != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () => runCommand(
                                  context,
                                  'moderate_content',
                                  {
                                    'id': msg['id'],
                                    'case_id': id,
                                    'hidden': msg['hidden'] != true,
                                  },
                                  reasonTitle: msg['hidden'] == true
                                      ? 'Restore message'
                                      : 'Hide message',
                                ),
                                child: Text(
                                  msg['hidden'] == true
                                      ? 'Restore message'
                                      : 'Hide message',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (r['entity_type'] == 'completion' &&
            object(r['booking'])['status'] == 'completion_pending') ...[
          FilledButton(
            onPressed: () => runCommand(
              context,
              'case_decision',
              {
                'id': id,
                'status': 'resolved',
                'booking_disposition': 'complete',
              },
              reasonTitle: 'Resolve & complete booking',
              detail:
                  'Closes this dispute, marks the booking completed, and opens direct payment confirmations.',
            ),
            child: const Text('Resolve dispute & complete booking'),
          ),
          OutlinedButton(
            onPressed: () => runCommand(
              context,
              'case_decision',
              {
                'id': id,
                'status': 'resolved',
                'booking_disposition': 'cancel',
              },
              reasonTitle: 'Resolve & cancel booking',
              detail:
                  'Closes this dispute and cancels the booking without a consumer strike.',
            ),
            child: const Text('Resolve dispute & cancel booking'),
          ),
        ],
        if (r['entity_type'] == 'booking' &&
            object(r['booking'])['strike_applied'] == true)
          OutlinedButton(
            onPressed: () => runCommand(context, 'exempt_cancellation', {
              'id': r['entity_id'],
            }, reasonTitle: 'Approve emergency exemption'),
            child: const Text('Approve qualifying cancellation exemption'),
          ),
        if (['review', 'message'].contains(r['entity_type'])) ...[
          OutlinedButton(
            onPressed: () => runCommand(context, 'moderate_content', {
              'id': r['entity_id'],
              'case_id': id,
              'hidden': true,
            }, reasonTitle: 'Restrict reported content'),
            child: const Text('Hide reported content'),
          ),
          OutlinedButton(
            onPressed: () => runCommand(context, 'moderate_content', {
              'id': r['entity_id'],
              'case_id': id,
              'hidden': false,
            }, reasonTitle: 'Restore reported content'),
            child: const Text('Restore reported content'),
          ),
        ],
        for (final status in (r['entity_type'] == 'completion' &&
                object(r['booking'])['status'] == 'completion_pending')
            ? ['investigating']
            : ['investigating', 'resolved', 'dismissed'])
          OutlinedButton(
            onPressed: () => runCommand(context, 'case_decision', {
              'id': id,
              'status': status,
            }, reasonTitle: 'Mark case $status'),
            child: Text('Mark $status'),
          ),
        for (final e in records(r['events']))
          ListTile(
            title: Text(label(e['action'])),
            subtitle: Text('${e['note']}\n${dateTimeText(e['created_at'])}'),
          ),
      ]);
    }
    if (kind == 'payments') {
      widgets.addAll([
        Facts({
          'Gateway': r['provider'],
          'Reference': r['reference'],
          'Amount': money(r['amount_minor']),
          'Environment': r['environment'],
          'Bank transaction': r['gateway_transaction_id'],
          'Obligation state': object(r['obligation'])['status'],
          'Refund state': r['refund_state'],
        }),
        TaskButton(
          label: 'Reconcile with payment gateway',
          task: (_) async {
            final result = await c.api.edge('payments', {
              'action': 'admin_reconcile',
              'attempt_id': id,
            });
            c.changed();
            c.tell(stateText('${result['status']}'));
          },
        ),
        if (r['status'] == 'paid')
          TaskButton(
            label: 'Request verified refund',
            destructive: true,
            task: (requestId) async {
              final reason = await reasonDialog(
                context,
                'Request a gateway refund',
                explanation: 'The original ledger entry remains. Earnings reverse only after gateway verification.',
              );
              if (reason == null) return;
              final result = await c.api.edge('payments', {
                'action': 'refund',
                'attempt_id': id,
                'reason': reason,
                'request_id': requestId,
              });
              c.changed();
              c.tell(stateText('${result['status']}'));
            },
          ),
      ]);
    }
    if (kind == 'restrictions') {
      widgets.addAll([
        Facts({
          'Account': r['display_name'],
          'Reason': r['reason'],
          'Explanation': r['explanation'],
          'Issued': dateTimeText(r['created_at']),
        }),
        if (r['active'] == true &&
            ['suspension', 'provider_suspension'].contains(r['reason']))
          OutlinedButton(
            onPressed: () => runCommand(context, 'clear_suspension', {
              'id': id,
            }, reasonTitle: 'Reinstate account privilege'),
            child: const Text('Clear this suspension'),
          ),
      ]);
    }
    if (kind == 'users') {
      widgets.addAll([
        Facts({
          'Name': r['display_name'],
          'City': r['city'],
          'Account state': r['account_state'],
          'Consecutive strikes': r['consecutive_strikes'],
          'Approved provider': r['is_provider'],
        }),
        for (final type in ['suspension', 'provider_suspension'])
          OutlinedButton(
            onPressed: () => runCommand(context, 'suspend_user', {
              'user_id': id,
              'restriction_type': type,
            }, reasonTitle: 'Issue ${label(type)}'),
            child: Text('Issue ${label(type)}'),
          ),
        OutlinedButton(
          onPressed: () => openPage<void>(
            context,
            CommandForm(
              title: 'Approved settlement destination',
              action: 'set_payout_destination',
              extra: {'provider_id': id},
              fields: const [
                FieldSpec(
                  'recipient_reference',
                  'Merchant recipient reference',
                ),
                FieldSpec('reason', 'Verification reason', lines: 3),
              ],
              introduction: 'Use the recipient reference verified under the approved merchant arrangement. This does not initiate a transfer.',
            ),
          ),
          child: const Text('Configure verified payout destination'),
        ),
        OutlinedButton(
          onPressed: () =>
              openPage<void>(context, SettlementPage(providerId: id)),
          child: const Text('Reconcile actual settlement'),
        ),
      ]);
    }
    if (kind == 'data_requests') {
      widgets.addAll([
        Facts({
          'Request': r['kind'],
          'Account': identifier(r['user_id']),
          'Reason': r['reason'],
        }),
        for (final status in ['held', 'completed'])
          OutlinedButton(
            onPressed: () => runCommand(
              context,
              'data_request_decision',
              {'id': id, 'status': status},
              reasonTitle: 'Mark data request $status',
              detail: 'Document any retention basis and actual processing completed before recording this decision.',
            ),
            child: Text('Mark $status'),
          ),
      ]);
    }
    if (kind == 'audit')
      widgets.add(
        Facts({
          'Action': r['action'],
          'Actor': r['actor_id'],
          'Record type': r['entity_type'],
          'Record': r['entity_id'],
          'Timestamp': dateTimeText(r['created_at']),
          'Correlation': r['correlation_id'],
          'Recorded detail': r['detail'],
        }),
      );
    return PageBody(children: widgets);
  }
}

List<Widget> decisionButtons(
  BuildContext context,
  String action,
  String id, {
  bool changes = true,
}) => [
  for (final decision in [
    'approved',
    if (changes) 'changes_requested',
    'rejected',
  ])
    OutlinedButton(
      onPressed: () => runCommand(context, action, {
        'id': id,
        'decision': decision,
      }, reasonTitle: 'Record ${label(decision)} decision'),
      child: Text(switch (decision) {
        'approved' => 'Approve',
        'changes_requested' => 'Request changes',
        _ => 'Reject',
      }),
    ),
];

class AdminSettings extends StatelessWidget {
  const AdminSettings({super.key});
  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      OutlinedButton(
        onPressed: () => openPage<void>(context, const PolicyPage()),
        child: const Text('Operational policy versions'),
      ),
      OutlinedButton(
        onPressed: () =>
            openPage<void>(context, const AdminList(kind: 'audit')),
        child: const Text('Audit history'),
      ),
      OutlinedButton(
        onPressed: () =>
            openPage<void>(context, const AdminList(kind: 'data_requests')),
        child: const Text('Data access and closure requests'),
      ),
      OutlinedButton(
        onPressed: () => openPage<void>(context, const MetricsPage()),
        child: const Text('Aggregate reports'),
      ),
      const Info(
        'Merchant secrets, environment changes, initial administrator provisioning and deployment settings remain server administration operations. They are never included in the Android application.',
      ),
    ],
  );
}

class PolicyPage extends StatelessWidget {
  const PolicyPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Operational policy')),
    body: QueryView(
      action: 'admin_policies',
      builder: (context, value) {
        final policies = records(value);
        final latest = policies.isEmpty ? <String, dynamic>{} : policies.first;
        final initial = <String, dynamic>{
          'fee_basis_points': 500,
          'hold_minutes': 30,
          'holds_enabled': true,
          'reminder_minutes': 30,
          'turnaround_minutes': 0,
          'unpaid_blocks_new': false,
          'emergency_exemptions': true,
          'verification_retention_days': 90,
          'chat_retention_days': 180,
          'record_retention_days': 365,
          ...latest,
          'reason': '',
          'accept_policy': false,
          'cancellation_fine_pkr': policies.isEmpty
              ? '200'
              : (latest['cancellation_fine_minor'] == null
                    ? ''
                    : decimalInput(latest['cancellation_fine_minor'])),
        };
        return PageBody(
          children: [
            const Info(
              'The service owner authorised initial defaults of a 5% provider fee and PKR 200 cancellation fine. Approve a new version to change them. Existing bookings and issued fines retain their accepted policy.',
            ),
            OutlinedButton(
              onPressed: () => openPage<void>(
                context,
                CommandForm(
                  title: 'Approve a new policy version',
                  action: 'save_policy',
                  button: 'Approve policy version',
                  fields: const [
                    FieldSpec(
                      'fee_basis_points',
                      'Provider fee · basis points',
                      numeric: true,
                      hint: '100 basis points = 1%; range 0–10000',
                    ),
                    FieldSpec(
                      'cancellation_fine_pkr',
                      'Cancellation fine · PKR',
                      requiredValue: false,
                      hint: 'Leave blank for no fine',
                    ),
                    FieldSpec(
                      'hold_minutes',
                      'Pending request expiry · minutes',
                      numeric: true,
                    ),
                    FieldSpec(
                      'holds_enabled',
                      'Hold capacity while awaiting provider',
                      toggle: true,
                    ),
                    FieldSpec(
                      'reminder_minutes',
                      'Reminder lead time · minutes',
                      numeric: true,
                    ),
                    FieldSpec(
                      'turnaround_minutes',
                      'Turnaround buffer · minutes',
                      numeric: true,
                    ),
                    FieldSpec(
                      'unpaid_blocks_new',
                      'Block new bookings for unpaid completed services',
                      toggle: true,
                    ),
                    FieldSpec(
                      'emergency_exemptions',
                      'Allow audited emergency exemptions',
                      toggle: true,
                    ),
                    FieldSpec(
                      'verification_retention_days',
                      'Superseded evidence retention · days',
                      numeric: true,
                    ),
                    FieldSpec(
                      'chat_retention_days',
                      'Chat retention · days',
                      numeric: true,
                    ),
                    FieldSpec(
                      'record_retention_days',
                      'Required record retention · days',
                      numeric: true,
                    ),
                    FieldSpec(
                      'effective_at_pkt',
                      'Effective date & time (PKT, optional)',
                      requiredValue: false,
                      hint:
                          'YYYY-MM-DD HH:MM (PKT) for future scheduling; blank = immediate',
                    ),
                    FieldSpec('reason', 'Approval rationale', lines: 4),
                    FieldSpec(
                      'accept_policy',
                      'I approve these explicit policy values',
                      toggle: true,
                    ),
                  ],
                  initial: initial,
                  transform: (data) {
                    final fine = data.remove('cancellation_fine_pkr');
                    data['cancellation_fine_minor'] = fine == null
                        ? null
                        : minorFromInput('$fine');
                    final rawEff = '${data.remove('effective_at_pkt') ?? ''}'.trim();
                    if (rawEff.isNotEmpty) {
                      final m = RegExp(
                        r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})$',
                      ).firstMatch(rawEff);
                      if (m == null) {
                        throw const FormatException(
                          'Enter Effective date & time as YYYY-MM-DD HH:MM (PKT).',
                        );
                      }
                      final utc = pickerToUtc(
                        DateTime(
                          int.parse(m.group(1)!),
                          int.parse(m.group(2)!),
                          int.parse(m.group(3)!),
                        ),
                        int.parse(m.group(4)!),
                        int.parse(m.group(5)!),
                      );
                      data['effective_at'] = utc.toIso8601String();
                    }
                    return data;
                  },
                ),
              ),
              child: const Text('Create and approve policy version'),
            ),
            for (final p in policies)
              () {
                final eff = DateTime.tryParse('${p['effective_at'] ?? ''}');
                final scheduled =
                    eff != null && eff.isAfter(DateTime.now().toUtc());
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Facts({
                      'Version': p['revision'],
                      'Status': scheduled ? 'Scheduled (future)' : 'Effective',
                      'Effective': dateTimeText(p['effective_at']),
                      'Provider fee': '${number(p['fee_basis_points']) / 100}%',
                      'Cancellation fine': p['cancellation_fine_minor'] == null
                          ? 'None'
                          : money(p['cancellation_fine_minor']),
                      'Hold expiry': '${p['hold_minutes']} minutes',
                      'Capacity hold': p['holds_enabled'],
                      'Unpaid blocks bookings': p['unpaid_blocks_new'],
                      'Emergency exemptions': p['emergency_exemptions'],
                      'Turnaround': '${p['turnaround_minutes']} minutes',
                      'Reason': p['reason'],
                    }),
                  ),
                );
              }(),
          ],
        );
      },
    ),
  );
}

class MetricsPage extends StatefulWidget {
  const MetricsPage({super.key});
  @override
  State<MetricsPage> createState() => _MetricsPageState();
}

class _MetricsPageState extends State<MetricsPage> {
  DateTime start = DateTime.now().toUtc().subtract(const Duration(days: 30)),
      end = DateTime.now().toUtc();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Aggregate operational reports')),
    body: QueryView(
      action: 'admin_metrics',
      data: {
        'starts_at': start.toIso8601String(),
        'ends_at': end.toIso8601String(),
      },
      builder: (context, value) {
        final m = object(value);
        return PageBody(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range),
              label: const Text('Choose report date range'),
              onPressed: () async {
                final now = karachiNow();
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(now.year, now.month, now.day),
                  initialDateRange: DateTimeRange(
                    start: karachiDate(start.toIso8601String()),
                    end: karachiDate(end.toIso8601String()),
                  ),
                );
                if (range == null || !mounted || !context.mounted) return;
                if (range.duration.inDays > 365) {
                  AppScope.of(context)
                      .tell('Choose a reporting interval up to one year.');
                  return;
                }
                setState(() {
                  start = pickerToUtc(range.start, 0, 0);
                  end = pickerToUtc(
                    range.end.add(const Duration(days: 1)),
                    0,
                    0,
                  );
                });
              },
            ),
            const Info(
              'This report contains aggregate activity. Private chat and identity evidence are excluded.',
            ),
            Facts({
              'Period from': dateTimeText(m['starts_at']),
              'Period until': dateTimeText(m['ends_at']),
              'Confirmed direct payments (period)': money(
                m['confirmed_direct_minor'] ?? m['paid_service_minor'],
              ),
            }),
            Text(
              'Period bookings by status',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(object(m['bookings_by_status'])),
            Text(
              'Period direct-payment confirmations',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(object(m['direct_payments_by_status'])),
            Text(
              'New listings created in period',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(object(m['new_listings_by_type'])),
            Text(
              'Current approved listing inventory (all-time)',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(
              object(
                m['current_approved_listings_by_type'] ?? m['listings_by_type'],
              ),
            ),
            TaskButton(
              label: 'Export aggregate report',
              task: (_) async =>
                  saveJson('Park_N_Charge_Operational_Report.json', m),
            ),
          ],
        );
      },
    ),
  );
}

class SettlementPage extends StatefulWidget {
  final String providerId;
  const SettlementPage({super.key, required this.providerId});
  @override
  State<SettlementPage> createState() => _SettlementPageState();
}

class _SettlementPageState extends State<SettlementPage> {
  final reference = TextEditingController();
  final selected = <String>{};
  @override
  void dispose() {
    reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verify actual provider settlement')),
    body: QueryView(
      action: 'admin_settlement_context',
      data: {'provider_id': widget.providerId},
      builder: (context, value) {
        final d = object(value);
        return PageBody(
          children: [
            const Info(
              'Reconciliation checks an existing merchant settlement reference. It does not initiate or assume an instant payout.',
            ),
            Facts({
              'Approved recipient': object(
                d['destination'],
              )['recipient_reference'],
            }),
            for (final e in records(d['earnings']))
              CheckboxListTile(
                value: selected.contains('${e['id']}'),
                onChanged: (v) => setState(() {
                  if (v == true)
                    selected.add('${e['id']}');
                  else
                    selected.remove('${e['id']}');
                }),
                title: Text(
                  '${identifier(e['booking_id'])} · ${money(e['net_minor'])}',
                ),
              ),
            TextField(
              controller: reference,
              decoration: const InputDecoration(
                labelText: 'Existing settlement reference',
              ),
            ),
            TaskButton(
              label: 'Verify settlement against merchant records',
              task: (_) async {
                final c = AppScope.of(context);
                await c.api.edge('settlements', {
                  'provider_id': widget.providerId,
                  'reference': reference.text.trim(),
                  'earning_ids': selected.toList(),
                });
                c.changed();
                c.tell('Settlement evidence recorded.');
              },
            ),
          ],
        );
      },
    ),
  );
}
