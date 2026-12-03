import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/l10n.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'data/api.dart';
import 'features/admin.dart';
import 'features/auth.dart';
import 'features/shell.dart';
import 'features/push.dart';

const projectUrl = String.fromEnvironment('SUPABASE_URL');
const publicKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
bool serviceInitialized = false;
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (projectUrl.isEmpty ||
      publicKey.isEmpty ||
      !projectUrl.startsWith('https://')) {
    runApp(const SetupApp());
    return;
  }
  AppController? controller;
  try {
    if (!serviceInitialized) {
      await Supabase.initialize(
        url: projectUrl,
        publishableKey: publicKey,
        authOptions: FlutterAuthClientOptions(
          localStorage: kIsWeb ? null : SecureSessionStorage(),
        ),
        debug: false,
      );
      serviceInitialized = true;
    }
    controller = AppController(
      PncApi(
        Supabase.instance.client,
        baseUrl: projectUrl,
        publishableKey: publicKey,
      ),
    );
    runApp(ParkNCharge(controller: controller));
    await controller.start();
    await initializePush(controller);
  } catch (_) {
    controller?.dispose();
    runApp(const StartupFailure());
  }
}

class StartupFailure extends StatefulWidget {
  const StartupFailure({super.key});
  @override
  State<StartupFailure> createState() => _StartupFailureState();
}

class _StartupFailureState extends State<StartupFailure> {
  bool retrying = false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: "Park N' Charge",
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 64),
                const SizedBox(height: 24),
                const Text(
                  'The app could not start. Check your connection and try again.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: retrying
                      ? null
                      : () async {
                          setState(() => retrying = true);
                          await main();
                        },
                  child: Text(retrying ? 'Starting…' : 'Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class ParkNCharge extends StatelessWidget {
  final AppController controller;
  const ParkNCharge({super.key, required this.controller});
  @override
  Widget build(BuildContext context) => AppScope(
    controller: controller,
    child: AnimatedBuilder(
      animation: controller,
      builder: (context, _) => MaterialApp(
        title: kIsWeb
            ? "Park N' Charge — Admin Console"
            : "Park N' Charge",
        debugShowCheckedModeBanner: false,
        navigatorKey: controller.navigatorKey,
        scaffoldMessengerKey: controller.messengerKey,
        locale: controller.locale,
        supportedLocales: supportedLanguageCodes.map(Locale.new).toList(),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: controller.themeMode,
        routes: {'/recover': (_) => const RecoveryPage()},
        home: kIsWeb
            ? const AdminWebEntry()
            : (controller.signedIn ? const Shell() : const AuthPage()),
      ),
    ),
  );
}

class SetupApp extends StatelessWidget {
  const SetupApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: "Park N' Charge",
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: const Padding(
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.ev_station, size: 72),
                SizedBox(height: 24),
                Text(
                  "Park N' Charge",
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 16),
                Text(
                  'The service connection has not been configured for this installation. Contact the service owner for the configured Android build.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
