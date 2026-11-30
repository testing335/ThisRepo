import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/session.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/features/booking_request.dart';
import 'package:park_n_charge/features/bookings.dart';
import 'package:park_n_charge/features/explore.dart';
import 'package:park_n_charge/features/shell.dart';
import 'package:park_n_charge/shared/consumer.dart';
import 'package:park_n_charge/shared/map_view.dart';

import 'map_fixtures.dart';
import 'screen_test.dart' as fixtures;

// Isolated transport fixtures; no accounts or records are created on the server.
const consumerId = '11111111-1111-4111-8111-111111111111';
const bookingId = '22222222-2222-4222-8222-222222222222';
const vehicleId = '33333333-3333-4333-8333-333333333333';
const listingId = '44444444-4444-4444-8444-444444444444';
const demoListing = <String, dynamic>{
  'id': listingId,
  'owner_id': '55555555-5555-4555-8555-555555555555',
  'revision_id': '66666666-6666-4666-8666-666666666666',
  'title': 'Gulberg courtyard',
  'provider_name': 'Ayesha Khan',
  'address': 'Gulberg III, Lahore',
  'description': 'A gated parking space with a compatible home EV charger.',
  'latitude': 31.5100,
  'longitude': 74.3450,
  'service_type': 'combined',
  'rate_minor': 40000,
  'unit_minutes': 60,
  'vehicle_types': ['car'],
  'rating': 4.8,
  'review_count': 24,
  'distance_km': 1.2,
  'available': true,
  'saved': false,
  'resources': [
    {
      'kind': 'charging',
      'label': 'Home charger',
      'connector': 'Type 2',
      'power_kw': 7.4,
      'capacity': 2,
      'opening': [
        {'weekday': 1, 'start_minute': 480, 'end_minute': 1320},
      ],
    },
  ],
  'photos': [
    {
      'id': '77777777-7777-4777-8777-777777777777',
      'mime_type': 'image/jpeg',
      'scan_status': 'clean',
    },
  ],
};
const demoVehicle = <String, dynamic>{
  'id': vehicleId,
  'label': 'BYD Atto 3',
  'category': 'car',
  'electric': true,
  'connector': 'Type 2',
};

Json quoteFixture({bool expired = false, int amount = 80000}) => {
  'id': '88888888-8888-4888-8888-888888888888',
  'starts_at': '2026-12-21T09:00:00Z',
  'ends_at': '2026-12-21T11:00:00Z',
  'amount_minor': amount,
  'expires_at': DateTime.now()
      .toUtc()
      .add(Duration(minutes: expired ? -1 : 2))
      .toIso8601String(),
  'snapshot': {
    'listing': demoListing,
    'vehicle': demoVehicle,
    'policy': {
      'revision': 1,
      'cancellation_fine_minor': 20000,
      'holds_enabled': true,
      'hold_minutes': 30,
    },
  },
};

Json bookingFixture(String status) => {
  'id': bookingId,
  'consumer_id': consumerId,
  'provider_id': demoListing['owner_id'],
  'provider_name': 'Ayesha Khan',
  'consumer_name': 'Musa Ali',
  'status': status,
  'chat_open': bookingAllowsChat(status),
  'hold_enabled': true,
  'amount_minor': 80000,
  'starts_at': '2026-12-21T09:00:00Z',
  'ends_at': '2026-12-21T11:00:00Z',
  'expires_at': '2026-12-20T09:30:00Z',
  'snapshot': quoteFixture()['snapshot'],
  'events': <Json>[],
};

class JourneyApi extends fixtures.ScreenApi {
  static late Uint8List fixturePhoto;
  String bookingStatus = 'pending';
  bool delayRequest = false;
  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    requests.add({'action': action, ...data});
    return switch (action) {
      'search' || 'favourites' => [demoListing],
      'listing' => demoListing,
      'vehicles' => [demoVehicle],
      'bookings' => [
        bookingFixture('confirmed'),
        {
          ...bookingFixture('pending'),
          'id': '99999999-9999-4999-8999-999999999999',
        },
      ],
      'booking' => bookingFixture(bookingStatus),
      _ => <Json>[],
    };
  }

  @override
  Future<Json> edge(String function, Json data) async {
    if (function == 'files') {
      return {'url': 'https://fixture.invalid/storage/v1/demo.jpg'};
    }
    return super.edge(function, data);
  }

  @override
  Future<Uint8List> downloadEvidence(Uri uri) async => fixturePhoto;
  @override
  Future<dynamic> command(
    String action,
    Json data, {
    String? requestId,
  }) async {
    requests.add({'action': action, ...data, 'request_id': requestId});
    if (action == 'quote') {
      return {
        ...quoteFixture(),
        'starts_at': data['starts_at'],
        'ends_at': data['ends_at'],
      };
    }
    if (action == 'request_booking') {
      if (delayRequest) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      return bookingFixture('pending');
    }
    if (action == 'favourite') return {'id': data['id'], 'saved': data['saved']};
    throw StateError('Unexpected command $action');
  }
}

class JourneyController extends AppController {
  JourneyController(super.api);
  @override
  String? get userId => consumerId;
}

Future<JourneyApi> journeyApi(WidgetTester tester) async {
  final api = (await tester.runAsync(() async => JourneyApi()))!;
  addTearDown(() => tester.runAsync(api.client.dispose));
  return api;
}

Future<GlobalKey> mountJourney(
  WidgetTester tester,
  Widget page,
  JourneyApi api, {
  Brightness brightness = Brightness.light,
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = JourneyController(api)
    ..profile = {
      'display_name': 'Musa Ali',
      'city': 'Lahore',
      'restrictions': <Json>[],
    };
  addTearDown(controller.dispose);
  final boundary = GlobalKey();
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
            theme: appTheme(brightness),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 844),
                textScaler: TextScaler.linear(scale),
              ),
              child: RepaintBoundary(key: boundary, child: page),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => precacheImage(
      MemoryImage(JourneyApi.fixturePhoto),
      boundary.currentContext!,
    ),
  );
  await tester.pumpAndSettle();
  return boundary;
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (Platform.environment['PNC_CAPTURE_SCREENS'] != 'yes') return;
  await tester.runAsync(() async {
    final image = await (key.currentContext!.findRenderObject()!
            as RenderRepaintBoundary)
        .toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('test-output').create(recursive: true);
    await File('test-output/$name.png').writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> acceptQuote(WidgetTester tester) async {
  final checkbox = find.byType(Checkbox);
  await Scrollable.ensureVisible(tester.element(checkbox), alignment: 0.5);
  await tester.pumpAndSettle();
  expect(checkbox.hitTestable(), findsOneWidget);
  await tester.tap(checkbox);
  await tester.pumpAndSettle();
  expect(tester.widget<Checkbox>(checkbox).value, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await fixtures.loadCaptureFonts();
    final bytes = await rootBundle.load('assets/parking-charging-hero.jpg');
    JourneyApi.fixturePhoto = bytes.buffer.asUint8List(
      bytes.offsetInBytes,
      bytes.lengthInBytes,
    );
  });
  for (final brightness in Brightness.values) {
    for (final name in [
      'service-shell',
      'listing-combined',
      'choose-slot',
      'review-booking',
      'request-pending',
      'booking-confirmed',
      'bookings-populated',
    ]) {
      testWidgets(
        '$name in ${brightness.name} is readable and handles 200% text',
        (tester) async {
          final api = await journeyApi(tester);
          Widget page() => switch (name) {
            'service-shell' => const Shell(),
            'bookings-populated' => Scaffold(
              appBar: AppBar(title: const Text('Booking history')),
              body: const BookingsPage(),
            ),
            'listing-combined' => const ListingPage(id: listingId),
            'choose-slot' => const QuotePage(listing: demoListing),
            'review-booking' => BookingReviewPage(quote: quoteFixture()),
            _ => const BookingPage(id: bookingId),
          };
          if (name == 'booking-confirmed') api.bookingStatus = 'confirmed';
          final key = await mountJourney(
            tester,
            page(),
            api,
            brightness: brightness,
          );
          if (find.byType(ConsumerFooter).evaluate().isNotEmpty) {
            expect(tester.getSize(find.byType(ConsumerFooter)).height, lessThan(180));
            expect(tester.getSize(find.byType(Scrollable).first).height, greaterThan(300));
          }
          expect(tester.takeException(), isNull);
          await capture(tester, key, '$name-${brightness.name}');
          await tester.pumpWidget(const SizedBox());
          await mountJourney(
            tester,
            page(),
            api,
            brightness: brightness,
            width: 320,
            scale: 2,
          );
          if (find.byType(ConsumerFooter).evaluate().isNotEmpty) {
            expect(tester.getSize(find.byType(ConsumerFooter)).height, lessThan(240));
            expect(tester.getSize(find.byType(Scrollable).first).height, greaterThan(300));
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
  testWidgets('Review sends the server quote ID only after consent', (
    tester,
  ) async {
    final api = await journeyApi(tester);
    await mountJourney(
      tester,
      BookingReviewPage(quote: quoteFixture(amount: 99900)),
      api,
    );
    expect(find.text(money(99900)), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Send booking request');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await acceptQuote(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final request = api.requests.where((r) => r['action'] == 'request_booking').single;
    expect(request['quote_id'], quoteFixture()['id']);
    expect(request.containsKey('amount_minor'), isFalse);
    expect(find.text('Awaiting provider approval'), findsWidgets);
  });
  testWidgets('Expired quote cannot submit even after consent', (tester) async {
    final api = await journeyApi(tester);
    await mountJourney(
      tester,
      BookingReviewPage(quote: quoteFixture(expired: true)),
      api,
    );
    await acceptQuote(tester);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Send booking request'),
          )
          .onPressed,
      isNull,
    );
    expect(api.requests.where((r) => r['action'] == 'request_booking'), isEmpty);
    expect(find.textContaining('This quote has expired'), findsOneWidget);
  });
  testWidgets('Repeated taps create only one booking command', (tester) async {
    final api = await journeyApi(tester);
    api.delayRequest = true;
    await mountJourney(tester, BookingReviewPage(quote: quoteFixture()), api);
    await acceptQuote(tester);
    final button = find.widgetWithText(FilledButton, 'Send booking request');
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(api.requests.where((r) => r['action'] == 'request_booking'), hasLength(1));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(api.requests.where((r) => r['action'] == 'request_booking'), hasLength(1));
  });
  testWidgets('Default one-hour slot gets a server quote before review', (
    tester,
  ) async {
    final api = await journeyApi(tester);
    await mountJourney(tester, const QuotePage(listing: demoListing), api);
    final next = find.widgetWithText(FilledButton, 'Check availability & review');
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    final vehicleField = find.byType(DropdownButtonFormField<String>);
    await Scrollable.ensureVisible(tester.element(vehicleField), alignment: 0.5);
    await tester.pumpAndSettle();
    expect(vehicleField.hitTestable(), findsOneWidget);
    await tester.tap(vehicleField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('BYD Atto 3 · car').last);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
    final request = api.requests.where((r) => r['action'] == 'quote').single;
    expect(request['listing_id'], listingId);
    expect(request['vehicle_id'], vehicleId);
    final quotedStart = DateTime.parse('${request['starts_at']}');
    final quotedEnd = DateTime.parse('${request['ends_at']}');
    expect(quotedEnd.difference(quotedStart), const Duration(hours: 1));
    expect(quotedStart.second, 0);
    expect(quotedStart.millisecond, 0);
    expect(quotedStart.microsecond, 0);
    expect(find.text('Review your booking'), findsOneWidget);
    expect(api.requests.where((r) => r['action'] == 'request_booking'), isEmpty);
  });
  testWidgets('Explore map opens a listing pin and preserves list browsing', (
    tester,
  ) async {
    final api = await journeyApi(tester);
    await mountJourney(
      tester,
      const Scaffold(body: ExplorePage()),
      api,
    );
    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(find.byType(PncMap), findsOneWidget);
    final mapWidget = tester.widget<PncMap>(find.byType(PncMap));
    expect(mapWidget.pins, hasLength(1));
    final pin = find.byKey(ValueKey('map-pin-${mapWidget.pins.single.id}'));
    await tester.ensureVisible(pin);
    await tester.pumpAndSettle();
    await tester.tap(pin);
    await tester.pumpAndSettle();
    expect(find.text('Listing details'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('List'));
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(find.byType(PncMap), findsNothing);
    expect(find.text('Gulberg courtyard'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
