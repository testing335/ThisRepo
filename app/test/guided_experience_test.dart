import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/location.dart';
import 'package:park_n_charge/core/session.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/features/auth.dart';
import 'package:park_n_charge/features/bookings.dart';
import 'package:park_n_charge/features/guided_booking.dart';
import 'package:park_n_charge/features/shell.dart';
import 'package:park_n_charge/main.dart';
import 'package:park_n_charge/shared/map_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'consumer_journey_test.dart' as journey;
import 'map_fixtures.dart';
import 'screen_test.dart' as fixtures;

class GuidedFlowApi extends journey.JourneyApi {
  bool emptySearch = false;
  bool returnExpiredQuote = false;
  bool chatClosed = false;
  int quoteCalls = 0;
  int quoteAmountMinor = 85000; // Deliberately differs from naive estimate to prove server quote is displayed!
  final List<Json> chatMessages = [
    {
      'id': 'm1111111-1111-4111-8111-111111111111',
      'sender_id': journey.demoListing['owner_id'],
      'body': 'Gate 2 is open for your arrival.',
      'created_at': '2026-12-21T08:50:00Z',
    },
  ];

  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    requests.add({'action': action, ...data});
    if (action == 'search') {
      return emptySearch ? <Json>[] : [journey.demoListing];
    }
    if (action == 'messages') {
      if (chatClosed) {
        throw Exception(
          'CHAT_CLOSED: This booking chat is no longer accessible. Report an issue from booking history if needed.',
        );
      }
      return chatMessages;
    }
    if (action == 'cases') return <Json>[];
    if (action == 'case') {
      return {
        'id': 'c1111111-1111-4111-8111-111111111111',
        'status': 'open',
        'category': 'Access issue',
        'explanation': 'Gate code changed after arrival.',
        'created_at': '2026-12-21T12:00:00Z',
        'events': <Json>[],
        'files': <Json>[],
      };
    }
    return super.read(action, data);
  }

  @override
  Future<dynamic> command(
    String action,
    Json data, {
    String? requestId,
  }) async {
    if (action == 'quote') {
      requests.add({'action': action, ...data, 'request_id': requestId});
      quoteCalls++;
      return {
        ...journey.quoteFixture(
          expired: returnExpiredQuote,
          amount: quoteAmountMinor,
        ),
        'starts_at': data['starts_at'],
        'ends_at': data['ends_at'],
      };
    }
    if (action == 'conversation') {
      requests.add({'action': action, ...data, 'request_id': requestId});
      if (bookingStatus == 'pending') {
        throw Exception(
          'CHAT_NOT_ACTIVE: Booking chat opens after provider approval.',
        );
      }
      if (chatClosed || !bookingAllowsChat(bookingStatus)) {
        throw Exception(
          'CHAT_CLOSED: This booking chat is closed. Report an issue from booking history if needed.',
        );
      }
      return {
        'id': 't1111111-1111-4111-8111-111111111111',
        'booking_id': data['booking_id'],
      };
    }
    if (action == 'send_message') {
      requests.add({'action': action, ...data, 'request_id': requestId});
      if (chatClosed) {
        throw Exception(
          'CHAT_CLOSED: This booking chat is closed. Report an issue from booking history if needed.',
        );
      }
      final msg = {
        'id': 'm2222222-2222-4222-8222-222222222222',
        'sender_id': journey.consumerId,
        'body': data['body'],
        'created_at': '2026-12-21T08:55:00Z',
        'delivery_state': 'sent',
      };
      chatMessages.add(msg);
      return msg;
    }
    if (action == 'report') {
      requests.add({'action': action, ...data, 'request_id': requestId});
      return {'id': 'c1111111-1111-4111-8111-111111111111', 'status': 'open'};
    }
    return super.command(action, data, requestId: requestId);
  }
}

class RoleController extends AppController {
  final String? fakeUserId;
  RoleController(super.api, {this.fakeUserId = journey.consumerId});
  @override
  String? get userId => fakeUserId;
}

Future<RoleController> mountGuidedApp(
  WidgetTester tester,
  GuidedFlowApi api, {
  Widget? home,
  String? userId = journey.consumerId,
  bool isProvider = false,
  bool isAdmin = false,
  bool forceUnavailableMap = false,
  bool disableAnimations = false,
  double width = 360,
  double scale = 1.0,
  String initialLanguage = 'en',
  Future<GeoPoint> Function()? gpsLoader,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = RoleController(api, fakeUserId: userId)
    ..applyLanguage(initialLanguage)
    ..profile = {
      'display_name': 'Musa Ali',
      'city': 'Lahore',
      'is_admin': isAdmin,
      'provider_application':
          isProvider ? {'status': 'approved'} : <String, dynamic>{},
      'restrictions': <Json>[],
    };
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    withPreviewMap(
      AppScope(
        controller: controller,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) => MediaQuery(
            data: MediaQueryData(
              size: Size(width, 844),
              textScaler: TextScaler.linear(scale),
              disableAnimations: disableAnimations,
            ),
            child: MaterialApp(
              locale: controller.locale,
              supportedLocales: const [Locale('en'), Locale('ur')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: appTheme(Brightness.light),
              darkTheme: appTheme(Brightness.dark),
              home:
                  home ??
                  (controller.signedIn
                      ? Shell(
                          gpsLoader: gpsLoader,
                          routePreviewLoader: (o, d) async => [o, d],
                        )
                      : const AuthPage()),
            ),
          ),
        ),
      ),
      forceUnavailable: forceUnavailableMap,
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(fixtures.loadCaptureFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Signed-out users see minimal sign-in with create account & recovery; signed-in users go straight to service selection',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));

      // Signed-out first launch
      await mountGuidedApp(tester, api, userId: null);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Create an account'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);

      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
      expect(
        find.text(
          'At least 9 characters · letters, numbers & special character',
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('Reset your password'), findsOneWidget);

      // Returning user with valid session goes straight to service selection
      await tester.pumpWidget(const SizedBox());
      final signedInController = RoleController(api)
        ..profile = {
          'display_name': 'Musa Ali',
          'city': 'Lahore',
          'restrictions': <Json>[],
        };
      addTearDown(signedInController.dispose);
      await tester.pumpWidget(
        withPreviewMap(ParkNCharge(controller: signedInController)),
      );
      await tester.pumpAndSettle();
      expect(find.text('What’re you looking for?'), findsOneWidget);
      expect(find.text('Parking'), findsOneWidget);
      expect(find.text('Charging'), findsOneWidget);
      expect(find.text('Parking + Charging'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
    },
  );

  testWidgets(
    'Eng | اردو stays top-left and menu stays top-right across all steps in English and Urdu RTL, and persists across sessions',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));

      void expectTopChromePinned() {
        final pillRect = tester.getRect(
          find.byKey(const ValueKey('language-pill')),
        );
        final menuRect = tester.getRect(
          find.byKey(const ValueKey('top-right-menu')),
        );
        expect(pillRect.left, lessThan(40));
        expect(menuRect.right, greaterThanOrEqualTo(300));
        expect(pillRect.left, lessThan(menuRect.left));
      }

      // Narrow 320px phone width!
      final controller = await mountGuidedApp(
        tester,
        api,
        width: 320,
        disableAnimations: true,
      );
      expectTopChromePinned();
      expect(find.text('What’re you looking for?'), findsOneWidget);

      // Switch to Urdu -> immediate RTL update & persisted
      await tester.tap(find.byKey(const ValueKey('lang-ur')));
      await tester.pumpAndSettle();
      expect(controller.isUrdu, isTrue);
      expect(find.text('آپ کیا تلاش کر رہے ہیں؟'), findsOneWidget);
      expect(find.text('پارکنگ'), findsOneWidget);
      expect(find.text('چارجنگ'), findsOneWidget);
      expect(find.text('پارکنگ + چارجنگ'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('آپ کیا تلاش کر رہے ہیں؟'))),
        TextDirection.rtl,
      );
      expectTopChromePinned();

      // Persistence check
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppController.languagePrefKey), 'ur');

      // Step 2: Select Parking + Charging -> auto-advances to Route step
      await tester.tap(find.byKey(const ValueKey('service-choice-combined')));
      await tester.pumpAndSettle();
      expect(find.text('آپ کہاں جا رہے ہیں؟'), findsOneWidget);
      expectTopChromePinned();

      // Select origin & destination manually
      await tester.tap(find.byKey(const ValueKey('route-origin-field')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('DHA Phase 5'));
      await tester.tap(find.text('DHA Phase 5'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('route-destination-field')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Gulberg III'));
      await tester.tap(find.text('Gulberg III'));
      await tester.pumpAndSettle();

      // Step 3: Show route -> Map step in Urdu RTL with pinned top chrome
      await tester.tap(find.byKey(const ValueKey('show-route-button')));
      await tester.pumpAndSettle();
      expect(find.byType(PncMap), findsOneWidget);
      expectTopChromePinned();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Route step handles denied GPS, keeps manual entry, enables Show route only when valid, and preserves locations when going back',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));

      await mountGuidedApp(
        tester,
        api,
        gpsLoader: () async => throw const FormatException(
          'Location permission was declined. Choose a location manually.',
        ),
      );

      // Select Charging -> advances automatically
      await tester.tap(find.byKey(const ValueKey('service-choice-charging')));
      await tester.pumpAndSettle();
      expect(find.text('Where are you headed?'), findsOneWidget);

      // Show route is disabled initially
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('show-route-button')),
            )
            .onPressed,
        isNull,
      );

      // Tap Use GPS -> denied permission shows recoverable notice
      await tester.tap(find.byKey(const ValueKey('route-use-gps')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Location permission was declined'),
        findsOneWidget,
      );

      // Manual entry still works cleanly
      await tester.enterText(
        find.byKey(const ValueKey('route-origin-field')),
        '31.5204, 74.3587',
      );
      await tester.pumpAndSettle();
      // Still disabled until destination is valid
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('show-route-button')),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const ValueKey('route-destination-field')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Gulberg III'));
      await tester.tap(find.text('Gulberg III'));
      await tester.pumpAndSettle();

      // Now Show route is enabled!
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('show-route-button')),
            )
            .onPressed,
        isNotNull,
      );

      // Go back to change service -> pick Parking + Charging -> locations preserved!
      final backToService = find.byKey(const ValueKey('route-back-to-service'));
      await tester.ensureVisible(backToService);
      await tester.pumpAndSettle();
      await tester.tap(backToService);
      await tester.pumpAndSettle();
      expect(find.text('What’re you looking for?'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('service-choice-combined')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('route-origin-field')))
            .controller!
            .text,
        '31.5204, 74.3587',
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('route-destination-field')),
            )
            .controller!
            .text,
        'Gulberg III',
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('show-route-button')),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'Map marker opens iOS bottom sheet with connector details, snapping duration slider, server quote, expired quote recovery, and booking request',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));

      final controller = await mountGuidedApp(tester, api, width: 390);
      controller.updateBookingFlow(() {
        controller.bookingFlow.serviceType = 'combined';
        controller.bookingFlow.origin = lahorePlaces.last;
        controller.bookingFlow.destination = lahorePlaces.first;
        controller.bookingFlow.step = BookingStep.map;
      });
      await tester.pumpAndSettle();

      // Google Maps attribution and marker are visible
      expect(find.byType(PncMap), findsOneWidget);
      expect(find.textContaining('Google'), findsOneWidget);
      final pinFinder = find.byKey(const ValueKey('map-pin-${journey.listingId}'));
      expect(pinFinder, findsOneWidget);

      // Tap marker -> iOS bottom sheet opens while map stays visible behind it
      await tester.tap(pinFinder);
      await tester.pumpAndSettle();
      expect(find.byType(PncMap), findsOneWidget);
      expect(find.text('Gulberg courtyard'), findsOneWidget);
      expect(find.text('Available'), findsOneWidget);
      expect(find.textContaining('Type 2 · 7.4 kW'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('sheet-duration-label')))
            .data,
        '1 hr',
      );

      // Drag/update duration slider in 30-minute intervals (step 3 = 1h 30m)
      final slider = tester.widget<CupertinoSlider>(
        find.byKey(const ValueKey('duration-slider')),
      );
      expect(slider.divisions, 11); // 1..12 increments of 30 min (30 min..6 hrs)
      slider.onChanged!(3.0);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('sheet-duration-label')))
            .data,
        '1h 30m',
      );

      // First quote expires -> verify expired quote recovery
      api.returnExpiredQuote = true;
      await tester.ensureVisible(find.byKey(const ValueKey('sheet-get-quote')));
      await tester.tap(find.byKey(const ValueKey('sheet-get-quote')));
      await tester.pumpAndSettle();
      expect(find.textContaining('This quote has expired'), findsOneWidget);
      expect(find.text('Refresh quote'), findsOneWidget);
      expect(find.byKey(const ValueKey('sheet-submit-booking')), findsNothing);

      // Refresh quote -> displays authoritative server quote (PKR 850.00)
      api.returnExpiredQuote = false;
      await tester.ensureVisible(find.byKey(const ValueKey('sheet-get-quote')));
      await tester.tap(find.byKey(const ValueKey('sheet-get-quote')));
      await tester.pumpAndSettle();
      expect(find.text(money(85000)), findsOneWidget);
      expect(find.text('Server quote'), findsOneWidget);

      // Accept quote & submit booking -> sends quote_id only, lands on Awaiting provider approval
      final checkbox = find.byKey(const ValueKey('sheet-accept-quote'));
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('sheet-submit-booking'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      final bookingReq =
          api.requests.where((r) => r['action'] == 'request_booking').single;
      expect(bookingReq['quote_id'], journey.quoteFixture()['id']);
      expect(bookingReq.containsKey('amount_minor'), isFalse);
      expect(find.text('Awaiting provider approval'), findsWidgets);
    },
  );

  testWidgets(
    'Empty results and unavailable maps both offer clear recovery while keeping spots bookable',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));
      api.emptySearch = true;

      final controller = await mountGuidedApp(tester, api);
      controller.updateBookingFlow(() {
        controller.bookingFlow.serviceType = 'parking';
        controller.bookingFlow.origin = lahorePlaces.last;
        controller.bookingFlow.destination = lahorePlaces.first;
        controller.bookingFlow.step = BookingStep.map;
      });
      await tester.pumpAndSettle();
      expect(find.text('No spaces found on this route'), findsOneWidget);
      expect(find.byKey(const ValueKey('widen-search-button')), findsOneWidget);

      // Unavailable map recovery still lets user select and open spot sheet
      api.emptySearch = false;
      await tester.pumpWidget(const SizedBox());
      final c2 = await mountGuidedApp(
        tester,
        api,
        forceUnavailableMap: true,
      );
      c2.updateBookingFlow(() {
        c2.bookingFlow.serviceType = 'combined';
        c2.bookingFlow.origin = lahorePlaces.last;
        c2.bookingFlow.destination = lahorePlaces.first;
        c2.bookingFlow.step = BookingStep.map;
      });
      await tester.pumpAndSettle();
      expect(find.text('Google Maps is unavailable right now'), findsOneWidget);
      expect(find.text('Retry map'), findsOneWidget);
      final chip = find.byKey(const ValueKey('spot-chip-${journey.listingId}'));
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.text('Gulberg courtyard'), findsWidgets);
      expect(find.byKey(const ValueKey('duration-slider')), findsOneWidget);
    },
  );

  testWidgets(
    'Confirmed reservation transitions into temporary chat; closed booking revokes chat and keeps Profile -> Booking history -> Report an issue',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));
      api.bookingStatus = 'pending';

      final controller = await mountGuidedApp(
        tester,
        api,
        home: const BookingPage(id: journey.bookingId),
      );

      // Pending booking shows Awaiting provider approval and no chat button
      expect(find.text('Awaiting provider approval'), findsWidgets);
      expect(find.byKey(const ValueKey('open-booking-chat-button')), findsNothing);

      // Provider approves -> status changes to confirmed -> automatically transitions to private booking chat!
      api.bookingStatus = 'confirmed';
      controller.changed();
      await tester.pumpAndSettle();

      expect(find.text('Gate 2 is open for your arrival.'), findsOneWidget);
      expect(find.textContaining('Private temporary chat'), findsOneWidget);

      // Send a message while confirmed
      await tester.enterText(
        find.byKey(const ValueKey('chat-message-input')),
        'On my way now',
      );
      await tester.tap(find.byKey(const ValueKey('chat-send-button')));
      await tester.pumpAndSettle();
      expect(find.text('On my way now'), findsOneWidget);

      // Booking closes on server -> chat immediately locks on refresh!
      api.bookingStatus = 'completed';
      api.chatClosed = true;
      controller.changed();
      await tester.pumpAndSettle();
      expect(find.text('Booking chat closed'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-message-input')), findsNothing);
      expect(find.text('Report an issue'), findsOneWidget);

      // Verify Profile -> Booking history -> Report an issue path from Drawer
      await tester.pumpWidget(const SizedBox());
      await mountGuidedApp(tester, api, isProvider: true, isAdmin: false);
      await tester.tap(find.byKey(const ValueKey('top-right-menu')));
      await tester.pumpAndSettle();
      // Provider sees Provider workspace, not Admin workspace
      expect(find.byKey(const ValueKey('drawer-workspace-provider')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-workspace-admin')), findsNothing);

      // Open Profile setup -> Booking history -> Booking -> Report an issue
      await tester.tap(find.byKey(const ValueKey('drawer-profile')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Booking history'));
      await tester.tap(find.text('Booking history'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gulberg courtyard').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('open-booking-chat-button')), findsNothing);
      await tester.ensureVisible(find.text('Report an issue'));
      expect(find.text('Report an issue'), findsOneWidget);
    },
  );
}
