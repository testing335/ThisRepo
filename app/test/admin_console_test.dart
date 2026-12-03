import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/session.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/data/api.dart';
import 'package:park_n_charge/features/account.dart';
import 'package:park_n_charge/features/admin.dart';
import 'package:park_n_charge/features/shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AdminFixtureApi extends PncApi {
  final List<Json> capturedCommands = [];

  _AdminFixtureApi()
    : super(
        SupabaseClient(
          'https://fixture.invalid',
          'test-public-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
        baseUrl: 'https://fixture.invalid',
        publishableKey: 'test-public-key',
      );

  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    return switch (action) {
      'admin_dashboard' => {
        'providers': 4,
        'provider_resubmissions': 1,
        'listings': 6,
        'listing_revision_edits': 2,
        'appeals': 2,
        'cases': 3,
        'chat_reports_open': 1,
        'review_reports_open': 2,
        'completion_disputes_open': 1,
        'payment_disagreements': 1,
        'both_unpaid_count': 1,
        'confirmed_by_both_count': 37,
        'confirmed_by_both_minor': 1985000,
        'awaiting_payment_confirmations': 3,
        'approved_listings': 18,
        'completed_bookings': 42,
        'total_users': 25,
        'active_restrictions': 2,
      },
      'admin_priority_queue' => [
        {
          'id': 'obl-4812',
          'entity_id': '4812aaaa-1111-4111-8111-111111111111',
          'kind': 'payment_disagreement',
          'category': 'Payment Disagreement',
          'subject': 'PKR 550 · Consumer: Yes vs Provider: No',
          'submitted_at': DateTime.now()
              .toUtc()
              .subtract(const Duration(minutes: 18))
              .toIso8601String(),
          'status': 'disagreement',
        },
        {
          'id': 'prv-1042',
          'entity_id': '1042aaaa-1111-4111-8111-111111111111',
          'kind': 'providers',
          'category': 'Provider KYC',
          'subject': 'Tariq Mahmood (Tariq M.) · Rev 2',
          'submitted_at': DateTime.now()
              .toUtc()
              .subtract(const Duration(hours: 2))
              .toIso8601String(),
          'status': 'pending',
        },
      ],
      'admin_providers' => [
        {
          'id': 'prv-1042',
          'user_id': 'user-tariq',
          'legal_name': 'Tariq Mahmood',
          'display_name': 'Tariq M.',
          'status': 'pending',
          'revision': 2,
        },
      ],
      'admin_provider' => {
        'id': 'prv-1042',
        'user_id': 'user-tariq',
        'legal_name': 'Tariq Mahmood',
        'display_name': 'Tariq M.',
        'identity_number': '35202-1234567-1',
        'permission_description': 'Signed NOC for Gulberg Plaza Gate 2 bays',
        'status': 'pending',
        'revision': 2,
        'files': [
          {
            'id': 'file-cnic',
            'category': 'identity',
            'mime_type': 'application/pdf',
            'size_bytes': 2400000,
            'scan_status': 'clean',
          },
        ],
        'revisions': [
          {
            'revision': 1,
            'status': 'changes_requested',
            'created_at': '2026-11-26T09:00:00Z',
            'snapshot': {
              'feedback': 'Please upload clearer photo of Gate 2 entrance.',
            },
          },
        ],
      },
      'admin_listings' => [
        {
          'id': 'lst-309',
          'title': 'Gulberg Hub Annex',
          'version': 2,
          'status': 'pending',
          'paused_by_owner': true,
        },
      ],
      'admin_listing' => {
        'id': 'lst-309',
        'title': 'Gulberg Hub Annex',
        'address': 'Gulberg III, Lahore',
        'service_type': 'combined',
        'version': 2,
        'status': 'pending',
        'rate_minor': 55000,
        'unit_minutes': 60,
        'owner_name': 'Tariq M.',
        'paused_by_owner': true,
        'listing_active': false,
        'listing_archived': false,
        'latitude': 31.5104,
        'longitude': 74.3487,
        'access_instructions': 'Gate 3 Rear Lane · Max height 2.1 m',
        'vehicle_types': ['car'],
        'resources': [
          {'label': 'Covered Bays', 'kind': 'parking', 'capacity': 6},
          {
            'label': 'DC Chargers',
            'kind': 'charging',
            'capacity': 2,
            'connector': 'CCS2',
            'power_kw': 60,
          },
        ],
        'files': <Json>[],
      },
      'admin_appeals' => [
        {
          'id': 'apl-214',
          'consumer_name': 'Usman R.',
          'status': 'pending',
          'consecutive_strikes': 3,
        },
      ],
      'admin_appeal' => {
        'id': 'apl-214',
        'consumer_name': 'Usman R.',
        'status': 'pending',
        'consecutive_strikes': 3,
        'other_active_restrictions': 0,
        'explanation':
            'Sudden family hospital visit at Doctors Hospital Lahore.',
        'restriction': {
          'explanation': 'Three consecutive qualifying consumer cancellations.',
        },
        'qualifying_cancellations': [
          {
            'id': '4510aaaa-1111-4111-8111-111111111111',
            'updated_at': '2026-11-18T10:00:00Z',
            'reason': 'Late cancel (12m prior)',
          },
          {
            'id': '4682aaaa-1111-4111-8111-111111111111',
            'updated_at': '2026-11-24T10:00:00Z',
            'reason': 'Late cancel (8m prior)',
          },
          {
            'id': '4799aaaa-1111-4111-8111-111111111111',
            'updated_at': '2026-11-30T10:00:00Z',
            'reason': 'Restriction triggered',
          },
        ],
        'files': <Json>[],
      },
      'admin_cases' => [
        {
          'id': 'rpt-711',
          'entity_type': 'message',
          'entity_id': 'msg-711',
          'category': 'Prohibited Contact & Harassment',
          'reporter_name': 'Provider Bilal K.',
          'status': 'open',
          'created_at': '2026-12-01T06:14:00Z',
        },
        {
          'id': 'rev-889',
          'entity_type': 'review',
          'entity_id': 'review-889',
          'category': 'Review report',
          'reporter_name': 'Provider Tariq M.',
          'status': 'open',
          'created_at': '2026-12-01T05:00:00Z',
        },
      ],
      'admin_case' => {
        'id': 'rpt-711',
        'entity_type': 'message',
        'entity_id': 'msg-711',
        'category': 'Prohibited Contact & Harassment',
        'explanation': 'Reported contact sharing attempt in booking chat.',
        'status': 'open',
        'reported_message': {
          'body': '[REDACTED PHONE] message me directly.',
        },
        'files': <Json>[],
        'events': <Json>[],
      },
      'admin_payment_confirmations' => [
        {
          'id': 'obl-4812',
          'booking_id': '4812aaaa-1111-4111-8111-111111111111',
          'amount_minor': 55000,
          'currency': 'PKR',
          'status': 'due',
          'confirmation_status': 'disagreement',
          'consumer_name': 'Faiqa A.',
          'provider_name': 'Tariq M.',
          'consumer_confirmed': true,
          'consumer_confirmed_at': '2026-12-01T11:12:00Z',
          'consumer_payment_note': 'Paid PKR 550 via bank transfer.',
          'provider_confirmed': false,
          'provider_confirmed_at': '2026-12-01T11:18:00Z',
          'provider_payment_note': 'Did not receive transfer yet.',
          'case_files': <Json>[],
        },
      ],
      'admin_audit' => [
        {
          'id': 101,
          'created_at': '2026-12-01T12:06:14Z',
          'correlation_id': '4821aaaa-1111-4111-8111-111111111111',
          'action': 'payment.direct_confirmation',
          'actor_name': 'Admin #A-04',
          'entity_type': 'obligation',
          'entity_id': '4821aaaa-1111-4111-8111-111111111111',
        },
      ],
      'admin_policies' => [
        {
          'revision': 1,
          'effective_at': '2026-12-02T00:00:00Z',
          'fee_basis_points': 0,
          'cancellation_fine_minor': 20000,
          'hold_minutes': 30,
          'holds_enabled': true,
          'reminder_minutes': 30,
          'turnaround_minutes': 0,
          'unpaid_blocks_new': false,
          'emergency_exemptions': true,
          'reason': 'Direct-payment baseline',
        },
      ],
      _ => [],
    };
  }

  @override
  Future<dynamic> command(
    String action,
    Json data, {
    String? requestId,
  }) async {
    capturedCommands.add({'action': action, 'data': data});
    return {'saved': true};
  }
}

Widget _wrapDesktop(AppController controller, Widget child, Brightness b) =>
    AppScope(
      controller: controller,
      child: MaterialApp(
        theme: appTheme(b),
        home: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('Admin PDF Page 1/8: AdminGate renders MFA workspace with governance cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = (await tester.runAsync(() async => _AdminFixtureApi()))!;
    addTearDown(() => tester.runAsync(api.client.dispose));
    final controller = AppController(api)
      ..profile = {'id': 'admin-1', 'display_name': 'Admin #A-04'};
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapDesktop(
        controller,
        const AdminGate(child: Text('UNLOCKED')),
        Brightness.dark,
      ),
    );
    await tester.pump();

    expect(
      find.text(
        'Authorised governance for verification, moderation & case resolution.',
      ),
      findsOneWidget,
    );
    expect(find.text('MFA Enforced'), findsOneWidget);
    expect(find.text('Server-Side RBAC'), findsOneWidget);
    expect(find.text('Administrator Sign-In'), findsOneWidget);
    expect(find.text('Password verified ✓'), findsOneWidget);
    expect(find.text('1 / 8 · ADMIN AUTH & MFA'), findsOneWidget);
    expect(find.text('UNLOCKED'), findsNothing);
  });

  testWidgets(
    'Admin PDF Pages 2-8: AdminConsole navigates all 8 screens and records separate payment outcome',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = (await tester.runAsync(() async => _AdminFixtureApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));
      final controller = AppController(api)
        ..profile = {'id': 'admin-1', 'display_name': 'Admin #A-04'};
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapDesktop(controller, const AdminConsole(), Brightness.dark),
      );
      await tester.pumpAndSettle();

      // Page 2 / 8 — Priority Queues
      expect(find.text('Administrator Workspace'), findsOneWidget);
      expect(find.text('2 / 8 · PRIORITY QUEUES'), findsOneWidget);
      expect(find.text('Priority Work Queue'), findsOneWidget);

      // Page 3 / 8 — Provider KYC
      await tester.tap(find.text('Provider KYC').first);
      await tester.pumpAndSettle();
      expect(find.text('3 / 8 · PROVIDER KYC'), findsOneWidget);
      expect(find.text('PRIVATE EVIDENCE FILES'), findsOneWidget);
      expect(find.text('PRESERVED REVIEW HISTORY'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('admin-kyc-reason-field')),
        'Verified CNIC, NOC signature, and Gate 2 charger photos.',
      );
      await tester.tap(find.byKey(const ValueKey('admin-approve-provider-btn')));
      await tester.pumpAndSettle();
      expect(
        api.capturedCommands.any(
          (cmd) =>
              cmd['action'] == 'provider_decision' &&
              object(cmd['data'])['decision'] == 'approved',
        ),
        isTrue,
      );

      // Page 4 / 8 — Listing Reviews (shows separate Paused by owner visibility)
      await tester.tap(find.text('Listing Reviews').first);
      await tester.pumpAndSettle();
      expect(find.text('4 / 8 · LISTING REVIEW'), findsOneWidget);
      expect(find.text('Time-Based PKR Rate (Non-kWh ✓)'), findsOneWidget);
      expect(
        find.text('RESULTING VISIBILITY (SEPARATE FROM APPROVAL)'),
        findsOneWidget,
      );
      expect(find.text('Stays Paused until owner resumes'), findsOneWidget);

      // Page 5 / 8 — Appeals & Strikes
      await tester.tap(find.text('Appeals & Strikes').first);
      await tester.pumpAndSettle();
      expect(find.text('5 / 8 · STRIKES & APPEALS'), findsOneWidget);
      expect(find.text('CONSECUTIVE QUALIFYING CANCELLATIONS'), findsOneWidget);
      expect(
        find.textContaining('No other active moderation or abuse restrictions'),
        findsOneWidget,
      );

      // Page 6 / 8 — Reports & Moderation
      await tester.tap(find.text('Reports & Moderation').first);
      await tester.pumpAndSettle();
      expect(find.text('6 / 8 · REPORTS & MODERATION'), findsOneWidget);
      expect(find.text('Harassment / Contact Sharing'), findsOneWidget);
      expect(find.text('Service completion disputed'), findsOneWidget);

      // Page 7 / 8 — Payment Confirmations (preserves immutable answers & records separate outcome)
      await tester.tap(find.text('Payment Confirmations').first);
      await tester.pumpAndSettle();
      expect(find.text('7 / 8 · PAYMENT CONFIRMATIONS'), findsOneWidget);
      expect(find.text('Original answers preserved'), findsOneWidget);
      expect(find.textContaining('Paid PKR 550 via bank transfer.'), findsOneWidget);
      expect(find.textContaining('Did not receive transfer yet.'), findsOneWidget);
      await tester.drag(find.byType(ListView).last, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('admin-payment-case-reason')),
        'Reviewed transfer screenshot and timestamp; marking paid verified.',
      );
      await tester.tap(find.byKey(const ValueKey('admin-resolve-paid-verified')));
      await tester.pumpAndSettle();
      expect(
        api.capturedCommands.any(
          (cmd) =>
              cmd['action'] == 'resolve_payment_confirmation_case' &&
              object(cmd['data'])['outcome'] == 'paid_verified',
        ),
        isTrue,
      );

      // Page 8 / 8 — Audit & Exports
      await tester.tap(find.text('Audit & Exports').first);
      await tester.pumpAndSettle();
      expect(find.text('8 / 8 · AUDIT & METRICS'), findsOneWidget);
      expect(find.text('Amount confirmed by both'), findsOneWidget);
      expect(find.text('Protected Append-Only Audit Log (UTC)'), findsOneWidget);
      expect(find.text('Export aggregate report'), findsOneWidget);
    },
  );

  testWidgets(
    'Web-only isolation: AdminWebEntry renders Step 1 credentials when signed out; Android hides Admin workspace',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = (await tester.runAsync(() async => _AdminFixtureApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));
      final controller = AppController(api)
        ..profile = {
          'id': 'admin-1',
          'display_name': 'Admin #A-04',
          'is_admin': true,
        };
      addTearDown(controller.dispose);

      // 1. On Android/non-web (!kIsWeb), switching workspace to 'admin' is blocked
      controller.setWorkspace('admin');
      expect(controller.workspace, 'consumer');

      // 2. Android AccountPage and PncDrawer never expose 'Admin workspace'
      await tester.pumpWidget(
        _wrapDesktop(controller, const AccountPage(), Brightness.dark),
      );
      await tester.pumpAndSettle();
      expect(find.text('Admin workspace'), findsNothing);

      await tester.pumpWidget(
        _wrapDesktop(
          controller,
          PncDrawer(onSelectWorkspace: (_) {}),
          Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Admin workspace'), findsNothing);
      expect(find.byKey(const ValueKey('drawer-workspace-admin')), findsNothing);

      // 3. Dedicated Web entry (AdminWebEntry) renders Step 1 Admin Sign-In when signed out
      await tester.pumpWidget(
        _wrapDesktop(controller, const AdminWebEntry(), Brightness.dark),
      );
      await tester.pumpAndSettle();
      expect(find.text('Administrator Sign-In'), findsOneWidget);
      expect(find.text('Step 1 of 2 · Administrator Credentials'), findsOneWidget);
      expect(find.text('Web Desktop Console Only'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-web-email')), findsOneWidget);
    },
  );
}
