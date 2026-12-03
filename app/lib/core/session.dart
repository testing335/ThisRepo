import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import 'domain.dart';
import 'location.dart';

/// Represents a named geographic location chosen by GPS or manual search.
@immutable
final class RoutePlace {
  final String label;
  final String subtitle;
  final GeoPoint point;
  final bool fromGps;

  const RoutePlace({
    required this.label,
    required this.point,
    this.subtitle = '',
    this.fromGps = false,
  });

  @override
  bool operator ==(Object other) =>
      other is RoutePlace &&
      label == other.label &&
      subtitle == other.subtitle &&
      point == other.point &&
      fromGps == other.fromGps;

  @override
  int get hashCode => Object.hash(label, subtitle, point, fromGps);
}

enum BookingStep { service, route, map }

/// Preserves the consumer's guided booking progress across back navigation,
/// language switches, and opening/closing the menu drawer.
class BookingFlowState {
  BookingStep step = BookingStep.service;
  String? serviceType; // 'parking', 'charging', 'combined'
  RoutePlace? origin;
  RoutePlace? destination;
  String originDraft = '';
  String destinationDraft = '';
  String? selectedListingId;
  double searchRadiusKm = 5;
  String sortBy = 'distance'; // 'distance' | 'price'
  int? maxHourlyMinor; // Price ceiling in paisa (#17)
  String? selectedVehicleId;
  DateTime? slotStart;
  int durationMinutes = 60;

  bool get hasValidRoute => origin != null && destination != null;

  void reset() {
    step = BookingStep.service;
    serviceType = null;
    origin = null;
    destination = null;
    originDraft = '';
    destinationDraft = '';
    selectedListingId = null;
    searchRadiusKm = 5;
    sortBy = 'distance';
    maxHourlyMinor = null;
    selectedVehicleId = null;
    slotStart = null;
    durationMinutes = 60;
  }
}

class SecureSessionStorage extends LocalStorage {
  final storage = const FlutterSecureStorage();
  static const key = 'pnc.auth.session';
  static bool persistToDisk = true;
  static String? _ephemeral;

  static Future<void> setPersistToDisk(bool value) async {
    persistToDisk = value;
    if (!value) {
      try {
        await const FlutterSecureStorage().delete(key: key);
      } catch (_) {}
    }
  }

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async =>
      persistToDisk ? await storage.containsKey(key: key) : _ephemeral != null;
  @override
  Future<String?> accessToken() async =>
      persistToDisk ? await storage.read(key: key) : _ephemeral;
  @override
  Future<void> persistSession(String persistSessionString) async {
    if (persistToDisk) {
      _ephemeral = null;
      await storage.write(key: key, value: persistSessionString);
    } else {
      _ephemeral = persistSessionString;
      await storage.delete(key: key);
    }
  }

  @override
  Future<void> removePersistedSession() async {
    _ephemeral = null;
    await storage.delete(key: key);
  }
}

class AppController extends ChangeNotifier {
  static const languagePrefKey = 'pnc.language';

  final PncApi api;
  final BookingFlowState bookingFlow = BookingFlowState();
  Json profile = {};
  Json config = {};
  String? error;
  bool loading = false;
  int revision = 0;
  String workspace = 'consumer';
  String language = 'en';
  ThemeMode themeMode = ThemeMode.dark;
  StreamSubscription<AuthState>? authSubscription;
  RealtimeChannel? channel;
  String? channelUser;
  bool refreshQueued = false;
  Future<void> Function()? onSessionReady, beforeLogout;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  AppController(this.api);

  String? get userId => api.client.auth.currentUser?.id;
  bool get signedIn => userId != null;
  bool get isUrdu => language == 'ur';
  Locale get locale => Locale(language);
  bool get provider =>
      object(profile['provider_application'])['status'] == 'approved';
  bool get providerSuspended =>
      object(profile['provider_application'])['status'] == 'suspended';
  bool get canViewProviderWorkspace => provider || providerSuspended;
  bool get administrator => profile['is_admin'] == true;
  bool get restricted => records(profile['restrictions']).any(
    (r) =>
        r['active'] == true &&
        ['cancellation', 'suspension'].contains(r['reason']),
  );
  String get environment => '${config['environment'] ?? 'unconfigured'}';

  Future<void> start() async {
    final preferences = await SharedPreferences.getInstance();
    applyTheme(preferences.getString('theme') ?? 'dark');
    applyLanguage(preferences.getString(languagePrefKey) ?? 'en');
    authSubscription = api.client.auth.onAuthStateChange.listen((state) async {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        navigatorKey.currentState?.pushNamed('/recover');
      }
      if (state.event == AuthChangeEvent.signedOut) {
        profile = {};
        workspace = 'consumer';
        bookingFlow.reset();
      }
      await refresh();
    });
    await refresh();
  }

  Future<void> refresh() async {
    if (loading) {
      refreshQueued = true;
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      if (signedIn) {
        final sessionUser = userId;
        final nextProfile = object(await api.read('me')),
            nextConfig = object(await api.read('config'));
        if (sessionUser != userId) {
          refreshQueued = true;
          return;
        }
        profile = nextProfile;
        config = nextConfig;
        applyTheme('${profile['theme'] ?? 'system'}');
        if (workspace == 'provider' && !canViewProviderWorkspace ||
            workspace == 'admin' && !administrator) {
          workspace = 'consumer';
        }
        if (channel != null && channelUser != userId) {
          await api.client.removeChannel(channel!);
          channel = null;
        }
        if (channel == null) {
          channelUser = userId;
          channel = api.client
              .channel('pnc-events-$userId')
              .onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'pnc_events',
                filter: PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: 'user_id',
                  value: userId!,
                ),
                callback: (_) {
                  revision++;
                  notifyListeners();
                },
              )
              .subscribe();
        }
        try {
          await onSessionReady?.call();
        } catch (_) {
          /* The durable inbox remains available when push registration cannot refresh. */
        }
      } else {
        profile = {};
        config = {};
        if (channel != null) {
          await api.client.removeChannel(channel!);
          channel = null;
          channelUser = null;
        }
      }
    } catch (e) {
      error = friendlyError(e);
    } finally {
      loading = false;
      revision++;
      notifyListeners();
      if (refreshQueued) {
        refreshQueued = false;
        unawaited(refresh());
      }
    }
  }

  void changed() {
    revision++;
    notifyListeners();
  }

  void applyTheme(String mode) {
    themeMode = switch (mode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  void applyLanguage(String code) {
    language = code == 'ur' ? 'ur' : 'en';
  }

  Future<void> selectLanguage(String code) async {
    final normalized = code == 'ur' ? 'ur' : 'en';
    if (language == normalized) return;
    language = normalized;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(languagePrefKey, normalized);
    } catch (_) {
      /* Preserve in-memory language selection even if local prefs fail. */
    }
  }

  void setWorkspace(String next) {
    if (next == 'provider' && !canViewProviderWorkspace) return;
    if (next == 'admin' && (!kIsWeb || !administrator)) return;
    if (workspace == next) return;
    workspace = next;
    notifyListeners();
  }

  void updateBookingFlow(VoidCallback mutate) {
    mutate();
    notifyListeners();
  }

  Future<void> selectTheme(String mode) async {
    applyTheme(mode);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme', mode);
    if (signedIn) await api.command('save_preferences', {'theme': mode});
  }

  Future<void> logout() async {
    try {
      await beforeLogout?.call();
    } catch (_) {
      /* Signing out must remain available when push is offline. */
    }
    if (channel != null) {
      await api.client.removeChannel(channel!);
      channel = null;
    }
    await api.client.auth.signOut();
    profile = {};
    config = {};
    workspace = 'consumer';
    bookingFlow.reset();
    notifyListeners();
    navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  void tell(String message) =>
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(message)));

  @override
  void dispose() {
    authSubscription?.cancel();
    if (channel != null) api.client.removeChannel(channel!);
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;
}
