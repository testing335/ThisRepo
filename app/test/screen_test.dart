import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/session.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/data/api.dart';
import 'package:park_n_charge/features/account.dart';
import 'package:park_n_charge/features/admin.dart';
import 'package:park_n_charge/features/bookings.dart';
import 'package:park_n_charge/features/explore.dart';
import 'package:park_n_charge/features/messages.dart';
import 'package:park_n_charge/features/provider.dart';
import 'package:park_n_charge/features/shell.dart';
import 'package:park_n_charge/features/wallet_payment.dart';
import 'package:park_n_charge/shared/widgets.dart';
import 'map_fixtures.dart';

// Test-only records. The production screens still use the actual guarded RPCs.
class ScreenApi extends PncApi {
  final requests = <Json>[];
  bool empty = true;
  bool walletsAvailable = false;
  ScreenApi()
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
    requests.add({'action': action, ...data});
    if (action == 'provider_dashboard') {
      return {
        'pending': 3,
        'confirmed': 8,
        'in_progress': 1,
        'completion_pending': 2,
        'published_listings': 4,
        'pending_listings': 1,
      };
    }
    if (action == 'admin_dashboard') {
      return {
        'providers': 5,
        'listings': 7,
        'appeals': 2,
        'cases': 3,
        'payments': 0,
        'active_restrictions': 1,
      };
    }
    if (action == 'search' && !empty) return [listing];
    if (action == 'bookings' && !empty) {
      return List.generate(
        data['offset'] == 0 ? 20 : 1,
        (i) => {
          'id': '11111111-1111-4111-8111-${i.toString().padLeft(12, '0')}',
          'status': 'confirmed',
          'amount_minor': 25000,
          'starts_at': '2026-10-12T09:00:00Z',
          'snapshot': {'listing': listing},
        },
      );
    }
    return [];
  }

  @override
  Future<Json> edge(String function, Json data) async {
    requests.add({'function': function, ...data});
    if (function == 'payments' && data['action'] == 'capabilities') {
      return {
        'gateways': [
          {'provider': 'jazzcash', 'available': walletsAvailable},
          {'provider': 'easypaisa', 'available': false},
        ],
      };
    }
    throw StateError('Unexpected Edge call in screen regression.');
  }

  static const listing = <String, dynamic>{
    'id': '22222222-2222-4222-8222-222222222222',
    'title': 'Gulberg parking space',
    'address': 'Gulberg, Lahore',
    'latitude': 31.5100,
    'longitude': 74.3450,
    'service_type': 'parking',
    'rate_minor': 12500,
    'unit_minutes': 60,
    'review_count': 0,
    'rating': null,
    'distance_km': 2.4,
    'available': true,
  };
}

Future<ScreenApi> screenApi(WidgetTester tester) async {
  // The SDK starts a real JSON isolate. Its creation and disposal must run
  // outside the widget test's simulated clock.
  final api = (await tester.runAsync(() async => ScreenApi()))!;
  addTearDown(() => tester.runAsync(api.client.dispose));
  return api;
}

Future<GlobalKey> mount(
  WidgetTester tester,
  Widget child,
  ScreenApi api,
  Brightness brightness, {
  double width = 390,
  double scale = 1,
  bool wrapInScaffold = true,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  final controller = AppController(api)
    ..profile = {
      'display_name': 'Musa Ali',
      'city': 'Lahore',
      'consecutive_strikes': 0,
    };
  addTearDown(controller.dispose);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final boundary = GlobalKey();
  await tester.pumpWidget(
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
          builder: (context, child) => withPreviewMap(child ?? const SizedBox()),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 844),
              textScaler: TextScaler.linear(scale),
            ),
            child: RepaintBoundary(
              key: boundary,
              child: wrapInScaffold
                  ? Scaffold(
                      appBar: AppBar(title: const Text('Park N Charge')),
                      body: child,
                    )
                  : child,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return boundary;
}

Future<void> loadCaptureFonts() async {
  final inter = FontLoader('Inter');
  for (final weight in ['Regular', 'SemiBold', 'Bold']) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
  }
  await inter.load();
  await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
      .load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadCaptureFonts);
  final screens = <String, Widget>{
    'explore': const ExplorePage(),
    'bookings': const BookingsPage(),
    'account': const AccountPage(),
    'inbox': const InboxPage(),
    'provider': const ProviderDashboard(),
    'admin': const AdminDashboard(),
  };
  for (final b in Brightness.values) {
    for (final entry in screens.entries) {
      testWidgets('${entry.key} renders in ${b.name}, including 200% text', (
        tester,
      ) async {
        final api = await screenApi(tester);
        final key = await mount(tester, entry.value, api, b);
        expect(tester.takeException(), isNull);
        if (Platform.environment['PNC_CAPTURE_SCREENS'] == 'yes') {
          await tester.runAsync(() async {
            final image = await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 1);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            final dir = Directory('test-output');
            await dir.create(recursive: true);
            await File('${dir.path}/${entry.key}-${b.name}.png')
                .writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
        await mount(tester, entry.value, api, b, width: 320, scale: 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets(
    'Empty bookings hide pagination and changing status resets offset',
    (tester) async {
      final api = await screenApi(tester);
      await mount(tester, const BookingsPage(), api, Brightness.light);
      expect(find.text('No bookings yet'), findsOneWidget);
      expect(find.text('Page 1'), findsNothing);
      api.empty = false;
      await mount(
        tester,
        const BookingsPage(key: ValueKey('populated')),
        api,
        Brightness.light,
      );
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(api.requests.last['offset'], 20);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmed').last);
      await tester.pumpAndSettle();
      expect(api.requests.last['status'], 'confirmed');
      expect(api.requests.last['offset'], 0);
    },
  );
  testWidgets('Search cards show unrated spaces without inventing zero stars', (
    tester,
  ) async {
    final api = await screenApi(tester);
    api.empty = false;
    await mount(tester, const ExplorePage(), api, Brightness.dark);
    expect(find.text('No reviews yet'), findsOneWidget);
    expect(find.textContaining('★ 0'), findsNothing);
    expect(
      api.requests.where((r) => r['action'] == 'search').last['radius_km'],
      25,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Parking'));
    await tester.pumpAndSettle();
    expect(
      api.requests.where((r) => r['action'] == 'search').last['service_type'],
      'parking',
    );
  });
  testWidgets('Information cards use their matching container foreground', (
    tester,
  ) async {
    for (final b in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(b),
          home: const Scaffold(body: Info('Readable information')),
        ),
      );
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text('Readable information'));
      expect(text.style!.color, appTheme(b).colorScheme.onSecondaryContainer);
    }
  });
  testWidgets('Unconfigured wallets cannot present a charge form', (
    tester,
  ) async {
    final api = await screenApi(tester);
    await mount(
      tester,
      const WalletPaymentForm(obligationId: 'fixture', amountMinor: 25000),
      api,
      Brightness.dark,
    );
    expect(find.text('Wallet payments are unavailable'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Submit payment'), findsNothing);
    expect(api.requests.single['action'], 'capabilities');
  });
  testWidgets('Wallet input is validated before a charge request', (
    tester,
  ) async {
    final api = await screenApi(tester);
    api.walletsAvailable = true;
    await mount(
      tester,
      const SingleChildScrollView(
        child: WalletPaymentForm(obligationId: 'fixture', amountMinor: 25000),
      ),
      api,
      Brightness.light,
    );
    final button = find.textContaining('Submit payment');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('11-digit wallet phone'), findsOneWidget);
    expect(api.requests.where((r) => r['action'] == 'initiate'), isEmpty);
  });
  testWidgets('Guided shell starts at service selection and drawer preserves route', (
    tester,
  ) async {
    final api = await screenApi(tester);
    await mount(
      tester,
      const Shell(),
      api,
      Brightness.dark,
      wrapInScaffold: false,
    );
    expect(find.text('What’re you looking for?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('service-choice-parking')));
    await tester.pumpAndSettle();
    expect(find.text('Where are you headed?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('route-destination-field')),
      'Gulberg',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('top-right-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pnc-menu-drawer')), findsOneWidget);
    await tester.tap(find.byTooltip('Close menu'));
    await tester.pumpAndSettle();
    expect(find.text('Where are you headed?'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('route-destination-field')),
          )
          .controller!
          .text,
      'Gulberg',
    );
    expect(tester.takeException(), isNull);
  });
}
