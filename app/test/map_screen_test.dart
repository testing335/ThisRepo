import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/features/location_picker.dart';
import 'package:park_n_charge/features/navigation.dart';
import 'package:park_n_charge/shared/map_view.dart';

import 'map_fixtures.dart';
import 'screen_test.dart' as fixtures;

class DestinationApi extends fixtures.ScreenApi {
  @override
  Future<dynamic> read(String action, [Json data = const {}]) async => {
    'latitude': 31.51,
    'longitude': 74.345,
    'address': 'Booked address in Lahore',
    'access_instructions': 'Use gate 2',
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(fixtures.loadCaptureFonts);

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'Map picker and directions support ${brightness.name} at ${scale * 100}% text',
        (tester) async {
          final api = (await tester.runAsync(() async => DestinationApi()))!;
          addTearDown(() => tester.runAsync(api.client.dispose));
          for (final page in [
            const LocationPicker(),
            const DirectionsPage(bookingId: 'booking'),
          ]) {
            await fixtures.mount(
              tester,
              withPreviewMap(page),
              api,
              brightness,
              width: 320,
              scale: scale,
            );
            expect(find.byType(PncMap), findsOneWidget);
            expect(find.textContaining('MapLibre'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
          }
        },
      );
    }
  }

  testWidgets('Denied GPS retains map selection and manual coordinate entry', (
    tester,
  ) async {
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final methods = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return call.method == 'isLocationServiceEnabled' ? true : 0;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final api = await fixtures.screenApi(tester);
    await fixtures.mount(
      tester,
      withPreviewMap(const LocationPicker()),
      api,
      Brightness.light,
    );
    await tester.ensureVisible(find.text('Use my current location'));
    await tester.tap(find.text('Use my current location'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Location permission was declined'),
      findsOneWidget,
    );
    expect(methods, contains('requestPermission'));
    expect(methods, isNot(contains('getCurrentPosition')));
    final latitude = find.widgetWithText(TextField, 'Latitude');
    await tester.ensureVisible(latitude);
    await tester.enterText(latitude, 'NaN');
    await tester.tap(find.text('Use this location'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Enter valid latitude and longitude'),
      findsOneWidget,
    );
    expect(find.text('Choose a location'), findsOneWidget);
    await tester.enterText(latitude, '31.51');
    final longitude = find.widgetWithText(TextField, 'Longitude');
    await tester.enterText(longitude, '74.345');
    await tester.ensureVisible(find.text('Show coordinates on map'));
    await tester.tap(find.text('Show coordinates on map'));
    await tester.pumpAndSettle();
    expect(tester.widget<PncMap>(find.byType(PncMap)).center.latitude, 31.51);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Failed route keeps the booked address and map after a manual origin', (
    tester,
  ) async {
    final api = (await tester.runAsync(() async => DestinationApi()))!;
    addTearDown(() => tester.runAsync(api.client.dispose));
    await fixtures.mount(
      tester,
      withPreviewMap(
        DirectionsPage(
          bookingId: 'booking',
          routeLoader: (bookingId, origin) async {
            expect(bookingId, 'booking');
            throw const FormatException(
              'No road route is available for these locations.',
            );
          },
        ),
      ),
      api,
      Brightness.light,
    );
    await tester.ensureVisible(find.text('Choose a starting location'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a starting location').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Choose a starting location'));
    await tester.pumpAndSettle();
    expect(find.text('Use this location').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Use this location'));
    await tester.pumpAndSettle();
    expect(find.text('Booked address in Lahore'), findsOneWidget);
    expect(find.text('Use gate 2'), findsOneWidget);
    expect(find.textContaining('No road route is available'), findsOneWidget);
    expect(find.byType(PncMap), findsOneWidget);
    expect(find.text('Turn by turn directions'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
