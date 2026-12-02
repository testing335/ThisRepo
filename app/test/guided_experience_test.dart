import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/location.dart';
import 'package:park_n_charge/core/session.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/features/account.dart';
import 'package:park_n_charge/features/auth.dart';
import 'package:park_n_charge/features/bookings.dart';
import 'package:park_n_charge/features/plan_route.dart';
import 'package:park_n_charge/features/shell.dart';
import 'package:park_n_charge/main.dart';
import 'package:park_n_charge/shared/map_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'consumer_journey_test.dart' as journey;
import 'map_fixtures.dart';
import 'screen_test.dart' as fixtures;

class GuidedFlowApi extends journey.JourneyApi {
  bool emptySearch = false;
  bool chatClosed = false;
  final List<Json> chatMessages = [
    {
      'id': 'm1111111-1111-4111-8111-111111111111',
      'sender_id': journey.demoListing['owner_id'],
      'body': 'Gate 2 is open for your arrival.',
      'created_at': '2026-12-21T08:50:00Z',
    },
  ];

  static const secondHubId = '44444444-4444-4444-8444-444444444499';
  static final secondListing = <String, dynamic>{
    ...journey.demoListing,
    'id': secondHubId,
    'title': 'Liberty EV Courtyard',
    'address': 'Liberty Market, Gulberg III, Lahore',
    'latitude': 31.5112,
    'longitude': 74.3424,
    'rate_minor': 50000,
  };

  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    requests.add({'action': action, ...data});
    if (action == 'search') {
      return emptySearch ? <Json>[] : [journey.demoListing, secondListing];
    }
    if (action == 'listing' && data['id'] == secondHubId) {
      return secondListing;
    }
    if (action == 'provider_bookings') {
      return [journey.bookingFixture('pending')];
    }
    if (action == 'provider_listings') {
      return [
        {
          'id': journey.listingId,
          'active': true,
          'archived': false,
          'revisions': [journey.demoListing],
        },
      ];
    }
    if (action == 'earnings') {
      return {
        'gross_minor': 1580000,
        'fee_minor': 158000,
        'net_minor': 1422000,
        'settled_minor': 1422000,
        'entries': <Json>[],
        'settlements': <Json>[],
      };
    }
    if (action == 'messages') {
      if (chatClosed) {
        throw Exception('CHAT_CLOSED: This booking chat is closed.');
      }
      return chatMessages;
    }
    if (action == 'cases') return <Json>[];
    return super.read(action, data);
  }

  @override
  Future<dynamic> command(
    String action,
    Json data, {
    String? requestId,
  }) async {
    requests.add({'action': action, ...data, 'request_id': requestId});
    if (action == 'conversation') {
      return {
        'id': 't1111111-1111-4111-8111-111111111111',
        'booking_id': data['booking_id'],
      };
    }
    if (action == 'send_message') {
      if (chatClosed) {
        throw Exception('CHAT_CLOSED: This booking chat is closed.');
      }
      final msg = {
        'id': 'm2222222-2222-4222-8222-222222222222',
        'sender_id': journey.consumerId,
        'body': data['body'],
        'created_at': '2026-12-21T08:55:00Z',
      };
      chatMessages.add(msg);
      return msg;
    }
    if (action == 'save_preferences') return {'ok': true};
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
  double width = 390,
  Future<GeoPoint> Function()? gpsLoader,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = RoleController(api, fakeUserId: userId)
    ..profile = {
      'display_name': 'Faiqa Ahmed',
      'first_name': 'Faiqa',
      'city': 'Lahore',
      'consecutive_strikes': 0,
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
          builder: (context, _) => MaterialApp(
            locale: controller.locale,
            supportedLocales: const [Locale('en'), Locale('ur')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: appTheme(Brightness.light),
            darkTheme: appTheme(Brightness.dark),
            themeMode: controller.themeMode,
            home: home ??
                (controller.signedIn
                    ? Shell(gpsLoader: gpsLoader)
                    : const AuthPage()),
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
    'PDF Page 1 Auth screen & signed-in Page 2 Service Selection work end-to-end',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));

      await mountGuidedApp(tester, api, userId: null);
      expect(find.text("Log in to Park N' Charge"), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Min. 12 chars'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('auth-tab-signup')));
      await tester.pumpAndSettle();
      expect(find.text('Create consumer account'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      final signedInController = RoleController(api)
        ..profile = {
          'display_name': 'Faiqa Ahmed',
          'first_name': 'Faiqa',
          'city': 'Lahore',
          'restrictions': <Json>[],
        };
      addTearDown(signedInController.dispose);
      await tester.pumpWidget(
        withPreviewMap(ParkNCharge(controller: signedInController)),
      );
      await tester.pumpAndSettle();
      expect(find.text('What do you need today?'), findsOneWidget);
      expect(find.text('Parking'), findsOneWidget);
      expect(find.text('Charging'), findsOneWidget);
      expect(find.text('Parking + Charging'), findsOneWidget);
    },
  );

  testWidgets(
    'Consumer PDF flow: Service -> Location (MapLibre) -> Available Resources -> Listing -> Request Slot',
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

      // Page 2: Tap Parking + Charging
      await tester.tap(find.byKey(const ValueKey('service-combined')));
      await tester.pumpAndSettle();

      // Page 3: Enter your location with MapLibre map
      expect(find.text('Enter your location'), findsOneWidget);
      expect(find.byType(PncMap), findsOneWidget);
      expect(find.textContaining('MapLibre'), findsOneWidget);

      // Denied GPS shows recoverable notice while keeping manual entry
      await tester.tap(find.byKey(const ValueKey('gps-allow-button')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Location permission was declined'),
        findsOneWidget,
      );

      // Advance to Page 5: Available resources
      await tester.tap(find.byKey(const ValueKey('show-available-resources')));
      await tester.pumpAndSettle();
      expect(find.text('Gulberg courtyard'), findsOneWidget);
      expect(find.text('Approved'), findsWidgets);

      // Open Page 5: Resource Selection
      await tester.tap(find.text('Gulberg courtyard'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listing-continue-btn')), findsOneWidget);

      // Continue to Page 6: Request your slot
      await tester.tap(find.byKey(const ValueKey('listing-continue-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Request your slot'), findsOneWidget);
      expect(find.text('Get confirmed quote'), findsOneWidget);
    },
  );

  testWidgets(
    'Confirmed reservation opens chat with Privacy guard (FR-50); 3-pill menu exposes Profile, Settings, Vehicles & Provider switch',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));
      api.bookingStatus = 'pending';

      final controller = await mountGuidedApp(
        tester,
        api,
        home: const BookingPage(id: journey.bookingId),
      );

      // Pending -> Confirmed auto-opens chat (Page 7)
      api.bookingStatus = 'confirmed';
      controller.changed();
      await tester.pumpAndSettle();

      expect(find.text('Gate 2 is open for your arrival.'), findsOneWidget);
      expect(find.textContaining('Privacy guard (FR-50)'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('chat-message-input')),
        'On my way now',
      );
      await tester.tap(find.byKey(const ValueKey('chat-send-button')));
      await tester.pumpAndSettle();
      expect(find.text('On my way now'), findsOneWidget);

      // Mount full Shell as approved provider & verify 3-pill right menu + Settings Light/Dark/System
      await tester.pumpWidget(const SizedBox());
      final c2 = await mountGuidedApp(
        tester,
        api,
        isProvider: true,
        isAdmin: false,
      );
      await tester.tap(find.byKey(const ValueKey('top-right-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pnc-menu-drawer')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('drawer-workspace-provider')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('drawer-workspace-admin')),
        findsNothing,
      );

      // Open Settings from drawer and switch theme to Light
      await tester.tap(find.byKey(const ValueKey('drawer-settings')));
      await tester.pumpAndSettle();
      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(find.text('Booking & payment updates'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('theme-light')));
      await tester.pumpAndSettle();
      expect(c2.themeMode, ThemeMode.light);

      // Verify Profile & Vehicles screens render cleanly
      await tester.pumpWidget(const SizedBox());
      await mountGuidedApp(tester, api, home: const VehiclesPage());
      expect(find.text('My vehicles'), findsOneWidget);
      expect(find.text('BYD Atto 3'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('+ Add vehicle'), findsOneWidget);
    },
  );

  testWidgets(
    'Updated 11-screen flow: Location screen opens Plan a route (Page 4/11), switches stops on blue MapLibre route, and continues to Listing',
    (tester) async {
      final api = (await tester.runAsync(() async => GuidedFlowApi()))!;
      addTearDown(() => tester.runAsync(api.client.dispose));

      await mountGuidedApp(tester, api);

      // Page 2 -> Page 3
      await tester.tap(find.byKey(const ValueKey('service-combined')));
      await tester.pumpAndSettle();
      expect(find.text('Plan a route?'), findsOneWidget);
      expect(find.text('Plan →'), findsOneWidget);

      // Tap Plan a route? -> Page 4 / 11
      await tester.tap(find.byKey(const ValueKey('plan-route-card')));
      await tester.pumpAndSettle();
      expect(find.text('Plan a route'), findsOneWidget);
      expect(
        find.text('Current location → Service → Destination'),
        findsOneWidget,
      );
      expect(find.textContaining('Straight-line estimate:'), findsOneWidget);
      expect(find.text('Stop added ✓'), findsOneWidget);
      expect(find.text('CHARGERS ALONG YOUR ROUTE'), findsOneWidget);
      expect(find.byType(PncMap), findsOneWidget);

      // Tap second corridor hub -> updates route stop & sticky CTA
      final secondCard =
          find.byKey(const ValueKey('corridor-hub-${GuidedFlowApi.secondHubId}'));
      await tester.ensureVisible(secondCard);
      await tester.tap(secondCard);
      await tester.pumpAndSettle();
      expect(
        find.text('Select Liberty EV Courtyard & continue'),
        findsOneWidget,
      );

      // Continue straight to Page 6 / 11 (Resource Selection)
      await tester.tap(find.byKey(const ValueKey('plan-route-continue')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listing-continue-btn')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Also verify PlanRoutePage renders cleanly at 320px width
      await tester.pumpWidget(const SizedBox());
      await mountGuidedApp(
        tester,
        api,
        width: 320,
        home: PlanRoutePage(
          routeLoader: (pts) async => pts,
        ),
      );
      expect(find.text('Plan a route'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
