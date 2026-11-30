import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/domain.dart';
import 'core/l10n.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'data/api.dart';
import 'features/auth.dart';
import 'features/shell.dart';

/// Interactive dual-instance live preview entry point.
///
/// Open two browser tabs against the local preview server:
/// - `http://localhost:8090/?role=consumer` — Consumer (Amina Tariq)
/// - `http://localhost:8090/?role=provider` — Provider (LGU Energy Hub)
///
/// Both instances share live state (bookings, provider approvals, and temporary
/// chat messages) through the local `/demo-api/*` endpoints while running REAL
/// Google Maps, real road routing, and real place geocoding.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final roleParam = (Uri.base.queryParameters['role'] ?? 'consumer').toLowerCase();
  final isProviderInstance = roleParam == 'provider';

  final client = SupabaseClient(
    'https://preview.parkncharge.invalid',
    'sb_publishable_preview_only',
  );
  final api = _SharedPreviewApi(client, role: isProviderInstance ? 'provider' : 'consumer');
  final controller = _InteractiveDemoController(
    api,
    isProviderInstance: isProviderInstance,
  );
  runApp(_InteractivePreviewApp(controller: controller));
}

class _InteractivePreviewApp extends StatefulWidget {
  final _InteractiveDemoController controller;
  const _InteractivePreviewApp({required this.controller});

  @override
  State<_InteractivePreviewApp> createState() => _InteractivePreviewAppState();
}

class _InteractivePreviewAppState extends State<_InteractivePreviewApp> {
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    // Lightweight background version check so approvals & chat messages sync
    // across Consumer & Provider tabs in real time without jittering UI inputs.
    _syncTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(widget.controller.pollSync());
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AppScope(
      controller: c,
      child: AnimatedBuilder(
        animation: c,
        builder: (context, _) => MaterialApp(
          title: c.isProviderInstance
              ? 'Park N Charge · Provider'
              : 'Park N Charge · Consumer',
          debugShowCheckedModeBanner: false,
          navigatorKey: c.navigatorKey,
          scaffoldMessengerKey: c.messengerKey,
          locale: c.locale,
          supportedLocales: supportedLanguageCodes.map(Locale.new).toList(),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          themeMode: c.themeMode,
          home: Scaffold(
            backgroundColor: PncPalette.darkCanvas,
            body: Column(
              children: [
                // Compact role indicator strip so the two open instances are
                // unmistakable side-by-side.
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: const BoxDecoration(
                    color: PncPalette.drawerTeal,
                    border: Border(
                      bottom: BorderSide(color: PncPalette.darkHairline),
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: c.isProviderInstance
                                ? PncPalette.darkLime
                                : PncPalette.darkTeal,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          c.isProviderInstance
                              ? 'PROVIDER INSTANCE · LGU Energy Hub'
                              : 'CONSUMER INSTANCE · Amina Tariq',
                          style: const TextStyle(
                            color: PncPalette.darkInk,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 440),
                      decoration: BoxDecoration(
                        border: Border.symmetric(
                          vertical: BorderSide(
                            color: PncPalette.darkHairline.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ),
                      child: c.signedIn ? const Shell() : const AuthPage(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InteractiveDemoController extends AppController {
  final bool isProviderInstance;
  bool _demoSignedIn = true;
  int _lastServerVersion = -1;

  _InteractiveDemoController(
    _SharedPreviewApi super.api, {
    required this.isProviderInstance,
  }) {
    themeMode = ThemeMode.dark;
    workspace = isProviderInstance ? 'provider' : 'consumer';
    profile = isProviderInstance
        ? {
            'display_name': 'LGU Energy Hub',
            'city': 'Lahore',
            'phone': '+92 321 9876543',
            'is_admin': false,
            'provider_application': {'status': 'approved'},
            'restrictions': <Json>[],
          }
        : {
            'display_name': 'Amina Tariq',
            'city': 'Lahore',
            'phone': '+92 300 4123456',
            'is_admin': true,
            'provider_application': <String, dynamic>{},
            'restrictions': <Json>[],
          };
  }

  @override
  String? get userId {
    if (!_demoSignedIn) return null;
    return isProviderInstance
        ? _SharedPreviewApi.providerId
        : _SharedPreviewApi.consumerId;
  }

  Future<void> pollSync() async {
    try {
      final sharedApi = api as _SharedPreviewApi;
      final v = await sharedApi.fetchVersion();
      if (_lastServerVersion != -1 && v != _lastServerVersion) {
        _lastServerVersion = v;
        changed();
      } else {
        _lastServerVersion = v;
      }
    } catch (_) {
      // Ignore transient poll glitches.
    }
  }

  @override
  Future<void> logout() async {
    _demoSignedIn = false;
    notifyListeners();
  }

  @override
  Future<void> refresh() async {
    _demoSignedIn = true;
    changed();
  }
}

class _SharedPreviewApi extends PncApi {
  static const consumerId = '11111111-1111-4111-8111-111111111111';
  static const providerId = '22222222-2222-4222-8222-222222222222';

  final String role;

  _SharedPreviewApi(SupabaseClient client, {required this.role})
    : super(
        client,
        baseUrl: 'https://preview.parkncharge.invalid',
        publishableKey: 'sb_publishable_preview_only',
      );

  Uri _endpoint(String path) => Uri.base.resolve(path);

  Future<int> fetchVersion() async {
    final resp = await http
        .get(_endpoint('/demo-api/version'))
        .timeout(const Duration(seconds: 3));
    if (resp.statusCode != 200) return -1;
    final body = object(jsonDecode(resp.body));
    return whole(body['version']);
  }

  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    final resp = await http
        .post(
          _endpoint('/demo-api/read'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'role': role, 'action': action, 'data': data}),
        )
        .timeout(const Duration(seconds: 8));
    final body = object(jsonDecode(resp.body));
    if (resp.statusCode >= 400 || body['error'] != null) {
      throw FormatException('${body['error'] ?? 'Request failed.'}');
    }
    return body['result'];
  }

  @override
  Future<dynamic> command(
    String action,
    Json data, {
    String? requestId,
  }) async {
    final resp = await http
        .post(
          _endpoint('/demo-api/command'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'role': role,
            'action': action,
            'data': data,
            'request_id': requestId,
          }),
        )
        .timeout(const Duration(seconds: 8));
    final body = object(jsonDecode(resp.body));
    if (resp.statusCode >= 400 || body['error'] != null) {
      throw FormatException('${body['error'] ?? 'Command failed.'}');
    }
    return body['result'];
  }
}
