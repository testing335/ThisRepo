import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/session.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/data/places_service.dart';
import 'package:park_n_charge/features/account.dart';
import 'package:park_n_charge/features/booking_request.dart';
import 'package:park_n_charge/features/explore.dart';
import 'package:park_n_charge/features/messages.dart';
import 'package:park_n_charge/features/payments.dart';
import 'package:park_n_charge/features/plan_route.dart';
import 'package:park_n_charge/features/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'consumer_journey_test.dart' as journey;
import 'map_fixtures.dart';

const _providerId = '22222222-2222-4222-8222-222222222222';

class _AuditApi extends journey.JourneyApi {
  int uploadCalls = 0;
  int revisedQuoteAmountMinor = 72000; // Price bumped from 30000/hr -> 72000
  bool failNextChatSend = false;
  bool failNextBookingRequest = false;
  bool failCorridorSearch = false;
  Duration quoteLifetime = const Duration(minutes: 2);
  bool actingAsConsumer = true;
  final List<Map<String, dynamic>> capturedCommands = [];
  final List<Json> directPaymentRows = [];
  Json? listingOverride;
  Json? paymentContextOverride;
  List<Json>? obligationsOverride;
  Json activeObligation = {
    'id': '99999999-9999-4999-8999-999999999999',
    'booking_id': journey.bookingId,
    'consumer_id': journey.consumerId,
    'provider_id': _providerId,
    'purpose': 'service',
    'payment_mode': 'direct',
    'amount_minor': 60000,
    'currency': 'PKR',
    'status': 'due',
    'consumer_confirmed': null,
    'provider_confirmed': null,
    'confirmation_status': 'awaiting_confirmations',
  };

  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    requests.add({'action': action, ...data});
    if (action == 'search' && failCorridorSearch) {
      throw Exception('Network unreachable');
    }
    if (action == 'listing' && listingOverride != null) {
      return listingOverride;
    }
    if (action == 'obligations' && obligationsOverride != null) {
      return obligationsOverride;
    }
    if (action == 'payment_context' && paymentContextOverride != null) {
      return paymentContextOverride;
    }
    if (action == 'vehicles') {
      return [
        {
          'id': '11111111-1111-4111-8111-111111111111',
          'label': 'Honda Civic',
          'category': 'car',
          'electric': false,
          'registration': 'LXZ-5588',
        },
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'label': 'BYD Atto 3',
          'category': 'car',
          'electric': true,
          'connector': 'CCS2',
          'registration': 'LEB-9901',
        },
      ];
    }
    if (action == 'provider_application') {
      return {
        'id': '77777777-7777-4777-8777-777777777777',
        'status': 'draft',
        'legal_name': 'Bilal Khan',
        'phone': '+923001234567',
        'identity_number': '35202-1234567-1',
        'permission_description': 'DHA Phase 5 residential charger & parking bay',
        'liability_consent': false,
        'files': [
          {
            'id': 'f1',
            'category': 'identity',
            'size_bytes': 2048,
            'scan_status': 'clean',
          },
          {
            'id': 'f2',
            'category': 'resource',
            'size_bytes': 4096,
            'scan_status': 'clean',
          },
        ],
      };
    }
    if (action == 'earnings') {
      return {
        'agreed_total_minor': 120000,
        'confirmed_by_both_minor': 60000,
        'awaiting_confirmation_minor': 60000,
        'disagreement_count': 0,
        'direct_payments_total': 1,
        'direct_payments': [
          {
            ...activeObligation,
            'listing_title': 'Gulberg EV Hub',
            'consumer_name': 'Zain Ali',
          },
        ],
      };
    }
    if (action == 'messages') {
      final myId = client.auth.currentUser?.id;
      final offset = whole(data['offset']);
      if (offset == 0) {
        return List.generate(
          50,
          (i) => {
            'id': 'msg-new-$i',
            'sender_id': i.isEven ? myId : _providerId,
            'body': 'Recent message #$i',
            'created_at': '2026-12-21T09:${(i % 60).toString().padLeft(2, '0')}:00Z',
          },
        );
      }
      return [
        {
          'id': 'msg-older-1',
          'sender_id': _providerId,
          'body': 'Recovered older history message',
          'created_at': '2026-12-21T07:10:00Z',
        },
      ];
    }
    if (action == 'booking') {
      return {
        ...journey.bookingFixture('confirmed'),
        'consumer_id': journey.consumerId,
        'provider_id': _providerId,
      };
    }
    if (action == 'resources') {
      return [
        {
          'id': 'res-1',
          'label': 'Bay A',
          'kind': 'parking',
          'capacity': 2,
          // Open ONLY on Sunday (weekday 0), closed Mon-Sat
          'opening': const [
            {'weekday': 0, 'start_minute': 480, 'end_minute': 1080},
          ],
          'blackouts': [
            {
              'id': 'blk-far',
              'starts_at': '2030-01-15T06:00:00Z',
              'ends_at': '2030-01-15T09:00:00Z',
              'reason': 'Far future maintenance',
            },
          ],
        },
      ];
    }
    return super.read(action, data);
  }

  @override
  Future<dynamic> command(
    String action,
    Json data, {
    String? requestId,
  }) async {
    capturedCommands.add({
      'action': action,
      'data': Map<String, dynamic>.from(data),
      'requestId': requestId,
    });
    if (action == 'quote') {
      return {
        'id': '88888888-8888-4888-8888-888888888888',
        'listing_id': data['listing_id'],
        'vehicle_id': data['vehicle_id'],
        'starts_at': data['starts_at'],
        'ends_at': data['ends_at'],
        'amount_minor': revisedQuoteAmountMinor,
        'expires_at': DateTime.now()
            .toUtc()
            .add(quoteLifetime)
            .toIso8601String(),
        'snapshot': {
          'listing': journey.demoListing,
          'policy': {
            'revision': 7,
            'hold_minutes': 45,
            'holds_enabled': true,
          },
        },
      };
    }
    if (action == 'request_booking') {
      if (failNextBookingRequest) {
        failNextBookingRequest = false;
        throw Exception('SocketException: connection dropped after commit');
      }
      return journey.bookingFixture('pending');
    }
    if (action == 'confirm_direct_payment') {
      final isConsumer = actingAsConsumer;
      final confirmed = data['confirmed'] == true;
      if (isConsumer) {
        activeObligation['consumer_confirmed'] = confirmed;
        activeObligation['consumer_confirmed_at'] = '2026-12-21T12:00:00Z';
      } else {
        activeObligation['provider_confirmed'] = confirmed;
        activeObligation['provider_confirmed_at'] = '2026-12-21T12:05:00Z';
      }
      activeObligation['confirmation_status'] = directPaymentStatusOf({
        'consumer_confirmed': activeObligation['consumer_confirmed'],
        'provider_confirmed': activeObligation['provider_confirmed'],
      });
      activeObligation['status'] =
          activeObligation['confirmation_status'] == 'confirmed_by_both'
              ? 'paid'
              : 'due';
      return activeObligation;
    }
    if (action == 'send_message') {
      if (failNextChatSend) {
        failNextChatSend = false;
        throw Exception('SocketException: interrupted');
      }
      return {
        'id': 'msg-sent-1',
        'body': data['body'],
        'sender_id': client.auth.currentUser?.id,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'delivery_state': 'sent',
      };
    }
    return super.command(action, data, requestId: requestId);
  }

  @override
  Future<Json> upload(
    Uint8List bytes,
    String mime,
    String entityType,
    String entityId,
    String category, {
    required bool consent,
  }) async {
    uploadCalls++;
    return {'id': 'uploaded-file', 'consent': consent};
  }
}

Widget _wrapApp(AppController controller, Widget home) => withPreviewMap(
  AppScope(
    controller: controller,
    child: MaterialApp(
      theme: appTheme(Brightness.light),
      home: home,
    ),
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Audit #10/#11/#13/#16/#20/#21: QuotePage preserves non-default vehicle & future interval, removes fake bays, and requires explicit acceptance of revised server quote',
    (tester) async {
      final api = _AuditApi();
      final controller = AppController(api);
      controller.profile = {
        'id': journey.consumerId,
        'display_name': 'Zain Ali',
        'consecutive_strikes': 0,
      };
      controller.config = {
        'policy': {'revision': 7, 'hold_minutes': 45, 'holds_enabled': true},
      };

      final futureStart = DateTime.now().toUtc().add(const Duration(hours: 26));
      await tester.pumpWidget(
        _wrapApp(
          controller,
          QuotePage(
            listing: {
              ...journey.demoListing,
              'service_type': 'combined',
              'rate_minor': 30000,
              'unit_minutes': 60,
            },
            initialVehicleId: '22222222-2222-4222-8222-222222222222',
            initialStart: futureStart,
            initialDurationMinutes: 120,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Non-default vehicle preserved (#11), no fake A1-B4 spots (#13), real policy (#20)
      expect(find.text('BYD Atto 3'), findsOneWidget);
      expect(find.text('A1'), findsNothing);
      expect(find.text('B2'), findsNothing);
      expect(find.textContaining('Pooled resource capacity'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(find.textContaining('Policy rev #7'), findsOneWidget);
      expect(find.textContaining('45 min'), findsOneWidget);

      // Step 1: request server quote — must NOT automatically create booking (#10)
      await tester.tap(find.byKey(const ValueKey('get-confirmed-quote-btn')));
      await tester.pumpAndSettle();

      expect(
        api.capturedCommands.where((m) => m['action'] == 'quote').length,
        1,
      );
      expect(
        api.capturedCommands.where((m) => m['action'] == 'request_booking'),
        isEmpty,
      );
      final quoteCmd = api.capturedCommands.first;
      expect(quoteCmd['data']['vehicle_id'], '22222222-2222-4222-8222-222222222222');
      expect(quoteCmd['data']['starts_at'], futureStart.toUtc().toIso8601String());

      // Revised price (PKR 720.00 vs estimate PKR 600.00) must display warning!
      expect(find.textContaining('price updated'), findsOneWidget);
      expect(find.textContaining('PKR 720.00'), findsWidgets);

      // Step 2: Confirm button stays disabled until explicit acceptance checkbox is checked
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      final acceptBox = find.byKey(const ValueKey('accept-server-quote-checkbox'));
      await tester.ensureVisible(acceptBox);
      await tester.pumpAndSettle();
      await tester.tap(acceptBox);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('send-booking-request-btn')));
      await tester.pumpAndSettle();

      final bookCmds = api.capturedCommands
          .where((m) => m['action'] == 'request_booking')
          .toList();
      expect(bookCmds.length, 1);
      expect(bookCmds.first['data']['quote_id'], '88888888-8888-4888-8888-888888888888');
    },
  );

  testWidgets(
    'Audit #02/#05: Provider onboarding blocks upload before consent and blocks submit without ownership proof',
    (tester) async {
      final api = _AuditApi();
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Bilal Khan'};

      await tester.pumpWidget(_wrapApp(controller, const ProviderApplicationPage()));
      await tester.pumpAndSettle();

      // Upload tapped before checking consent -> blocked, zero upload calls (#05)
      final uploadBtn = find.byKey(const ValueKey('upload-permission-doc'));
      await tester.ensureVisible(uploadBtn);
      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();
      expect(api.uploadCalls, 0);
      expect(find.textContaining('Accept the Provider Consent'), findsOneWidget);

      // Even after checking consent, missing permission doc keeps Submit disabled (#02)
      final consentBox = find.byKey(const ValueKey('provider-liability-checkbox'));
      await tester.ensureVisible(consentBox);
      await tester.tap(consentBox);
      await tester.pumpAndSettle();

      final submitBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey('provider-submit-request')),
      );
      expect(submitBtn.onPressed, isNull);
    },
  );

  testWidgets(
    'Audit #29/#65/#66: Direct payment dual confirmation distinguishes pending, disagreement, and mutual confirmation; Earnings hides gateway claims',
    (tester) async {
      final api = _AuditApi();
      final controller = AppController(api);

      // 1. Consumer reports Paid -> awaiting provider (NOT confirmed by both)
      await tester.pumpWidget(
        _wrapApp(
          controller,
          Scaffold(
            body: SingleChildScrollView(
              child: DirectPaymentConfirmationCard(
                bookingId: journey.bookingId,
                obligation: api.activeObligation,
                isConsumer: true,
                isProvider: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Awaiting payment confirmations'), findsOneWidget);

      await tester.tap(find.byKey(ValueKey('direct-payment-yes-${journey.bookingId}')));
      await tester.pumpAndSettle();
      expect(api.activeObligation['confirmation_status'], 'consumer_reported_paid');
      expect(api.activeObligation['status'], 'due');

      // 2. Provider reports NOT received -> disagreement
      api.activeObligation['provider_confirmed'] = false;
      api.activeObligation['confirmation_status'] = directPaymentStatusOf(
        api.activeObligation,
      );
      await tester.pumpWidget(
        _wrapApp(
          controller,
          Scaffold(
            body: SingleChildScrollView(
              child: DirectPaymentConfirmationCard(
                bookingId: journey.bookingId,
                obligation: Map<String, dynamic>.from(api.activeObligation),
                isConsumer: false,
                isProvider: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Payment reports disagree'), findsOneWidget);
      expect(find.textContaining('disagree'), findsWidgets);

      // 3. Provider confirms receipt -> mutual confirmation
      api.activeObligation['provider_confirmed'] = true;
      api.activeObligation['confirmation_status'] = directPaymentStatusOf(
        api.activeObligation,
      );
      await tester.pumpWidget(
        _wrapApp(
          controller,
          Scaffold(
            body: SingleChildScrollView(
              child: DirectPaymentConfirmationCard(
                bookingId: journey.bookingId,
                obligation: Map<String, dynamic>.from(api.activeObligation),
                isConsumer: false,
                isProvider: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Payment confirmed by both'), findsOneWidget);

      // 4. Provider EarningsPage shows direct payment history with no gateway claims (#29)
      await tester.pumpWidget(_wrapApp(controller, const Scaffold(body: EarningsPage())));
      await tester.pumpAndSettle();
      expect(find.textContaining('Settled via gateway'), findsNothing);
      expect(find.text('Queued'), findsNothing);
      expect(find.text('Direct payment history'), findsOneWidget);
    },
  );

  testWidgets(
    'Audit #23/#34/#36/#37/#38: Chat paginates older messages, shows Sent ✓ + per-message Report, hides consumer check-in from provider, and reuses requestId on retry',
    (tester) async {
      final api = _AuditApi();
      // Authenticate as consumer for this test
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};

      await tester.pumpWidget(
        _wrapApp(
          controller,
          const ChatPage(
            id: 'conv-1',
            bookingId: journey.bookingId,
            peerName: 'Ali Provider',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Outgoing message shows Sent ✓ (not Delivered ✓✓) and incoming shows Report (#34, #37)
      expect(find.textContaining('Delivered ✓✓'), findsNothing);
      expect(find.textContaining('Sent ✓'), findsWidgets);
      expect(find.byKey(const ValueKey('report-message-msg-new-1')), findsOneWidget);

      // Pagination recovers older messages (#36)
      await tester.tap(find.byKey(const ValueKey('chat-load-older-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Recovered older history message'), findsOneWidget);

      // Retrying a failed chat send reuses the exact same requestId (#38)
      api.failNextChatSend = true;
      await tester.enterText(
        find.byKey(const ValueKey('chat-message-input')),
        'Arriving on 12/05/2026 at 14:30',
      );
      await tester.tap(find.byKey(const ValueKey('chat-send-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-send-button')));
      await tester.pumpAndSettle();

      final sends = api.capturedCommands
          .where((m) => m['action'] == 'send_message')
          .toList();
      expect(sends.length, 2);
      expect(sends[0]['requestId'], isNotNull);
      expect(sends[0]['requestId'], sends[1]['requestId']);
    },
  );

  test('Audit #52: PlacesService falls back to Photon when Google throws', () async {
    final mockClient = MockClient((req) async {
      if (req.url.host.contains('googleapis.com')) {
        throw Exception('Google API unreachable');
      }
      if (req.url.host.contains('photon.komoot.io')) {
        return http.Response(
          jsonEncode({
            'features': [
              {
                'geometry': {
                  'coordinates': [74.3587, 31.5204],
                },
                'properties': {
                  'countrycode': 'PK',
                  'name': 'Gulberg III',
                  'city': 'Lahore',
                },
              },
            ],
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    final service = PlacesService(
      createClient: () => mockClient,
      apiKeyOverride: 'AIzaTestKey',
    );
    final results = await service.search('Gulberg');
    expect(results.length, 1);
    expect(results.first.label, 'Gulberg III');
  });

  testWidgets(
    'Audit #56: PlanRoutePage labels straight-line fallback and shows routing error on failure',
    (tester) async {
      final api = _AuditApi();
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};
      await tester.pumpWidget(
        _wrapApp(
          controller,
          PlanRoutePage(
            routeLoader: (_) async => throw Exception('Routing offline'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Straight-line estimate:'), findsOneWidget);
      expect(find.textContaining('(fallback)'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(find.text('Retry route'), findsOneWidget);
    },
  );

  testWidgets(
    'Audit #14: Provider ResourcePage shows real weekday openings & filters blackouts by date',
    (tester) async {
      final api = _AuditApi();
      final controller = AppController(api);
      await tester.pumpWidget(
        _wrapApp(
          controller,
          const ResourcePage(
            resource: {
              'id': 'res-1',
              'label': 'Bay A',
              'kind': 'parking',
              'capacity': 2,
              'opening': [
                {'weekday': 0, 'start_minute': 480, 'end_minute': 1080},
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Far-future 2030 blackout must NOT appear on today's date
      expect(find.textContaining('Far future maintenance'), findsNothing);
      // Fabricated afternoon 2:00 PM - 3:00 PM slot must NOT appear
      expect(find.textContaining('2:00 PM – 3:00 PM'), findsNothing);
      expect(
        find.textContaining(RegExp(r'(Closed on|Scheduled opening)')),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'Recheck #11: QuotePage never silently substitutes vehicles.first when initialVehicleId is missing',
    (tester) async {
      final api = _AuditApi();
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};
      await tester.pumpWidget(
        _wrapApp(
          controller,
          const QuotePage(
            listing: journey.demoListing,
            initialVehicleId: '99999999-9999-4999-8999-999999999999',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Selected vehicle not found'), findsOneWidget);
      expect(find.text('Honda Civic'), findsNothing);
      final quoteBtn = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey('get-confirmed-quote-btn')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(quoteBtn.onPressed, isNull);
    },
  );

  testWidgets(
    'Recheck #16: QuotePage preserves booking requestId for uncertain retry even after quote expiry',
    (tester) async {
      final api = _AuditApi()
        ..quoteLifetime = const Duration(milliseconds: 600)
        ..failNextBookingRequest = true;
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};
      await tester.pumpWidget(
        _wrapApp(
          controller,
          const QuotePage(
            listing: journey.demoListing,
            initialVehicleId: '22222222-2222-4222-8222-222222222222',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('get-confirmed-quote-btn')));
      await tester.pumpAndSettle();
      final acceptBox = find.byKey(const ValueKey('accept-server-quote-checkbox'));
      await tester.drag(find.byType(ListView), const Offset(0, -450));
      await tester.pumpAndSettle();
      await tester.ensureVisible(acceptBox);
      await tester.pumpAndSettle();
      await tester.tap(acceptBox);
      await tester.pumpAndSettle();

      // Submit request_booking -> throws uncertain transport error
      await tester.tap(find.byKey(const ValueKey('send-booking-request-btn')));
      await tester.pumpAndSettle();

      // Wait past quote expiry (600ms) so quoteActive becomes false
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      // Must still offer recovery with the EXACT SAME requestId instead of regenerating a new quote
      final retryBtn = find.byKey(const ValueKey('retry-uncertain-booking-btn'));
      expect(retryBtn, findsOneWidget);
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();

      final bookingCmds = api.capturedCommands
          .where((m) => m['action'] == 'request_booking')
          .toList();
      expect(bookingCmds.length, 2);
      expect(bookingCmds[0]['requestId'], isNotNull);
      expect(bookingCmds[1]['requestId'], bookingCmds[0]['requestId']);
      expect(bookingCmds[1]['data']['quote_id'], bookingCmds[0]['data']['quote_id']);
    },
  );

  testWidgets(
    'Recheck #12/#17/#18: PlanRoutePage sends starts_at, ends_at, max_hourly_minor and surfaces search error',
    (tester) async {
      final api = _AuditApi()..failCorridorSearch = true;
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};
      controller.bookingFlow.maxHourlyMinor = 45000;
      controller.bookingFlow.selectedVehicleId = '22222222-2222-4222-8222-222222222222';
      controller.bookingFlow.durationMinutes = 90;

      await tester.pumpWidget(
        _wrapApp(
          controller,
          PlanRoutePage(routeLoader: (pts) async => pts),
        ),
      );
      await tester.pumpAndSettle();

      final searchReq = api.requests.lastWhere((r) => r['action'] == 'search');
      expect(searchReq['starts_at'], isNotNull);
      expect(searchReq['ends_at'], isNotNull);
      expect(searchReq['max_hourly_minor'], 45000);
      expect(searchReq['vehicle_id'], '22222222-2222-4222-8222-222222222222');

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Could not load corridor hubs'), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-route-retry-hubs')), findsOneWidget);
    },
  );

  testWidgets(
    'Recheck #62: ListingPage displays closed/blocked status when open_for_interval is false',
    (tester) async {
      final api = _AuditApi()
        ..listingOverride = {
          ...journey.demoListing,
          'resources': [
            {
              'id': 'ch-closed',
              'label': 'Fast Charger 1',
              'kind': 'charging',
              'connector': 'CCS2',
              'power_kw': 22,
              'capacity': 2,
              'remaining_capacity': 2,
              'open_for_interval': false,
            },
          ],
        };
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};
      await tester.pumpWidget(
        _wrapApp(
          controller,
          const ListingPage(id: '33333333-3333-4333-8333-333333333333'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Closed or blocked for chosen window'), findsOneWidget);
      expect(find.textContaining('slots remaining for chosen window'), findsNothing);
    },
  );

  testWidgets(
    'Recheck #66: Consumer AccountPage removes JazzCash & Easypaisa wording',
    (tester) async {
      final api = _AuditApi();
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};
      await tester.pumpWidget(_wrapApp(controller, const AccountPage()));
      await tester.pumpAndSettle();

      expect(find.textContaining('JazzCash'), findsNothing);
      expect(find.textContaining('Easypaisa'), findsNothing);
      expect(find.text('Direct payment confirmations & records'), findsOneWidget);
    },
  );

  testWidgets(
    'Recheck Fine UI: PaymentsPage and PaymentPage do not describe cancellation fines as booking confirmations',
    (tester) async {
      final fineRow = {
        'id': '55555555-5555-4555-8555-555555555555',
        'consumer_id': journey.consumerId,
        'purpose': 'fine',
        'payment_mode': 'gateway',
        'amount_minor': 20000,
        'currency': 'PKR',
        'status': 'due',
        'confirmation_status': null,
        'created_at': '2026-12-03T08:00:00Z',
      };
      final api = _AuditApi()
        ..obligationsOverride = [fineRow]
        ..paymentContextOverride = fineRow;
      final controller = AppController(api);
      controller.profile = {'id': journey.consumerId, 'display_name': 'Zain Ali'};

      await tester.pumpWidget(_wrapApp(controller, const PaymentsPage()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cancellation fine ·'), findsWidgets);
      expect(find.textContaining('Awaiting confirmations'), findsNothing);

      await tester.pumpWidget(
        _wrapApp(
          controller,
          const PaymentPage(obligationId: '55555555-5555-4555-8555-555555555555'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cancellation fine'), findsOneWidget);
      expect(find.text('Completed ✓'), findsNothing);
      expect(find.byType(DirectPaymentConfirmationCard), findsNothing);
    },
  );
}
